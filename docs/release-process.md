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
5. 生成 SHA-256。
6. 创建 GitHub Release 并上传 IPA 与校验文件。

工作流也会拒绝没有同名发布分支、版本号不一致或缺少 Release Notes 的 tag。
