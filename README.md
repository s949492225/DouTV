<p align="center">
  <img src="docs/brand/app-icon.png" width="128" alt="DouTV icon">
</p>

# DouTV

DouTV 是 [DouDuo](https://github.com/81199000/DouDuo) 的 Apple TV 移植版。它保留原项目的默认推荐流信息结构，并重新设计为适合大屏、遥控器和焦点导航的 tvOS 客户端。

> 非官方、无授权项目。抖音名称、商标和内容权利归其权利人所有。本项目不提供、不存储、不分发内容。

![DouTV 默认推荐界面](docs/screenshots/doutv-feed.png)

## 当前范围

- 默认推荐界面：视频作为全屏内容，左侧显示作者与作品信息，右侧只保留点赞、收藏和评论。
- Apple TV 焦点系统：侧边栏、视频区、左右操作栏、评论面板和直播频道都使用 tvOS 的原生焦点、缩放与系统材质。
- 遥控器交互遵循 Apple TV 版 YouTube Shorts 逻辑：视频焦点下上下单步切换、左右轻按快退/快进 10 秒、长按进入 2×–4× 倍速；按压视频区打开右栏按钮区并默认聚焦点赞；播放/暂停只由 Play/Pause 键和控件层按钮控制。
- 大屏播放：短视频和直播播放页均全屏沉浸，不保留常驻侧边栏入口或顶栏；竖屏视频周围使用封面环境光，横屏视频铺满可用区域。默认单条循环，可在「我的 → 设置」改为播完自动下一条，并提供 ±10 秒跳转和进度显示。
- 登录与互动：电视显示二维码，手机抖音扫码登录；支持短信二次验证输入、点赞、收藏、发表评论和评论读取。
- 推荐流不要求登录：未登录时直接加载匿名推荐数据；登录后继续使用同一推荐入口并同步可用互动状态。
- 频道与搜索：侧边栏提供关注、推荐、直播、搜索和我的；搜索使用 tvOS 屏幕键盘并保留最近记录。
- 网络链路：使用 `JavaScriptCore + URLSession + 原生 a_bogus 签名`，不依赖 tvOS 不提供的 WebKit。
- 演示与 UI 测试模式：`DOUTV_UI_FIXTURE=1` 使用本地固定内容，可离线验证遥控器焦点和界面层级。

本移植只保留默认界面，不包含原版的简洁、极简和 iPhone Duo 经典布局，也不包含折叠屏、手势快进、手机相册、私信输入等手机专属交互。

抖音接口可能调整或触发平台风控；相关错误会以可恢复的电视端提示呈现，不会静默伪装成功。

## 构建

需要 Xcode 16 或更新版本、tvOS 18+ SDK 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
brew install xcodegen
xcodegen generate --spec project-tv.yml
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO \
  build
```

打开 `DouTV.xcodeproj`，选择 `DouTV` scheme 和 Apple TV 模拟器或真机运行。真机安装需要使用自己的 Apple ID 与 tvOS 开发配置。

## 验证

跨平台核心测试：

```bash
cd Packages/DouTVCore
swift test
```

tvOS 编译与测试目标编译：

```bash
xcodegen generate --spec project-tv.yml
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTV \
  -destination 'generic/platform=tvOS' \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing
```

JavaScriptCore 请求桥测试：

```bash
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTVJavaScriptTests \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

真实抖音联调测试（推荐流、媒体地址、二维码和直播列表）：

```bash
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTVLiveTests \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

安装 tvOS 模拟器运行时后：

```bash
xcodebuild \
  -project DouTV.xcodeproj \
  -scheme DouTV \
  -destination 'platform=tvOS Simulator,name=Apple TV' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

UI 测试通过 `XCUIRemote` 发送方向键、长按和 Select，验证沉浸式视频焦点、右栏两态导航、评论输入、搜索、登录、直播页脚和全屏直播播放器，而不是沿用触摸点击假设。

完整交互契约与视觉审查结论见 [docs/tvos-ui-review.md](docs/tvos-ui-review.md)。

所有 tvOS 界面、焦点、遥控器、输入和可访问性改动必须以 [docs/tvos-design-spec.md](docs/tvos-design-spec.md) 为唯一规范；根目录 [AGENTS.md](AGENTS.md) 要求后续实现完整读取并逐项验证该规范。

Apple 设计审查、10 英尺字号与命中区调整、Liquid Glass 分层和输入降级结论见 [docs/apple-design-review.md](docs/apple-design-review.md)。

## 设计约定

- 所有可操作元素必须有清晰焦点反馈，不使用仅靠悬停才能发现的操作。
- 视频是主内容；控制层只在不遮挡作品主体的位置出现，并在播放 5 秒后自动收起。
- 遥控器 Menu 永远承担“返回上一层 / 收起控制”的系统语义。
- 行内文字控制在一到三行，详情进入独立可聚焦面板。
- 新逻辑优先进入 `Packages/DouTVCore`，先写纯状态与导航测试，再接 SwiftUI。

## WebKit 替代方案

tvOS SDK 不提供 `WebKit.framework`，`WKWebView` 和 `UIWebView` 都不可用。当前实现采用以下边界清晰的组合：

1. `JavaScriptCore` 执行与上游同源的请求参数和 JSON 裁剪脚本。
2. JavaScript 只能调用一个宽度很窄的 `req` 桥，不能访问 DOM、Cookie、`XMLHttpRequest` 或任意 URL。
3. 脚本桥只放行白名单域名下的只读 GET；点赞、收藏和发表评论走独立的原生 POST 路径，必须同时具备登录 Cookie 与 `bd-ticket-guard` 票据签名。
4. Swift 原生解析保留为脚本故障回退，两层不会并发写账号数据。

详细比较与登录方案见 [docs/tvos-request-engine.md](docs/tvos-request-engine.md)。

## 来源与许可

本项目源自 [DouDuo](https://github.com/81199000/DouDuo)，沿用其 GPL-3.0 许可与上游说明。原生 `a_bogus` 签名实现来自 DouDuo 移植的 [Amor5207/douyin-tv](https://github.com/Amor5207/douyin-tv)，详见 [NOTICE](NOTICE) 与 [LICENSE](LICENSE)。

上游完整 iPhone / iPad 文档保存在 [UPSTREAM_README.md](UPSTREAM_README.md)。
