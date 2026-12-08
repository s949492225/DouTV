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
- 推送 tag 前，发布提交必须已经合并到 `main` 并推送到 `origin/main`。
- tag 提交必须是远端 `main` 的祖先；未合并到 `main` 的 tag 不允许发布。
- 每次发布只允许产生一个 GitHub Actions 运行，即 `v*` tag 触发的 `Release IPA`。
- 同步发布分支或 `main` 不得触发 CI。CI 只用于 Pull Request 或手动运行，避免与发布构建重复。

发布提交至少包含：

1. `project-tv.yml` 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`。
2. `docs/releases/vX.Y.Z.md` 版本变化说明。
3. 已生成的 `DouTV.xcodeproj`。
4. 对应测试和文档更新。

## GitHub Actions

推送 `v*` tag 后，`.github/workflows/release.yml` 会：

1. 验证版本号、Release Notes、同名远端分支和 tag 指向同一提交，并确认 tag 提交已包含在 `origin/main`。
2. 构建 Release tvOS App。
3. 打包 `Payload/DouTV.app` 为未签名 IPA。
4. 生成 `SHA256SUMS.txt`。
5. 创建草稿 Release，上传 IPA 与校验文件并验证资产名称、大小和可用摘要。
6. 验证通过后才公开 Release，并标记为 Latest。

GitHub Release 标题固定为 `DouTV tvOS X.Y.Z (vX.Y.Z)`，同时显示版本号与完整 tag。Release 正文由工作流自动组装，必须包含：

- 明确的版本号与 tag。
- 当前版本 `docs/releases/vX.Y.Z.md` 中的修复和变化内容。
- 本次 GitHub Actions 自动构建的直达链接与发布提交链接。
- IPA、`SHA256SUMS.txt` 和侧载限制。

工作流也会拒绝没有同名发布分支、未合并到 `main`、版本号不一致、缺少 Release Notes、已存在同名 Release 或资产校验失败的发布。

`CI` 与 `Release IPA` 必须使用同一个固定 Xcode 26.3；runner 默认 Xcode 不具备工程所需的新版 tvOS SDK，不能作为构建基线。Release 打包使用 `macos-15` runner，并与本地通用 Release 构建保持同一发布基线。

Release workflow 只在轻量 Ubuntu job 校验 tag、分支、版本、发布说明和 `main` 合并状态，然后在单个 macOS runner 中构建 Release tvOS app、打包并发布，不运行全量 Core/JavaScriptCore/UI 测试。功能测试必须在合并到 `main` 和推送 tag 前按 [`testing.md`](testing.md) 只选择改动范围执行。CI 只在 Pull Request 或手动运行时做 generic tvOS 编译验证，普通分支和 `main` push 不启动第二个 Action。
