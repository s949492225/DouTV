import CryptoKit
import Foundation
import Security

protocol DouyinCredentialStorage {
    func data(for account: String) -> Data?
    @discardableResult
    func set(_ data: Data, for account: String) -> Bool
    func remove(_ account: String)
}

struct DouyinKeychainCredentialStorage: DouyinCredentialStorage {
    private let service: String

    init(service: String = "app.doutv.client.credentials") {
        self.service = service
    }

    func data(for account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard
            SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
            let data = item as? Data
        else {
            return nil
        }
        return data
    }

    @discardableResult
    func set(_ data: Data, for account: String) -> Bool {
        let query = baseQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String:
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )
        if updateStatus == errSecSuccess {
            return true
        }
        guard updateStatus == errSecItemNotFound else { return false }

        var insertion = query
        for (key, value) in attributes {
            insertion[key] = value
        }
        return SecItemAdd(insertion as CFDictionary, nil) == errSecSuccess
    }

    func remove(_ account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
    }
}

#if DEBUG
final class DouyinUserDefaultsCredentialStorage: DouyinCredentialStorage {
    private let defaults: UserDefaults
    private let keyPrefix: String

    init(
        defaults: UserDefaults,
        keyPrefix: String = "doutv.keychain-fallback."
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    func data(for account: String) -> Data? {
        defaults.data(forKey: keyPrefix + account)
    }

    @discardableResult
    func set(_ data: Data, for account: String) -> Bool {
        defaults.set(data, forKey: keyPrefix + account)
        return true
    }

    func remove(_ account: String) {
        defaults.removeObject(forKey: keyPrefix + account)
    }
}
#endif

final class DouyinMemoryCredentialStorage: DouyinCredentialStorage {
    private var values: [String: Data] = [:]

    func data(for account: String) -> Data? {
        values[account]
    }

    @discardableResult
    func set(_ data: Data, for account: String) -> Bool {
        values[account] = data
        return true
    }

    func remove(_ account: String) {
        values.removeValue(forKey: account)
    }
}

@MainActor
enum DouyinNativeTicket {
    private static let keyTag = "doutv.native.ec.v2"
    private static let ticketTag = "doutv.native.ticket.v2"
    private static let legacyKeyTag = "doutv.native.ec.v1"
    private static let legacyTicketTag = "doutv.native.ticket.v1"
    private static let storage: any DouyinCredentialStorage =
        DouyinKeychainCredentialStorage()

    struct Ticket: Codable {
        var ticket: String
        var tsSign: String
    }

    private static var cachedKey: P256.Signing.PrivateKey?

    static func key() -> P256.Signing.PrivateKey? {
        if let cachedKey { return cachedKey }
        if let data = loadData(account: keyTag),
           let key = try? P256.Signing.PrivateKey(derRepresentation: data) {
            cachedKey = key
            return key
        }
        if
            let encoded = UserDefaults.standard.string(forKey: legacyKeyTag),
            let data = Data(base64Encoded: encoded),
            let key = try? P256.Signing.PrivateKey(derRepresentation: data)
        {
            if storage.set(data, for: keyTag) {
                UserDefaults.standard.removeObject(forKey: legacyKeyTag)
            }
            cachedKey = key
            return key
        }
        let key = P256.Signing.PrivateKey()
        storage.set(key.derRepresentation, for: keyTag)
        cachedKey = key
        return key
    }

    static var publicPoint: String {
        key()?.publicKey.x963Representation.base64EncodedString() ?? ""
    }

    static func prepareLogin(cookies: DouyinCookieStore) {
        let data: [String: Any] = [
            "bd-ticket-guard-version": 2,
            "bd-ticket-guard-iteration-version": 1,
            "bd-ticket-guard-ree-public-key": publicPoint,
            "bd-ticket-guard-web-version": 2
        ]
        guard let encoded = try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys]) else {
            return
        }
        let base64 = encoded.base64EncodedString()
        cookies.set(
            "bd_ticket_guard_client_data",
            base64.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? base64
        )
        cookies.set("bd_ticket_guard_client_web_domain", "2")
    }

    static func capture(_ response: HTTPURLResponse, cookies: DouyinCookieStore) {
        var raw = response.value(forHTTPHeaderField: "bd-ticket-guard-server-data")
        if raw?.isEmpty != false {
            raw = cookies.value("bd_ticket_guard_server_data")
        }
        guard let raw, let parsed = parse(raw) else { return }
        save(Ticket(ticket: parsed.ticket, tsSign: parsed.tsSign))
    }

    static func clear() {
        storage.remove(keyTag)
        storage.remove(ticketTag)
        UserDefaults.standard.removeObject(forKey: legacyKeyTag)
        UserDefaults.standard.removeObject(forKey: legacyTicketTag)
        cachedKey = nil
    }

    static var saved: Ticket? {
        guard let data = loadData(account: ticketTag) else { return nil }
        return try? JSONDecoder().decode(Ticket.self, from: data)
    }

    static var hasTicket: Bool {
        saved != nil
    }

    static func headers(path: String, now: Int = Int(Date().timeIntervalSince1970)) -> [String: String]? {
        guard let ticket = saved, let key = key() else { return nil }
        let payload = "ticket=\(ticket.ticket)&path=\(path)&timestamp=\(now)"
        guard let signature = try? key.signature(for: Data(payload.utf8))
            .derRepresentation.base64EncodedString()
        else {
            return nil
        }
        let client = #"{"ts_sign":"\#(ticket.tsSign)","req_content":"ticket,path,timestamp","req_sign":"\#(signature)","timestamp":\#(now)}"#
        return [
            "bd-ticket-guard-ree-public-key": publicPoint,
            "bd-ticket-guard-version": "2",
            "bd-ticket-guard-iteration-version": "1",
            "bd-ticket-guard-web-version": ticket.tsSign.hasPrefix("ts.1") ? "1" : "2",
            "bd-ticket-guard-web-sign-type": "0",
            "bd-ticket-guard-client-data": Data(client.utf8).base64EncodedString()
        ]
    }

    private static func parse(_ raw: String) -> (ticket: String, tsSign: String)? {
        let decoded = raw.replacingOccurrences(of: "+", with: "%2B").removingPercentEncoding ?? raw
        let normalized = decoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard
            let data = Data(base64Encoded: normalized) ?? Data(base64Encoded: decoded),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let ticket = object["ticket"] as? String, !ticket.isEmpty,
            let tsSign = object["ts_sign"] as? String, !tsSign.isEmpty
        else {
            return nil
        }
        return (ticket, tsSign)
    }

    private static func save(_ ticket: Ticket) {
        guard let data = try? JSONEncoder().encode(ticket) else { return }
        storage.set(data, for: ticketTag)
    }

    private static func loadData(account: String) -> Data? {
        if let data = storage.data(for: account) {
            return data
        }
        if account == ticketTag,
           let legacy = UserDefaults.standard.data(forKey: legacyTicketTag) {
            if storage.set(legacy, for: account) {
                UserDefaults.standard.removeObject(
                    forKey: legacyTicketTag
                )
            }
            return legacy
        }
        return nil
    }
}

enum DouyinPassport {
    static let appKey = "163e7ce78d58971a41f5b969996d85c2"
    static let host = "https://www.douyin.com"

    enum Step {
        case strategy
        case qr
        case status
        case sms
    }

    static var dayTs: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var parts = calendar.dateComponents([.year, .month, .day], from: Date())
        parts.hour = 12
        parts.minute = 0
        parts.second = 0
        return String(Int((calendar.date(from: parts) ?? Date()).timeIntervalSince1970))
    }

    static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func x5(_ value: String) -> String {
        Data(value.utf8).map { String(format: "%02x", $0 ^ 0x05) }.joined()
    }

    static func encComponent(_ value: String) -> String {
        var output = ""
        for byte in value.utf8 {
            let code = Int(byte)
            let plain = (65...90).contains(code) || (97...122).contains(code)
                || (48...57).contains(code) || [45, 95, 46, 33, 126, 42, 39, 40, 41].contains(code)
            if plain {
                output.append(Character(UnicodeScalar(byte)))
            } else {
                output += String(format: "%%%02X", code)
            }
        }
        return output
    }

    static func query(_ pairs: [(String, String)]) -> String {
        pairs.map { "\(encComponent($0.0))=\(encComponent($0.1))" }.joined(separator: "&")
    }

    static func base(
        _ step: Step,
        traceID: String,
        verifyFingerprint: String?
    ) -> [(String, String)] {
        var pairs: [(String, String)] = [
            ("passport_jssdk_version", "3.4.13"),
            ("passport_jssdk_type", "normal"),
            ("is_from_ttaccountsdk", "1"),
            ("aid", "6383"),
            ("language", "zh"),
            ("account_app_language", "zh-CN"),
            ("ts", dayTs)
        ]
        if step == .qr {
            pairs += [
                ("next", host),
                ("need_short_url", "true"),
                ("need_logo", "false"),
                ("is_new_login", "1")
            ]
        }
        if step == .sms {
            pairs.removeAll { $0.0 == "ts" }
        }
        if step != .strategy {
            pairs += [
                ("is_from_iesaccountsaas", "1"),
                ("p_ui", "2.4.15"),
                ("p_ca", "4.0.26"),
                ("p_ca_real", "1.0.0.1013")
            ]
            if let verifyFingerprint {
                pairs += [("fp", verifyFingerprint), ("verifyFp", verifyFingerprint)]
            }
        }
        pairs += [
            ("account_sdk_source", "web"),
            ("account_sdk_source_info", x5(accountSDKInfo())),
            ("p_js_v", "3.4.13"),
            ("p_js_t", "pro"),
            ("p_zt", "3.3.34-beta.10"),
            ("p_ver", "1.1.4-beta.5"),
            ("p_ver_real", "0"),
            ("request_host", "https%3A%2F%2Fwww.douyin.com"),
            ("p_bd", "1.0.1.19-fix.01")
        ]
        let timestamp = String(Int(Date().timeIntervalSince1970 * 1_000))
        pairs += [
            ("p_ts", timestamp),
            ("p_no", pNo(timestamp: timestamp, pCa: "4.0.26")),
            ("biz_trace_id", traceID)
        ]
        pairs.append(step == .sms ? ("is_new_login", "1") : ("device_platform", "web_app"))
        return pairs
    }

    @MainActor
    static func signedQuery(
        _ base: [(String, String)],
        body: [(String, String)],
        cookies: DouyinCookieStore
    ) -> String {
        var params = base
        let sortedNames = params.map(\.0).sorted()
        let first = Array(sortedNames.prefix(10))
        var raw = first.map { name in
            "\(name)=\(params.first(where: { $0.0 == name })!.1)"
        }.joined(separator: "&")
        raw += "&" + body.map { "\($0.0)=\($0.1)" }.joined(separator: "&")
        raw += "&app_key=" + appKey
        params.append(("sign", sha256Hex(raw)))
        params.append(("qs", x5(first.joined(separator: ","))))
        if cookies.value("__dd_ms_captured") == "1", let token = cookies.value("msToken") {
            params.append(("msToken", token))
        }
        let rawQuery = query(params)
        let form = body.map { "\($0.0)=\(encComponent($0.1))" }.joined(separator: "&")
        let signature = DouTVABogus.sign(
            query: rawQuery,
            form: form,
            userAgent: DouyinQueryBuilder.userAgent
        )
        return rawQuery + "&a_bogus=" + encComponent(signature)
    }

    @MainActor
    static func smsQuery(
        _ base: [(String, String)],
        body: [(String, String)],
        cookies: DouyinCookieStore
    ) -> String {
        var params = base
        if cookies.value("__dd_ms_captured") == "1", let token = cookies.value("msToken") {
            params.append(("msToken", token))
        }
        let rawQuery = query(params)
        let form = body.map { "\($0.0)=\(encComponent($0.1))" }.joined(separator: "&")
        let signature = DouTVABogus.sign(
            query: rawQuery,
            form: form,
            userAgent: DouyinQueryBuilder.userAgent
        )
        return rawQuery + "&a_bogus=" + encComponent(signature)
    }

    static func headers(
        path: String,
        post: Bool,
        traceID: String,
        portrait: String,
        sessionDTrait: String?,
        cookies: DouyinCookieStore
    ) -> [String: String] {
        var headers: [String: String] = [
            "Accept": "application/json, text/javascript",
            "Accept-Language": "zh-CN,zh;q=0.9",
            "Accept-Encoding": "identity",
            "Origin": host,
            "Referer": host + "/",
            "User-Agent": DouyinQueryBuilder.userAgent,
            "web-sdk-version": "1",
            "x-tt-passport-aid-sign": aidSign(path),
            "x-tt-passport-trace-id": traceID,
            "x-tt-passport-verify-portrait": portrait
        ]
        if let sessionDTrait {
            headers["x-tt-session-dtrait"] = sessionDTrait
        }
        if let csrf = cookies.value("passport_csrf_token")
            ?? cookies.value("passport_csrf_token_default"),
           !csrf.isEmpty {
            headers["x-tt-passport-csrf-token"] = csrf
        }
        if post {
            headers["Content-Type"] = "application/x-www-form-urlencoded"
            headers["x-secsdk-csrf-token"] = "DOWNGRADE"
        }
        return headers
    }

    static func aidSign(_ path: String) -> String {
        let timestamp = dayTs
        let prk = hmac(key: Data(appKey.utf8), data: Data(timestamp.utf8))
        let okm = hkdf(prk: prk, length: 32)
        return hmac(
            key: okm,
            data: Data("aid=6383&path=\(path)&ts=\(timestamp)".utf8)
        ).map { String(format: "%02x", $0) }.joined()
    }

    static func hmac(key: Data, data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key)))
    }

    static func hkdf(prk: Data, length: Int) -> Data {
        var output = Data()
        var block = Data()
        var counter: UInt8 = 1
        while output.count < length {
            block = hmac(key: prk, data: block + Data([counter]))
            output += block
            counter += 1
        }
        return output.prefix(length)
    }

    private static func pNo(timestamp: String, pCa: String) -> String {
        sha256Hex(
            "p_bd=1.0.1.19-fix.01&p_ca=\(pCa)&p_ts=\(timestamp)" +
            "&p_ver=1.1.4-beta.5&p_zt=3.3.34-beta.10&passport_jssdk_version=3.4.13"
        )
    }

    private static func accountSDKInfo() -> String {
        let origin = String(
            format: "%.1f",
            Double(Int(Date().timeIntervalSince1970 * 1_000)) - 1250.3
        )
        guard let key = sdkInfoTemplate.range(of: #""timeOrigin":"#) else {
            return sdkInfoTemplate
        }
        let tail = sdkInfoTemplate[key.upperBound...]
        let rest = tail.firstIndex(of: ",").map { tail[$0...] } ?? ""
        return String(sdkInfoTemplate[..<key.upperBound]) + origin + rest
    }

    private static let sdkInfoTemplate = #"{"hardwareConcurrency":12,"webdriver":false,"chromedriver":false,"shelldriver":false,"plugins":5,"innerHeight":770,"innerWidth":1272,"outerHeight":0,"outerWidth":0,"webgl":{"vendor":"Google Inc. (Microsoft)","renderer":"ANGLE (Microsoft, Microsoft Basic Render Driver (0x0000008C) Direct3D11 vs_5_0 ps_5_0, D3D11)"},"automation":{"s":"00000000","c":"0001","p":"0000000","s1":"00000000","c1":"0000","p1":"0"},"performance":{"timeOrigin":1794654461688.7,"usedJSHeapSize":149136654,"navigationTiming":{"decodedBodySize":919703,"entryType":"navigation","initiatorType":"navigation","name":"https://www.douyin.com/","renderBlockingStatus":"non-blocking","serverTiming":"cdn-cache,edge,origin,inner,tt_agw","guleStart":843.5,"guleDuration":12.5}},"browser":{"t":"2859744564971","bit_protocol":"false","bit_helper":false}}"#
}
