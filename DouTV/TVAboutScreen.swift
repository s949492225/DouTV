import SwiftUI

struct TVAboutScreen: View {
    let onShowNavigation: () -> Void
    @FocusState private var focused: AboutFocus?
    @State private var phoneDestination: AboutPhoneDestination?

    private enum AboutFocus: Hashable {
        case repository
        case feedback
        case release
    }

    private struct AboutPhoneDestination: Identifiable {
        let id: String
        let title: String
        let url: URL
        let instruction: String
    }

    var body: some View {
        TVPageGlassScaffold(
            accessibilityIdentifier: "doutv.about.page",
            style: .plain
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    versionSection
                    projectSection
                    releaseSection
                }
                .padding(
                    .bottom,
                    TVDesign.safeAreaInset + TVDesign.focusClearance
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .defaultFocus($focused, .repository)
        .onExitCommand {
            onShowNavigation()
        }
        .fullScreenCover(item: $phoneDestination) { destination in
            TVPhoneContinuationSheet(
                title: destination.title,
                url: destination.url,
                accessibilityPrefix: destination.id,
                instruction: destination.instruction
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.about.screen")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 24) {
            TVPageMenuIndicator()
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.ultraThinMaterial)
                Image(systemName: "play.rectangle.on.rectangle.fill")
                    .font(.system(size: 42, weight: .semibold))
            }
            .frame(width: 104, height: 104)
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .tvStrokeInside(
                        Color.white.opacity(TVDesign.glassBorderOpacity),
                        lineWidth: 1
                    )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("DouTV")
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                    .accessibilityIdentifier("doutv.about.title")
                Text("非官方 Apple TV 侧载客户端")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
    }

    private var versionSection: some View {
        TVSettingsSection(
            title: "版本",
            subtitle: "安装包与分发信息"
        ) {
            HStack(spacing: TVDesign.controlSpacing) {
                aboutValue(
                    title: "版本",
                    value: appVersion,
                    identifier: "doutv.about.version"
                )
                aboutValue(
                    title: "Build",
                    value: buildNumber,
                    identifier: "doutv.about.build"
                )
                aboutValue(
                    title: "平台",
                    value: "tvOS 18+",
                    identifier: "doutv.about.platform"
                )
                aboutValue(
                    title: "分发",
                    value: "侧载 IPA",
                    identifier: "doutv.about.distribution"
                )
            }
        }
    }

    private var releaseSection: some View {
        TVSettingsSection(
            title: "本版更新",
            subtitle: "v\(appVersion)"
        ) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(releaseHighlights, id: \.self) { highlight in
                    Label(highlight, systemImage: "checkmark.circle.fill")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .focusable()
        .accessibilityElement(children: .combine)
        .focused($focused, equals: .release)
        .focusEffectDisabled()
        .overlay {
            RoundedRectangle(
                cornerRadius: TVDesign.innerControlCornerRadius,
                style: .continuous
            )
            .tvStrokeInside(
                focused == .release
                    ? Color.white
                    : Color.clear,
                lineWidth: focused == .release ? 3 : 0
            )
        }
        .shadow(
            color: focused == .release
                ? Color.white.opacity(0.24)
                : .clear,
            radius: 8
        )
        .animation(
            .easeOut(duration: 0.14),
            value: focused == .release
        )
        .accessibilityLabel("本版更新，\(releaseHighlights.joined(separator: "；"))")
        .accessibilityHint("继续向下滚动可查看完整内容")
        .accessibilityIdentifier("doutv.about.release")
    }

    private var projectSection: some View {
        TVSettingsSection(
            title: "项目与许可",
            subtitle: "GPL-3.0 · 非官方项目"
        ) {
            HStack(spacing: TVDesign.controlSpacing) {
                aboutLink(
                    title: "开源仓库",
                    detail: "在手机上查看源码与 Release",
                    symbol: "chevron.left.forwardslash.chevron.right",
                    focus: .repository,
                    identifier: "doutv.about.repository"
                ) {
                    openPhoneDestination(
                        id: "doutv.about.repository",
                        title: "DouTV 开源仓库",
                        url: repositoryURL,
                        instruction: "用手机相机或浏览器扫码打开项目仓库"
                    )
                }
                aboutLink(
                    title: "问题反馈",
                    detail: "报告问题或提出建议",
                    symbol: "exclamationmark.bubble.fill",
                    focus: .feedback,
                    identifier: "doutv.about.feedback"
                ) {
                    openPhoneDestination(
                        id: "doutv.about.feedback",
                        title: "DouTV 问题反馈",
                        url: issuesURL,
                        instruction: "用手机相机或浏览器扫码打开 GitHub Issues"
                    )
                }
            }

            Text(
                "DouTV 与抖音、Apple 均无隶属关系。抖音名称、内容与商标归其权利人所有。作者页只读兜底使用 MIT 许可的 AppleTVWebViewKit。"
            )
            .font(.system(size: TVDesign.secondarySize, weight: .medium))
            .foregroundStyle(TVDesign.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("doutv.about.attribution")
        }
    }

    private func aboutValue(
        title: String,
        value: String,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
            Text(value)
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .background(
            Color.white.opacity(0.04),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func aboutLink(
        title: String,
        detail: String,
        symbol: String,
        focus: AboutFocus,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 42)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    Text(detail)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                Spacer()
                Image(systemName: "qrcode")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        }
        .buttonStyle(TVSettingsActionStyle(shapeRadius: 20))
        .focused($focused, equals: focus)
        .accessibilityIdentifier(identifier)
    }

    private func openPhoneDestination(
        id: String,
        title: String,
        url: URL,
        instruction: String
    ) {
        phoneDestination = AboutPhoneDestination(
            id: id,
            title: title,
            url: url,
            instruction: instruction
        )
    }

    private var appVersion: String {
        Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.2.39"
    }

    private var buildNumber: String {
        Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "37"
    }

    private var repositoryURL: URL {
        URL(string: "https://github.com/s949492225/DouTV")!
    }

    private var issuesURL: URL {
        URL(string: "https://github.com/s949492225/DouTV/issues")!
    }

    private let releaseHighlights = [
        "图片缓存、评论恢复和消息缓存迁移复刻 App 的稳定策略。",
        "搜索取消、只读请求重试和直播线路兜底更可靠。",
        "作者页双行作品、控件焦点和上下级返回完成修正。",
        "图标改用无静态阴影的 tvOS 双层资源。"
    ]
}
