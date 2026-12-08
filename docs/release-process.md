# DouTV 发布流程

每次包含功能、交互、网络、资源或构建变化的改动，都必须发布一个新版本号。

## 版本规则

- 使用语义化版本：`vMAJOR.MINOR.PATCH`。
- 修复发布后回归问题 → PATCH，例如 `v0.2.1`。
- 增加兼容功能或数据能力 → MINOR，例如 `v0.3.0`。
- 不兼容的数据/交互架构变化 → MAJOR。

## 分支与 tag

每个版本必须同时存在同名分支和 tag：

- 分支：`v0.2.0`
- tag：`v0.2.0`
- 二者必须指向同一个提交。

发布提交至少包含：

1. `project-tv.yml` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。
2. `docs/releases/vX.Y.Z.md` 版本变化说明。
3. 已生成的 `DouTV.xcodeproj`。
4. 对应测试和文档更新。

## GitHub Actions

推送 `v*` tag 后，`.github/workflows/release.yml` 会：

1. 验证版本号、Release Notes、同名远端分支和 tag 指向同一提交。
2. 运行 Core 和 JavaScriptCore 测试。
3. 构建 Release tvOS App。
4. 打包 `Payload/DouTV.app` 为未签名 IPA。
5. 生成 `SHA256SUMS.txt`。
6. 创建草稿 Release，上传 IPA 与校验文件并验证资产名称、大小和可用摘要。
7. 验证通过后才公开 Release，并标记为 Latest。

GitHub Release 标题固定为 `DouTV tvOS X.Y.Z (vX.Y.Z)`，同时显示版本号与完整 tag。Release 正文由工作流自动组装，必须包含：

- 明确的版本号与 tag。
- 当前版本 `docs/releases/vX.Y.Z.md` 中的修复和变化内容。
- 本次 GitHub Actions 自动构建的直达链接与发布提交链接。
- IPA、`SHA256SUMS.txt` 和侧载限制。

工作流也会拒绝没有同名发布分支、版本号不一致、缺少 Release Notes、已存在同名 Release 或资产校验失败的发布。

`CI` 与 `Release IPA` 必须使用同一个固定 Xcode 26.3；runner 默认 Xcode 不具备工程所需的新版 tvOS SDK，不能作为构建基线。

Release workflow 先在轻量 Ubuntu job 校验 tag、分支、版本和发布说明，然后在同一个 macOS runner 内后台执行 Core + JavaScriptCore 测试，同时前台构建 tvOS Release app；构建完成后等待验证结果，再打包并发布。这样既避免测试阻塞构建，也避免多个 `macos-15` job 因容量限制排队。CI 使用同一策略，让 Core + JavaScriptCore 验证与 tvOS `build-for-testing` 在同机并行。
