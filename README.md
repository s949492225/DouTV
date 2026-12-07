<p align="center">
  <img src="docs/brand/app-icon.png" width="320" alt="DouTV tvOS icon">
</p>

# DouTV

DouTV 是 [DouDuo](https://github.com/81199000/DouDuo) 默认体验的独立 tvOS 移植版，而不是把 iPhone 界面直接放大到电视。短视频以 Apple TV 上的 YouTube Shorts 为交互基准，整体视觉以 Apple TV app 的深色影院层级、烟熏玻璃导航和内容货架为参考；DouDuo 只提供内容、接口和功能语义。

> [!IMPORTANT]
> 本项目非官方、无授权，仅面向 Apple TV 侧载，不提交 App Store。Release 中的 IPA 未签名，需要自备开发证书重新签名后安装。

<p align="center">
  <img src="docs/screenshots/doutv-sidebar.png" width="70%" alt="DouTV 当前 Menu 主导航界面">
</p>

以上截图由当前 tvOS UI 测试在 Apple TV 4K 模拟器中自动截取。

## 当前能力

- 侧栏顶部为 **我的/登录**，随后是 **关注、推荐、直播、搜索**，分隔线后提供一级 **设置** 与 **关于**。导航采用 Apple TV app 风格、四周 40 pt 屏幕边距的圆角烟熏玻璃浮层、白色胶囊焦点和单色图标，不使用会与 Menu 和沉浸播放冲突的 tvOS `TabView`。
- 推荐流可匿名浏览；关注流需要登录。短视频全屏播放，支持单步上下切换、左右快进/快退、长按倍速、播放/暂停、自动收起控制层和 Menu 分层返回。
- 视频右栏按作者头像、点赞、收藏、评论排列。按下视频区进入右栏并默认聚焦作者头像，不切换播放状态。
- 评论和回复使用右侧可聚焦面板，与左侧导航统一保留 40 pt 四周屏幕边距；提供快捷反应、系统听写和完整 tvOS 键盘输入。查看评论时播放不暂停。
- 评论支持分页楼中楼、对具体回复继续回复、图片展示、官方表情和逐条翻译；弹幕与评论共享侧面板，弹幕可按时跳转和发送。
- 登录使用原生扫码流程，并保留扫码后的短信验证码输入。点赞、收藏、评论发布和关注使用原生 Cookie 与 `bd-ticket-guard` 写链路。
- 作者详情是 700×1000 pt、四周距屏幕边缘 40 pt、直接覆盖全屏视频的悬浮玻璃页，容器与左侧菜单面板共用 `ultraThinMaterial`、34 pt 连续圆角、描边、高光和投影；包含头像、昵称、IP 属地、简介、获赞/关注/粉丝统计和双列作品网格，不额外叠加封面氛围或第二层材质。“相关”视图展示网络相关推荐，作品仍在当前播放器内切换。
- 直播分为频道浏览、全屏播放器和横向频道页脚。播放中按上呼出页脚，左右只移动焦点，按下后才切换频道；直播聊天使用同样保留 40 pt 四周边距的独立悬浮侧面板。
- 搜索使用暗色影子输入控件进入完整 tvOS 键盘流程，支持热搜、300 ms 防抖联想、结果分页和本地最近搜索记录。
- “我的”展示网络资料、喜欢、收藏、观看历史、稍后再看，以及收藏音乐、合集和短剧。账号库先恢复账号隔离缓存，再联网刷新；退出或切换账号不会复用旧账号数据。
- 消息、关系与收藏专题使用独立悬浮页，不再全部贴边弹出；消息支持全部、评论、赞、@、粉丝和系统分组，关联作品可在当前播放器继续播放。
- 原生 `JavaScriptCore + URLSession + a_bogus + SecSDK` 是首选请求路径；被页面安全层拒绝时，才使用 MIT 许可的 `AppleTVWebViewKit` 启动隐藏、只读的私有 WebKit crawler。
- `DOUTV_UI_FIXTURE=1` 使用固定的测试内容标识；封面和头像仍通过 HTTP(S) 网络获取，应用包不内置媒体数据。

当前不移植完整手机私信、作品发布/上传、评论相册选图、离线下载和礼物支付。它们依赖手机输入、相册、后台文件或支付流程；DouTV 不提供看似可用但实际残缺的入口。逐项对照及剩余真机验证项见 [上游能力对照](docs/upstream-parity.md)。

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

## 遥控器约定

- **短视频视频焦点**：上/下切换一条视频；左/右快退/快进约 10 秒；长按左/右进入 2×、3×、4× 倍速，松开恢复；按下呼出控件并进入右栏；Play/Pause 全局切换播放。
- **右栏焦点**：上/下/左/右只在按钮间移动；左到边界或 Menu 退出右栏并恢复视频焦点。
- **评论、作者、搜索和键盘**：各自隔离焦点。面板打开时方向键不会切换底层视频；Menu 只关闭最上层。
- **直播播放器**：上呼出频道页脚，Select 显示控件；页脚中左右只移动焦点，Select 切换频道，下或 Menu 关闭页脚。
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

`project-tv.yml` 生成 tvOS 工程 `DouTV.xcodeproj`；根目录的 `project.yml` 属于上游 iOS 工程，不是 DouTV 的 tvOS 构建入口。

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
5. 先推送版本分支，再创建并推送同名 tag：

```bash
git push origin refs/heads/vX.Y.Z:refs/heads/vX.Y.Z
git tag vX.Y.Z
git push origin refs/tags/vX.Y.Z:refs/tags/vX.Y.Z
```

推送 `v*` tag 后，[release.yml](.github/workflows/release.yml) 会：

1. 校验 tag、远端同名分支、提交、`MARKETING_VERSION` 与 Release Notes。
2. 运行 Core 和 JavaScriptCore 测试。
3. 使用固定的 Xcode 26.3 构建 Release tvOS app。
4. 打包 `Payload/DouTV.app`，生成 `DouTV-X.Y.Z-unsigned.ipa` 与 `SHA256SUMS.txt`。
5. 先创建草稿 GitHub Release，核对资产名称、大小和摘要。
6. 校验通过后才公开 Release，并将标题设为 `DouTV tvOS X.Y.Z (vX.Y.Z)`、标记为 Latest。

工作流不会覆盖已经存在的 Release。若自动触发失败，可手动运行 `Release IPA` 工作流并输入已经推送的 tag；修复问题后应重新走版本校验，而不是替换已公开资产的校验值。完整规则见 [发布流程](docs/release-process.md)。

## 目录

- `DouTV/`：tvOS SwiftUI 界面、播放器、登录和原生请求实现。
- `Packages/DouTVCore/`：推荐队列、播放状态、遥控器映射、焦点路由和作者作品分页模型。
- `DouDuo/`：从上游复用并做严格边界校验的纯 Swift 签名代码。
- `.github/workflows/`：CI、Release 构建、IPA 打包与发布。
- `docs/`：tvOS 设计规范、请求引擎、能力对照和版本说明。

## 来源与许可

本项目源自 [DouDuo](https://github.com/81199000/DouDuo)，沿用其 GPL-3.0 许可和上游说明。原生 `a_bogus` 签名实现来自 DouDuo 移植的 [Amor5207/douyin-tv](https://github.com/Amor5207/douyin-tv)，详见 [NOTICE](NOTICE) 与 [LICENSE](LICENSE)。

抖音名称、商标和内容权利归其权利人所有。本项目不提供、不存储、不分发视频内容；使用第三方接口时需遵守相关服务条款和当地法律。私有 WebKit 仅在侧载环境中作为只读兜底，升级 tvOS 后可能失效。
