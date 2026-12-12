# tvOS 请求引擎选型

## 结论

选择 **JavaScriptCore + URLSession + 原生签名作为主路径，私有 WebKit 作为只读兜底**。

本项目只侧载，不走 App Store，因此可以在原生签名失败时动态加载 tvOS 运行时内置的私有 WebKit。调用顺序固定：

- JavaScriptCore、Swift 和 URLSession 先组成正常 fast path，负责请求组装、白名单、Cookie、`a_bogus`/SecSDK、超时与解析。
- 只有原生只读请求被平台拒绝时，才由 `AppleTVWebViewKit` 动态加载私有 WebKit，创建隐藏、不可聚焦的页面上下文。
- WebKit 页面运行与 DouDuo 同源的请求脚本，让抖音自己的 Web SDK补齐会话态 `UIFID` 和签名，再把 JSON 映射回同一 Swift 模型。
- 点赞、收藏、评论、关注等写操作继续走原生 Cookie + `bd-ticket-guard`，WebKit 不承担账号写入。

这种组合保持 TV 界面完全不暴露浏览器 chrome，同时避免在每次请求时启动网页；WebKit 只在签名能力边界处按需启用。

## 平台事实

| 能力 | tvOS | 结论 |
| --- | --- | --- |
| `WKWebView` / `WebKit.framework` | SDK 不公开，但运行时私有框架存在 | 侧载版由 `AppleTVWebViewKit` 动态加载，仅作 readonly crawler 兜底 |
| `UIWebView` | 类在运行时存在，但使用 legacy WebKit1 且 UA 不可靠 | 不作为本项目 WebKit 实现 |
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
| 原生签名 + 私有 WebKit 兜底 | 可 | 原生写操作 + WebKit 只读会话 | 私有 API，仅允许侧载；需验证 tvOS 运行时 |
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

JavaScriptCore、Swift 查询参数和隐藏 WebView 共用同一套桌面 Safari 身份：`MacIntel`、Safari 26、WebKit 605.1.15、1440×900、17.4.0 请求基线和 `pc_libra_divert=Mac`。不再混用 Windows/Chrome 参数与 Safari UA。只读脚本把空 HTTP body、不可解析 JSON 和非零业务 `status_code` 都视为失败；真实空列表必须由带 `status_code=0` 的有效 JSON 证明。

作者作品接口是 WebKit 兜底的首个接入点：

1. `DouyinClient.fetchAuthorPosts` 正常执行原生签名请求。
2. 原生返回 403、空 body 或空首页时，调用 `DouyinWebKitCrawler`。
3. crawler 加载对应作者页，等待 `XMLHttpRequest` 已被页面安全 SDK 接管。
4. 在页面上下文执行现有 `DouyinScripts.authorPosts`，结果仍解码为 `FeedPage`。
5. 页面 Cookie 回写到本地 Cookie store，后续请求仍优先尝试原生路径。

同一个 `runRead` runner 现在也用于推荐、评论、搜索、关注、直播和作者资料。普通读取继续按原生签名优先、失败后 WebKit 兜底；搜索是官方页面环境专属接口，参考 App 将相关脚本标记为 page-only，因此 DouTV 直接复用温热的隐藏 `/jingxuan` 页面执行搜索，并用 24 秒整体超时防止页面 SDK 或验证退避让 UI 无限加载。写接口不进入 WebKit：点赞、收藏、评论发布和关注始终要求原生登录 Cookie 与 `bd-ticket-guard` 票据。

承载页面的宿主窗口只有 2×2 pt，内部请求页按 DouDuo 的签名桌面环境使用 1200×800 pt；页面视图以 0.01 alpha 保持活跃但不交互，不参与 tvOS focus/navigation。该方案是明确的非 App Store 偏差，依赖私有 API；运行时缺少 WebKit 时会安全回退到原生错误状态。

## 会话复用与启动速度

- 登录 Cookie 仍保存在 App 沙盒并跨启动恢复；登录测试会创建新的 Cookie store 实例验证身份、缓存作用域和清理行为。
- 当 `webid`、`msToken`、`UIFID`/`UIFID_TEMP`、`s_v_web_id` 与 `ttwid`/挑战 Cookie 已完整存在时，`prepare()` 跳过首页和精选页 HTML 引导，直接进入 JavaScriptCore/URLSession 推荐请求。
- 非夹具会话在 `FeedViewModel` 构造后立即转发执行 `prepare()`，不再等首帧视图任务启动后才开始会话预热；推荐请求仍复用同一个 bootstrap task，不重复访问引导页，也不跳过任何签名或 Cookie 校验。
- 推荐启动快照写入 Application Support，文件名使用稳定账号身份的不可逆作用域，而不是会轮换的 session cookie；仅十分钟内的可播放快照可用于首帧，并先与当前账号已看历史和当前队列做同一套去重。真正的签名网络结果随后覆盖同 ID 作品并追加新内容。
- 首个短视频条目先用 `preferredForwardBufferDuration = 0` 让 `AVPlayer` 采用系统自动低延迟目标，`readyToPlay` 后再扩展为 12 秒持续缓冲；这与复刻 App 对相邻条目优先快速起播的策略一致。
- DEBUG 构建只输出不含作品 ID、Cookie、token 或 query 的 `[DouTV] playback-ready ms=…` 诊断，供真实网络首次加载与切换条目计时。
- 推荐队列在剩余四条时提前取下一页，而不是等到只剩一条时才发起请求。
- 视频详情、相关推荐、评论回复、翻译和弹幕等通用只读脚本复用 `/jingxuan` 页面上下文；只有作者主页、个人页和直播站才切换到各自的专用页面。这样避免视频详情页安全 SDK 未就绪时等待到超时。
- 消息脚本在 Swift 参数缺省时使用 `notice_group=700`、`max_time=0`、`is_mark_read=0`，避免 JavaScriptCore 抛出未定义变量并保持只读默认行为。
- WebKit 受保护只读请求补齐 `x-tt-argus`、`x-secsdk-csrf-token` 和可用的 session DTraits 头，调用方仍不能传入 Cookie 或任意主机。
- 请求页会等待 `byted_acrawler` 存在且 XMLHttpRequest 已被页面安全 SDK 接管；只看到 fetch 钩子时不会把未签名的 XHR 读取当成可用环境。
- 每次页面内读取遇到瞬时 `status < 0` 会按 600 ms、1.2 s 退避重试，最多三次；这与 DouDuo 页面桥的短重试策略一致。
- 精选页若被导航到验证码中间页，会清理 WebView 侧挑战 Cookie，并用主站入口重建一次只读上下文；仍要求验证码时如实报告，不绕过平台验证。
- 这些优化只改变等待时间和缓存顺序，不改变 WebKit 兜底判定、只读边界或任何账号写链路。
- `DouyinClient.requestLatencies` 仅保存方法、URL path、传输类型、状态和耗时，不记录 query、Cookie、token 或响应正文。

## 内存边界

- 全局只保留一个隐藏 WebView，通过页面内导航顺序复用；不同作者、推荐、评论、搜索和直播切换不会叠加多个 WebContent 进程。
- 直播间聊天复用该 WebView 加载真实 `live.douyin.com/<webRID>` 页面，以 1 秒间隔执行只读 DOM 提取。页面保持 0.01 alpha 活性而不是 `isHidden`，避免 WebKit 暂停页面计时器和官方 WebSocket 消息投递；聊天轮询跳过安全 SDK 请求桥等待，但页面一旦需要验证码仍会把错误交回 UI。
- 所有 WebKit 只读请求通过单租约队列串行执行，禁止并发覆盖页面 URL、Cookie 或 `window.__doutvWebKitResult`。
- 请求页保持温热 120 秒，避免短时间连续打开评论、搜索、作者或相关推荐时反复冷启动安全 SDK；暂停销毁前额外保留 500 ms，避开私有 WebKit 的 navigation-transition 断言。
- crawler 页面禁用图片资源；每次脚本执行完成后清空 `window.__doutvWebKitResult`，避免保留上一页完整 JSON。
- `URLCache` 限制为 64 MB 内存 / 256 MB 磁盘；短视频始终保留当前播放器和后 3 条预热播放器，下一条使用系统低延迟缓冲并 preroll，更远条目约 15 秒预缓冲；直播预缓冲 8 秒，并让下一间在窗口底层持续静音解码。低电量、网络类型和热状态不降低预热数量；进入后台、离开对应播放上下文、收到内存警告或超出有界窗口时立即释放，回到前台后恢复。
- 直播聊天只保留最近 200 条。作品、搜索和 feed 仅保留轻量元数据，封面由 `LazyVGrid`/`AsyncImage` 按可见区域加载。
- tvOS 27.2 模拟器完整登录态链路（作者两页、推荐、评论、搜索、直播）采样峰值约 479 MB；测试同时验证 crawler 主动释放后不再持有页面。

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
- WebKit crawler 已在 tvOS 27.2 模拟器中真实加载作者页、执行页面安全 SDK、得到非空 `aweme_list`，并验证分页游标和跨页去重。
- WebKit 集成测试必须继续验证单实例复用、空闲释放和完整登录态多接口链路。
- 脚本异常必须显式返回错误，不能静默展示空列表。
- Swift 回退路径必须与主路径解析同一响应结构。
- 线上接口变化时，先更新脚本和固定响应测试，再改 UI。
