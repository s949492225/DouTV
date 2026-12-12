<p align="center">
  <img src="docs/brand/app-icon.png" width="220" alt="DouTV Apple TV 抖音客户端图标">
</p>

# DouTV：Apple TV 版抖音

**DouTV 是一个开源的 Apple TV 版抖音客户端。** 在 Apple TV 4K 和 tvOS 上，你可以直接用 Siri Remote 刷推荐、关注、直播、搜索、评论和个人内容。界面围绕电视观看重新设计，支持全屏短视频、遥控器单步切换、Select 暂停并唤起的进度轨道、长按连续定位和全屏直播。

> **English:** DouTV is an unofficial, open-source **Douyin client for Apple TV and tvOS**. It brings a remote-first Douyin experience to Apple TV 4K with full-screen short videos, live streaming, search, comments, and account libraries.

`Apple TV 版抖音` · `Apple TV 抖音` · `抖音 Apple TV 客户端` · `tvOS 抖音` · `Douyin for Apple TV` · `Douyin tvOS` · `Apple TV 短视频` · `Siri Remote`

如果你正在搜索“Apple TV 版抖音”“抖音 Apple TV 客户端”或“tvOS 抖音”，可以直接从本仓库的 Releases 安装体验。

[下载最新版](https://github.com/s949492225/DouTV/releases/latest) · [安装说明](#下载与安装) · [功能概览](#功能概览) · [本地构建](#本地构建)

> [!IMPORTANT]
> 本项目非官方、无授权，仅面向 Apple TV 侧载，不提交 App Store。Release 中的 IPA 未签名，需要自备开发证书重新签名后安装。抖音名称、商标和内容权利归其权利人所有。

<p align="center">
  <img src="docs/screenshots/doutv-feed.png" width="49%" alt="Apple TV 版抖音真实播放界面">
  <img src="docs/screenshots/doutv-sidebar.png" width="49%" alt="Apple TV 抖音客户端真实导航界面">
  <br>
  <img src="docs/screenshots/doutv-author-panel.png" width="49%" alt="Apple TV 抖音客户端作者资料与作品面板">
</p>

截图来自当前 App 在 tvOS 27.2 Apple TV 模拟器中的真实网络会话，不是设计稿或手机版截图。视频、侧栏和作者面板均使用真实抖音请求。

## 为什么在 Apple TV 上刷抖音

- **真正为电视遥控器设计。** 视频焦点上下单步切换，左右分别打开作者页和操作栏；Select 暂停当前视频并显示进度轨道，进入轨道后左右才执行 Seek，长按连续定位。Play/Pause、快速双击刷新和 Menu 分层返回都使用明确的 tvOS 焦点状态机。
- **完整的 Apple TV 大屏体验。** 视频与直播全屏沉浸，导航和侧面板以悬浮玻璃层出现，没有常驻 Tab Bar，也不会把手机页面等比放大。
- **保留抖音核心能力。** 推荐、关注、直播、搜索、登录、扫码与短信验证、点赞、收藏、评论、弹幕、作者页和个人内容库均保留。
- **原生请求优先。** `JavaScriptCore + URLSession + a_bogus + SecSDK` 是快速主路径；只有只读请求被页面安全层拒绝时才启用隐藏、不可聚焦的 WebKit crawler，写操作始终走原生登录票据。
- **登录与内容缓存按稳定账号隔离。** 登录 Cookie 和票据持久化在本机；推荐启动快照与个人内容缓存使用稳定账号身份，不受会话凭据轮换影响，退出或切换账号后不会复用旧账号缓存。

## 功能概览

- 侧栏顶部为 **我的/登录**，随后是 **关注、推荐、直播、搜索、消息**，分隔线后提供一级 **设置** 与 **关于**。导航采用 Apple TV app 风格、四周 40 pt 屏幕边距的圆角烟熏玻璃浮层、白色胶囊焦点和单色图标，不使用会与 Menu 和沉浸播放冲突的 tvOS `TabView`。
- 所有可以通过 Menu 呼出主导航的整页与全屏播放页面，都在物理屏幕 `(60, 60)` 显示 60×60 pt 被动菜单标识；非播放页标题位于菜单右侧 36 pt 并与其垂直居中，不进入焦点树、不响应 Select，遥控器物理 Menu 键仍是唯一操作入口。
- 推荐流可匿名浏览，并在再次打开时先过滤最近十分钟启动快照中的已看作品；已看 ID 在换片时立即写入账号级增量记录，启动快照同时携带自身的已看集合和当前条状态，即使 tvOS 在延迟合并前终止进程也不会把同一作品恢复为未看。网络作品 ID 优先使用官方字符串字段，避免超长数字在 JavaScript 中丢精度；若缓存全部看过则等待新网络内容。推荐续页不把非空页的 `has_more=false` 当硬终止，并以当前作品后 12 条为队列目标。关注流需要登录。短视频支持单步上下切换、作者/操作栏焦点导航、Select 暂停并唤起的进度轨道、进度轨道左右 Seek 与长按连续定位、Play/Pause 点按播放/暂停并显示状态、快速双击刷新当前内容流、恢复播放后五秒自动隐藏进度和 Menu 分层返回。
- 视频右栏按作者头像、点赞、收藏、评论、更多排列。视频焦点右键进入上次使用的操作按钮，默认作者头像；按下视频区暂停当前视频并显示进度轨道。
- 评论和回复使用右侧可聚焦面板，与左侧导航统一保留 40 pt 四周屏幕边距；提供快捷反应、系统听写和完整 tvOS 键盘输入。查看评论时播放不暂停。
- 评论支持分页楼中楼、对具体回复继续回复、图片展示、官方表情和逐条翻译；弹幕与评论共享侧面板，弹幕可按时跳转和发送。
- 登录使用原生扫码流程，并保留扫码后的短信验证码输入。点赞、收藏、评论发布和关注使用原生 Cookie 与 `bd-ticket-guard` 写链路。
- 作者详情是 600 pt 宽的悬浮玻璃页，四周距屏幕边缘 40 pt，ScrollView 视口固定内缩 24 pt，直接覆盖暂停中的全屏视频；容器与左侧菜单面板共用 `ultraThinMaterial`、34 pt 连续圆角、描边、高光和投影，包含头像、昵称、IP 属地、简介、获赞/关注/粉丝统计和唯一的双列作品网格。短资料页可完整显示两行作品；打开作者面板立即暂停当前视频，关闭后保持暂停。播放页作者面板不自动定位当前作品，独立作者播放页内再次选择作品会直接同页换片。
- 直播分为频道浏览、全屏播放器和横向频道页脚。浏览页卡片固定预留焦点缩放与阴影空间，聚焦后仍保留左右和底部安全边距。播放中按上呼出页脚，左右只移动焦点，按下后才切换频道；直播播放/暂停只由遥控器 Play/Pause 键控制，控件层不提供可聚焦的播放按钮；直播聊天使用同样保留 40 pt 四周边距的独立悬浮侧面板。
- 搜索使用暗色影子输入控件进入完整 tvOS 键盘流程，支持热搜、300 ms 防抖联想、结果分页和本地最近搜索记录。
- “我的”顶部只保留获赞、关注、粉丝，默认焦点分别落在登录资料头或关注指标。“作品、私密作品、喜欢、收藏、观看历史、稍后再看”六个 Tab 使用内容自适应宽度、完整胶囊焦点和即时选中；内容库的“作品”是唯一作品入口。
- 搜索、“我的”、直播浏览、消息、设置和关于统一使用 plain page，不再使用整页大圆角卡片，内容直接铺在环境背景上并使用局部模块表面。页面标题与左上菜单同一水平带，从菜单右侧留 36 pt，字号 32 pt；分区和内容标题不超过 28 pt。
- 内容库视频由应用根层全屏播放页打开，“我的”、来源分类、卡片、队列、滚动和分页保持挂载。关闭播放页会恢复来源卡片，并以暂停状态恢复后台推荐快照，避免不可见视频继续输出声音。
- 关注与粉丝是应用根路由栈中的独立全屏 plain page，不使用卡片、`ProfilePage` 子路由或额外的“关系路由”；左上角提供不可聚焦的返回标识，Menu 返回原指标并保留列表实例、滚动位置和分页游标。消息支持全部、评论、赞、@、粉丝和系统分组，关联作品可在当前播放器继续播放。
- 原生 `JavaScriptCore + URLSession + a_bogus + SecSDK` 是首选请求路径；被页面安全层拒绝时，才使用 MIT 许可的 `AppleTVWebViewKit` 启动隐藏、只读的私有 WebKit crawler。
- 内容库、作者首屏、作者分页、预取和相关推荐会在队列入口再次校验 HTTP(S) 播放地址并按作品 ID 去重。整页只有图片、图集、失效地址或重复作品时会按前进游标继续补取，最多 8 页，并在安全上限处显示可恢复状态。
- `DOUTV_UI_FIXTURE=1` 使用固定的测试内容标识；封面和头像仍通过 HTTP(S) 网络获取，应用包不内置媒体数据。

当前版本不包含完整手机私信、作品发布/上传、评论相册选图、离线下载和礼物支付。这些能力依赖手机输入、相册、后台文件或支付流程；DouTV 不提供看似可用但实际残缺的入口。能力范围与验证边界见 [能力对照](docs/upstream-parity.md)。

## 交流

欢迎加入 [DouTV Telegram 交流群](https://t.me/+c_eFFGUZ2f9kOWJl)。新成员需要先完成由 `@GroupHelpBot` 提供的入群验证，验证通过后自动加入。

## 下载与安装

请从 [GitHub Releases](https://github.com/s949492225/DouTV/releases) 的 **Assets** 下载：

- `DouTV-X.Y.Z-unsigned.ipa`：未签名 tvOS 侧载包。
- `SHA256SUMS.txt`：IPA 的 SHA-256 校验值。

不要下载 “Source code” 压缩包代替安装包。下载后在两个文件所在目录校验：

```bash
shasum -a 256 -c SHA256SUMS.txt
```

随后使用支持 tvOS 的签名或侧载工具，以自己的开发证书重新签名并安装。本项目不提供证书、签名服务或设备配置描述文件。

## 常见问题

### DouTV 是官方 Apple TV 版抖音吗？

不是。DouTV 是开源、非官方、无授权的侧载项目，与抖音及 Apple 均无隶属关系，不通过 App Store 分发。

### 如何在 Apple TV 上安装抖音客户端？

从 Releases 下载未签名 IPA 和 SHA-256 文件，校验后使用自己的 Apple Developer 证书和支持 tvOS 的签名工具安装。Apple TV 真机需要开启开发者模式并配置开发签名。

### Apple TV 版抖音可以登录、评论和看直播吗？

可以。项目保留扫码登录、短信二次验证、关注、推荐、直播、搜索、点赞、收藏、评论、弹幕、作者页和个人内容库。写操作使用原生登录 Cookie 与票据，不经过隐藏 WebKit。

### DouTV 支持哪些 Apple TV 设备？

项目构建目标为 tvOS 18 及以上，适用于运行对应 tvOS 版本的 Apple TV。实际安装还取决于所用签名工具的兼容性。

## 遥控器约定

- **短视频视频焦点**：上/下只切换一条视频；左打开当前作者面板，右进入右栏上次使用的按钮；Select 暂停当前视频、显示进度轨道并获得焦点；Play/Pause 点按切换播放/暂停，快速双击刷新当前推荐或关注视频。
- **进度轨道焦点**：左/右执行自适应步长 Seek，长按连续加速定位；上/下被轨道消费并保持焦点；Menu 隐藏进度并回到视频。
- **右栏焦点**：上/下只在作者、点赞、收藏、评论、更多之间移动，右保持在当前按钮，左或 Menu 回到视频焦点。
- **评论、作者、搜索和键盘**：各自隔离焦点。面板打开时方向键不会切换底层视频；Menu 只关闭最上层。
- **直播播放器**：上呼出频道页脚，Select 显示控件；页脚中左右只移动焦点，Select 切换频道，下或 Menu 关闭页脚；直播左右不 Seek。
- **启动与加载**：启动加载表面和播放失败恢复按钮始终持有唯一焦点，Menu 不会因为焦点为空而漏到 tvOS 主屏。
- **我的与内容库**：登录后默认聚焦关注指标，未登录聚焦登录资料头；向下进入当前内容库 Tab。Tab 获得焦点即选中，向下进入首个可播放作品；作品只保留内容库 Tab 一个入口。
- **全局 Menu 顺序**：系统键盘/弹窗 → 应用内的评论、作者、直播页脚或控件层 → 侧栏 → 在内容根界面打开侧栏。Menu 不会在用完应用层面前穿透退出 App。

完整且具有优先级的交互契约见 [tvOS UI 与交互规格](docs/tvos-design-spec.md)。

## 本地构建

需要 macOS、tvOS 18+ 部署目标、[XcodeGen](https://github.com/yonaskolb/XcodeGen) 和可解析 Swift Package 的网络环境。发布工作流固定使用 **Xcode 26.3**；本机可以使用兼容的新版本，但正式 Release 以 GitHub Actions 使用的固定环境为准。

```bash
brew install xcodegen
xcodegen generate --spec project-tv.yml

xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTV \
  -configuration Debug \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

`project-tv.yml` 是唯一工程描述文件，用于生成 `DouTV.xcodeproj`。

需要在本机运行时，打开 `DouTV.xcodeproj`，选择 `DouTV` scheme 和 Apple TV 模拟器或真机。真机运行需要配置自己的 Apple ID 与 tvOS 开发签名。

## 验证

统一验证脚本会运行 `DouTVCore` 测试、重新生成工程、运行 JavaScriptCore 请求桥测试，并完成 tvOS app 与测试目标的通用构建：

```bash
zsh ./scripts/test-tv.sh
```

安装 tvOS 模拟器运行时后，可额外启用 UI、私有 WebKit 和真实抖音联调测试：

```bash
RUN_TVOS_SIMULATOR_TESTS=1 \
RUN_WEBKIT_TESTS=1 \
RUN_LIVE_TESTS=1 \
zsh ./scripts/test-tv.sh
```

WebKit 测试会验证隐藏 crawler 的私有运行时与真实页面安全 SDK；Live 测试需要网络，部分登录态用例需要先在本机完成扫码登录。涉及请求兜底、作者页 crawler、Cookie 桥或私有 WebKit 的改动，必须运行 `DouTVWebKitTests`。涉及网络、认证、请求、媒体、评论或直播发现的改动，还必须运行 macOS JavaScriptCore 与 Live 集成测试。

自动化不能替代设备验收。遥控器焦点、Menu 分层、焦点底板、直播页脚、文本输入和可访问性仍需按 [tvOS 验收清单](docs/tvos-design-spec.md#10-验收检查点ai-完成后逐项自检) 手动核对。当前实现审查和 Apple 设计结论分别见 [tvOS UI Review](docs/tvos-ui-review.md) 与 [Apple Design Review](docs/apple-design-review.md)。

## 发布

发布分支和 tag 使用相同的语义版本号，并且必须保留：

```text
分支：vMAJOR.MINOR.PATCH
tag： vMAJOR.MINOR.PATCH
```

发布前按顺序完成：

1. 从准备发布的提交创建同名分支，例如 `v0.2.2`。
2. 更新 `project-tv.yml` 中的 `MARKETING_VERSION` 和 `CURRENT_PROJECT_VERSION`，再运行 `xcodegen generate --spec project-tv.yml`，提交生成后的 `DouTV.xcodeproj`。
3. 新增 `docs/releases/vX.Y.Z.md`，记录修复、变化、验证和侧载限制。该文件必须包含一行完全匹配 `## 修复内容` 的标题。
4. 运行与改动范围对应的完整测试，然后提交发布内容。
5. 推送版本分支，合并到 `main` 并推送 `main`。发布 tag 必须指向已经进入 `main` 的提交。
6. 创建并推送同名 tag：

```bash
git push origin refs/heads/vX.Y.Z:refs/heads/vX.Y.Z
git switch main
git merge --ff-only vX.Y.Z
git push origin main
git tag vX.Y.Z
git push origin refs/tags/vX.Y.Z:refs/tags/vX.Y.Z
```

一次发布只允许产生一个 GitHub Actions 运行。版本分支和 `main` 同步不会自动触发 CI；自动 CI 仅用于 Pull Request 或手动运行，发布构建只由最终的 `v*` tag 触发。

推送 `v*` tag 后，[release.yml](.github/workflows/release.yml) 会：

1. 校验 tag、远端同名分支、提交、`MARKETING_VERSION`、Release Notes，以及 tag 提交是否已经包含在远端 `main`。
2. 使用固定的 Xcode 26.3 构建 Release tvOS app。
3. 打包 `Payload/DouTV.app`，生成 `DouTV-X.Y.Z-unsigned.ipa` 与 `SHA256SUMS.txt`。
4. 先创建草稿 GitHub Release，核对资产名称、大小和摘要。
5. 校验通过后才公开 Release，并将标题设为 `DouTV tvOS X.Y.Z (vX.Y.Z)`、标记为 Latest。

工作流不会覆盖已经存在的 Release。若自动触发失败，可手动运行 `Release IPA` 工作流并输入已经推送的 tag；修复问题后应重新走版本校验，而不是替换已公开资产的校验值。完整规则见 [发布流程](docs/release-process.md)。

## 目录

- `DouTV/`：tvOS SwiftUI 界面、播放器、登录和原生请求实现。
- `Packages/DouTVCore/`：推荐队列、播放状态、遥控器映射、焦点路由和作者作品分页模型。
- `DouTV/NativeSupport/`：当前 tvOS App 使用的原生签名与设备特征辅助代码。
- `.github/workflows/`：CI、Release 构建、IPA 打包与发布。
- `docs/`：tvOS 设计规范、请求引擎、能力对照和版本说明。

## 来源与许可

项目使用 GPL-3.0 许可。部分原生签名实现与项目上游见 [NOTICE](NOTICE)、[LICENSE](LICENSE) 和 [DouDuo](https://github.com/81199000/DouDuo)。

抖音名称、商标和内容权利归其权利人所有。本项目不提供、不存储、不分发视频内容；使用第三方接口时需遵守相关服务条款和当地法律。私有 WebKit 仅在侧载环境中作为只读兜底，升级 tvOS 后可能失效。
