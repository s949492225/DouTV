import Foundation
import JavaScriptCore

struct DouyinJSRequest: Sendable {
    let method: String
    let path: String
    let body: String?
    let headers: [String: String]
}

struct DouyinJSResponse: Sendable {
    let status: Int
    let body: String
    let url: String
    let headers: String

    var dictionary: [String: Any] {
        [
            "s": status,
            "t": body,
            "u": url,
            "h": headers
        ]
    }
}

enum DouyinJSError: LocalizedError {
    case compile(String)
    case execution(String)
    case timeout
    case nonStringResult

    var errorDescription: String? {
        switch self {
        case .compile(let message):
            return "脚本编译失败：\(message)"
        case .execution(let message):
            return "脚本执行失败：\(message)"
        case .timeout:
            return "脚本执行超时"
        case .nonStringResult:
            return "脚本没有返回文本结果"
        }
    }
}

/// Runs bundled, read-only Douyin request scripts in JavaScriptCore.
///
/// This is intentionally not a browser: scripts have no DOM, cookies, or
/// networking APIs. The only host bridge is a narrow `req` function whose
/// requests are validated and signed by `DouyinClient` before URLSession sees them.
@MainActor
final class DouyinJavaScriptEngine {
    private let machine: JSVirtualMachine

    init() {
        machine = JSVirtualMachine()!
    }

    func run(
        prelude: String,
        body: String,
        arguments: [String: Any],
        requestHandler: @escaping @MainActor (DouyinJSRequest) async -> DouyinJSResponse
    ) async throws -> Data {
        let context = JSContext(virtualMachine: machine)!
        var scriptError: String?
        context.exceptionHandler = { _, error in
            scriptError = error?.toString()
        }

        let requestBridge: @convention(block) (String, String, JSValue?, JSValue?) -> JSValue = {
            method, path, bodyValue, headerValue in
            let promise = JSValue(newPromiseIn: JSContext.current()) { resolve, reject in
                let body = bodyValue?.isString == true ? bodyValue?.toString() : nil
                let rawHeaders = headerValue?.isObject == true
                    ? headerValue?.toDictionary() ?? [:]
                    : [:]
                let headers = rawHeaders.reduce(into: [String: String]()) { result, pair in
                    if let key = pair.key as? String {
                        result[key] = String(describing: pair.value)
                    }
                }
                Task { @MainActor in
                    let response = await requestHandler(
                        DouyinJSRequest(
                            method: method.uppercased(),
                            path: path,
                            body: body,
                            headers: headers
                        )
                    )
                    resolve?.call(withArguments: [response.dictionary])
                    _ = reject
                }
            }
            return promise!
        }
        context.setObject(requestBridge, forKeyedSubscript: "__doutvNativeRequest" as NSString)

        let timeoutBridge: @convention(block) (JSValue, Double) -> Void = { callback, milliseconds in
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, milliseconds) / 1_000) {
                callback.call(withArguments: [])
            }
        }
        context.setObject(timeoutBridge, forKeyedSubscript: "setTimeout" as NSString)
        context.evaluateScript(
            "var clearTimeout = function() {};" +
            "var console = { log: function(){}, warn: function(){}, error: function(){} };"
        )
        context.evaluateScript(Self.urlSearchParamsPolyfill)

        let names = arguments.keys.sorted()
        let source = """
        (async function(\(names.joined(separator: ","))) {
          const req = (method, path, body, headers) =>
            __doutvNativeRequest(method, path, body == null ? null : body, headers || {});
          \(prelude)
          \(body)
        })
        """
        guard let function = context.evaluateScript(source), !function.isUndefined, scriptError == nil else {
            throw DouyinJSError.compile(scriptError ?? "undefined function")
        }
        let values: [Any] = names.map { arguments[$0] ?? NSNull() }
        guard let promise = function.call(withArguments: values), scriptError == nil else {
            throw DouyinJSError.execution(scriptError ?? "undefined promise")
        }

        return try await withCheckedThrowingContinuation { continuation in
            var completed = false
            let resolve: @convention(block) (JSValue) -> Void = { value in
                guard !completed else { return }
                completed = true
                guard value.isString, let data = value.toString()?.data(using: .utf8) else {
                    continuation.resume(throwing: DouyinJSError.nonStringResult)
                    return
                }
                continuation.resume(returning: data)
            }
            let reject: @convention(block) (JSValue) -> Void = { error in
                guard !completed else { return }
                completed = true
                continuation.resume(
                    throwing: DouyinJSError.execution(error.toString() ?? "unknown JavaScript error")
                )
            }
            promise.invokeMethod(
                "then",
                withArguments: [
                    unsafeBitCast(resolve, to: AnyObject.self),
                    unsafeBitCast(reject, to: AnyObject.self)
                ]
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                guard !completed else { return }
                completed = true
                continuation.resume(throwing: DouyinJSError.timeout)
            }
        }
    }

    /// JavaScriptCore has no URLSearchParams; upstream Douyin scripts rely on it
    /// while assembling deterministic query strings.
    private static let urlSearchParamsPolyfill = #"""
    (function(g) {
      if (g.URLSearchParams) return;
      function enc(value) {
        return encodeURIComponent(value)
          .replace(/[!'()~]/g, function(c) { return "%" + c.charCodeAt(0).toString(16).toUpperCase(); })
          .replace(/%20/g, "+");
      }
      function dec(value) { return decodeURIComponent(String(value).replace(/\+/g, " ")); }
      function Params(init) {
        this._items = [];
        if (init == null) return;
        if (typeof init === "string") {
          init.replace(/^\?/, "").split("&").forEach(function(pair) {
            if (!pair) return;
            var index = pair.indexOf("=");
            this._items.push(index < 0
              ? [dec(pair), ""]
              : [dec(pair.slice(0, index)), dec(pair.slice(index + 1))]);
          }, this);
        } else if (Array.isArray(init)) {
          init.forEach(function(pair) { this._items.push([String(pair[0]), String(pair[1])]); }, this);
        } else {
          Object.keys(init).forEach(function(key) {
            if (init[key] !== undefined) this._items.push([key, String(init[key])]);
          }, this);
        }
      }
      Params.prototype.append = function(key, value) { this._items.push([String(key), String(value)]); };
      Params.prototype.set = function(key, value) {
        key = String(key);
        var replaced = false;
        this._items = this._items.filter(function(pair) {
          if (pair[0] !== key) return true;
          if (replaced) return false;
          replaced = true;
          pair[1] = String(value);
          return true;
        });
        if (!replaced) this._items.push([key, String(value)]);
      };
      Params.prototype.get = function(key) {
        var pair = this._items.find(function(item) { return item[0] === key; });
        return pair ? pair[1] : null;
      };
      Params.prototype.has = function(key) {
        return this._items.some(function(item) { return item[0] === key; });
      };
      Params.prototype.toString = function() {
        return this._items.map(function(item) { return enc(item[0]) + "=" + enc(item[1]); }).join("&");
      };
      g.URLSearchParams = Params;
    })(this);
    """#
}
