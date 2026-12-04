# tvOS 请求引擎选型

## 结论

选择 **JavaScriptCore + URLSession + 原生签名**。

这不是在 tvOS 上寻找另一个网页浏览器，而是把原 iOS 方案拆成三件事：

- JavaScriptCore 负责运行随 App 打包的请求组装和 JSON 裁剪脚本。
- Swift 负责主机白名单、Cookie、`a_bogus` 签名、超时和重试。
- URLSession 负责真正发送 HTTP 请求。

它比单纯用 Swift 重写所有上游脚本更容易同步接口变化，也比依赖隐藏网页更符合 tvOS 的平台限制和功耗模型。

## 平台事实

| 能力 | tvOS | 结论 |
| --- | --- | --- |
| `WKWebView` / `WebKit.framework` | 不可用 | 不能移植 iOS 隐藏签名页 |
| `UIWebView` | 明确标记 tvOS unavailable | 不能作为回退 |
| `JavaScriptCore` | tvOS 9+ 可用 | 适合执行受控脚本 |
| `ASWebAuthenticationSession` | tvOS 16+ 可用 | 仅适合回调式登录，不适合任意 API 签名 |
| `URLSession` / `AVPlayer` | 可用 | 原生请求和播放的正确实现 |

Apple 文档：

- [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview)：支持 iOS、iPadOS、Mac Catalyst、macOS、visionOS，不含 tvOS。
- [JSContext](https://developer.apple.com/documentation/javascriptcore/jscontext)：支持 tvOS 9+。
- [ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)：支持 tvOS 16+，但只返回认证回调 URL。

## 方案比较

| 方案 | 推荐流 | 登录/写操作 | 风险 |
| --- | --- | --- | --- |
| JavaScriptCore + URLSession + 原生签名 | 可 | 原生 Passport + Cookie + Ticket | 需维护签名算法与脚本契约 |
| 纯 Swift 解析 + URLSession + 原生签名 | 可 | 可 | 上游字段变化时 Swift 映射容易漂移 |
| ASWebAuthenticationSession | 不可 | 仅标准 OAuth 回调 | 无法读取第三方域名 Cookie，不能替代签名页 |
| 自建代理服务 | 可 | 可 | 把登录态移到第三方服务器，安全与合规风险高，拒绝 |
| 依赖手机/伴侣 App 转发 | 可但离线脆弱 | 可 | 增加配对、连接与隐私暴露面，不采用 |

## 当前实现

`DouyinJavaScriptEngine` 创建独立的 `JSVirtualMachine`，只注入：

- `req(method, path, body, headers)`：返回 Promise。
- `setTimeout` / `clearTimeout`：脚本超时辅助。
- `URLSearchParams` polyfill：上游脚本兼容层。

脚本没有 `document`、`window`、`navigator`、`localStorage`、`XMLHttpRequest` 或 `fetch`。请求桥进一步限制：

- 只允许 `GET`。
- 只允许 `/aweme/` 路径。
- 只允许 `https://www.douyin.com` 主机。
- 不向 JavaScript 暴露 Cookie。
- 原始响应只回传给脚本做裁剪，不写入磁盘。

写操作不经过 JavaScript 脚本桥。Swift 在确认登录 Cookie 与 P-256 票据都可用后，独立构造 POST 表单，同时签 `a_bogus` 和 `bd-ticket-guard`；没有票据时直接拒绝发送，避免损坏登录态。

推荐和评论脚本优先生成 `FeedPage` / `CommentPage` JSON。若 JavaScriptCore 或脚本失败，Swift 解析器会直接请求同一接口作为回退。

## 登录

登录不使用 `ASWebAuthenticationSession`，因为它无法把 `www.douyin.com` 的 Cookie 暴露给普通 URLSession。当前 tvOS 实现按上游 Android TV 客户端已验证的原生流程完成：

1. 通过 Passport 接口获取二维码并原生绘制。
2. 轮询二维码确认状态。
3. 从回调响应与 Cookie jar 保存 HttpOnly 登录态。
4. 使用 Keychain 保存票据，Cookie 只保存在 App 沙盒。
5. 只有拿到登录票据后才开放点赞、收藏、评论发送等写操作。

登录界面支持二维码状态轮询和扫码后的短信验证码输入。P-256 客户端密钥、`bd-ticket-guard` 服务端票据都持久化在本机。

上游 Android 客户端的 `HttpURLConnection + Abogus + CookieStore + TicketGuard` 已验证这条纯原生链路可行：

- [DouyinApi.java](https://github.com/Amor5207/douyin-tv/blob/main/src/ink/pengfei/douyin/net/DouyinApi.java)
- [Abogus.java](https://github.com/Amor5207/douyin-tv/blob/main/src/ink/pengfei/douyin/net/Abogus.java)
- [CookieStore.java](https://github.com/Amor5207/douyin-tv/blob/main/src/ink/pengfei/douyin/net/CookieStore.java)

## 测试要求

- JavaScriptCore 必须真实执行 bundled feed 脚本，并验证请求路径、字段裁剪和播放地址选择。
- 脚本异常必须显式返回错误，不能静默展示空列表。
- Swift 回退路径必须与主路径解析同一响应结构。
- 线上接口变化时，先更新脚本和固定响应测试，再改 UI。
