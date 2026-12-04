# DouTV tvOS 移植说明

## 为什么是独立目标

原 DouDuo 的默认界面围绕触摸、竖屏视频和 iOS 安全区构建，并且用隐藏 `WKWebView` 承担抖音请求签名。tvOS SDK 不提供 WebKit，因此直接给 iOS target 增加 tvOS platform 会同时遇到交互和依赖两类不兼容。

DouTV 采用独立应用目标：

- `Packages/DouTVCore`：数据模型、推荐队列、播放状态、遥控器映射和焦点路由。
- `DouTV/`：tvOS SwiftUI 界面、AVPlayer 外壳、二维码登录、JavaScriptCore 脚本桥和 URLSession 客户端。
- `DouDuo/DYNativeSign.swift`：直接复用的纯 Swift `a_bogus` 签名实现。

iOS 工程和原有源码保持不变，便于继续同步上游修复。

## 焦点模型

顶层焦点按以下顺序移动：

1. 频道栏：关注、推荐、直播。
2. 播放按钮。
3. 右侧操作栏：点赞、评论、收藏、更多。

短视频播放区采用 YouTube Shorts 式方向语义：

- 上：上一条视频。
- 下：下一条视频。
- 左：进入顶部频道栏。
- 右：进入右侧互动栏。
- Select：播放 / 暂停。

进入频道栏或互动栏后，方向键用于在当前控件组内移动；互动栏左方向返回视频。Menu 优先关闭 sheet，其次收起控制层。

## 控制层

- 初始显示频道栏、作品信息、进度和操作栏。
- 播放中 5 秒无操作后自动收起。
- 任意方向键、播放/暂停键或新的焦点会重新显示控制层。
- 暂停时控制层不自动收起。

## 数据链路

请求脚本在 JavaScriptCore 中组装参数并裁剪原始 JSON；它只能调用宿主注入的 `req`。Swift 校验相对路径和主机，计算 `a_bogus` 后由 URLSession 发送。媒体播放使用 `AVURLAsset`，并携带抖音网页 Referer 与 User-Agent。

详细选型见 [tvos-request-engine.md](tvos-request-engine.md)。

登录使用 Passport 原生二维码流程，并支持扫码后的短信二次验证。登录时 App 生成并绑定 P-256 密钥，写接口使用 `bd-ticket-guard` 票据签名；点赞、收藏、评论发布都走同一条已登录会话。

## 验收

自动化覆盖：

- 推荐队列去重、过滤不可播放条目、边界翻页。
- 控制层显示/隐藏。
- 遥控器按键映射。
- 频道与操作栏焦点移动。
- 数字与时长格式化。
- SM3 标准测试向量。
- JavaScriptCore 请求桥、脚本映射和异常传播。
- tvOS UI 元素和遥控器驱动的评论/频道流程。

人工验收：

- Apple TV 4K 遥控器上下左右与 Select 的焦点路径。
- 播放/暂停键和 Menu 行为。
- 竖屏、横屏视频的环境光与字幕安全区域。
- 5 秒自动隐藏与暂停时常驻。
