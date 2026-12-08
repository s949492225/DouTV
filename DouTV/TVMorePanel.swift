import SwiftUI

struct TVMorePanel: View {
    @ObservedObject var model: FeedViewModel
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: MoreFocus?

    private enum MoreFocus: Hashable {
        case speed(Float)
        case playPause
        case previous
        case next
        case seekBackward
        case seekForward
        case mute
        case autoplay
        case refresh
        case clearSearchHistory
        case resetPlayback
    }

    var body: some View {
        TVModalScaffold(width: 1_120) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    playbackSection
                    HStack(alignment: .top, spacing: TVDesign.moduleSpacing) {
                        recommendationSection
                            .frame(
                                maxWidth: .infinity,
                                alignment: .topLeading
                            )
                        dataSection
                            .frame(
                                maxWidth: .infinity,
                                alignment: .topLeading
                            )
                    }
                }
                .padding(TVDesign.dialogContentInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 880)
        }
        .defaultFocus($focused, .speed(1))
        .onExitCommand {
            isPresented = false
            dismiss()
        }
        .overlay {
            Color.clear
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放设置")
                .accessibilityIdentifier("doutv.more.panel")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("播放设置")
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                Text("调整播放、推荐刷新和本机数据")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            playbackStatusBadge
        }
    }

    private var playbackStatusBadge: some View {
        Label(
            model.isPlaying ? "播放中" : "已暂停",
            systemImage: model.isPlaying ? "play.fill" : "pause.fill"
        )
        .font(.system(size: TVDesign.bodySize, weight: .semibold))
        .padding(.horizontal, 20)
        .frame(minHeight: 58)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().tvStrokeInside(
                Color.white.opacity(0.1),
                lineWidth: 1
            )
        }
        .accessibilityIdentifier("doutv.settings.playback.state")
    }

    private var playbackSection: some View {
        TVSettingsSection(
            title: "播放",
            subtitle: "倍速与控制会立即作用于当前播放器"
        ) {
            VStack(alignment: .leading, spacing: TVDesign.controlSpacing) {
                HStack(spacing: TVDesign.controlSpacing) {
                    ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { rate in
                        Button {
                            model.setPlaybackRate(rate)
                        } label: {
                            VStack(spacing: 8) {
                                Text(
                                    rate == 1
                                        ? "正常"
                                        : String(format: "%g×", rate)
                                )
                                .font(
                                    .system(
                                        size: TVDesign.bodySize,
                                        weight: .semibold
                                    )
                                )
                                if model.playbackRate == rate {
                                    Capsule()
                                        .fill(TVDesign.accent)
                                        .frame(width: 34, height: 4)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 82)
                        }
                        .buttonStyle(
                            TVSettingsChoiceStyle(
                                isSelected: model.playbackRate == rate
                            )
                        )
                        .focused($focused, equals: .speed(rate))
                        .accessibilityIdentifier("doutv.speed.\(rate)")
                    }
                }
                .focusSection()

                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 16),
                        count: 3
                    ),
                    spacing: TVDesign.controlSpacing
                ) {
                    settingsAction(
                        title: model.isPlaying ? "暂停播放" : "继续播放",
                        detail: model.isPlaying ? "暂停当前视频" : "恢复当前视频",
                        symbol: model.isPlaying ? "pause.fill" : "play.fill",
                        focus: .playPause,
                        identifier: "doutv.settings.playpause"
                    ) {
                        model.togglePlayback()
                    }
                    settingsAction(
                        title: "快退 10 秒",
                        detail: "回到稍前画面",
                        symbol: "gobackward.10",
                        focus: .seekBackward,
                        identifier: "doutv.seek.back"
                    ) {
                        model.seek(by: -10)
                    }
                    settingsAction(
                        title: "快进 10 秒",
                        detail: "跳过稍后画面",
                        symbol: "goforward.10",
                        focus: .seekForward,
                        identifier: "doutv.seek.forward"
                    ) {
                        model.seek(by: 10)
                    }
                    settingsAction(
                        title: "上一条",
                        detail: "切换到前一条视频",
                        symbol: "backward.end.fill",
                        focus: .previous,
                        identifier: "doutv.short.previous"
                    ) {
                        model.advance(.previous)
                        isPresented = false
                        dismiss()
                    }
                    settingsAction(
                        title: "下一条",
                        detail: "切换到后一条视频",
                        symbol: "forward.end.fill",
                        focus: .next,
                        identifier: "doutv.short.next"
                    ) {
                        model.advance(.next)
                        isPresented = false
                        dismiss()
                    }
                    settingsAction(
                        title: model.isMuted ? "恢复声音" : "静音",
                        detail: model.isMuted ? "重新打开音频" : "保留画面，关闭声音",
                        symbol: model.isMuted
                            ? "speaker.wave.2.fill"
                            : "speaker.slash.fill",
                        focus: .mute,
                        identifier: "doutv.mute"
                    ) {
                        model.toggleMuted()
                    }
                    settingsAction(
                        title: model.autoNext ? "自动连播已开" : "单条循环中",
                        detail: model.autoNext ? "播完自动下一条" : "播完重播当前条",
                        symbol: "play.square.stack",
                        focus: .autoplay,
                        identifier: "doutv.autoplay"
                    ) {
                        model.toggleAutoNext()
                    }
                }
            }
        }
    }

    private var recommendationSection: some View {
        TVSettingsSection(
            title: "推荐",
            subtitle: "重新获取当前推荐或关注流"
        ) {
            settingsAction(
                title: "刷新当前内容流",
                detail: model.selectedChannel == .following
                    ? "重新加载关注流"
                    : "重新加载推荐视频",
                symbol: "arrow.clockwise",
                focus: .refresh,
                identifier: "doutv.more.refresh"
            ) {
                dismiss()
                Task { await model.refreshCurrentPlaybackPage() }
            }
        }
    }

    private var dataSection: some View {
        TVSettingsSection(
            title: "数据",
            subtitle: "只影响本机偏好，不修改抖音账号内容"
        ) {
            HStack(spacing: TVDesign.controlSpacing) {
                settingsAction(
                    title: "清除搜索记录",
                    detail: "移除本机最近搜索",
                    symbol: "clock.arrow.circlepath",
                    focus: .clearSearchHistory,
                    identifier: "doutv.settings.clear-search-history"
                ) {
                    model.clearSearchHistory()
                    model.showToast("搜索记录已清除")
                }
                settingsAction(
                    title: "恢复默认设置",
                    detail: "正常速度、开启声音、单条循环",
                    symbol: "arrow.counterclockwise",
                    focus: .resetPlayback,
                    identifier: "doutv.settings.reset-playback"
                ) {
                    model.resetPlaybackSettings()
                }
            }
        }
    }

    private func settingsAction(
        title: String,
        detail: String,
        symbol: String,
        focus: MoreFocus,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .semibold))
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    Text(detail)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        }
        .buttonStyle(TVSettingsActionStyle())
        .focused($focused, equals: focus)
        .accessibilityIdentifier(identifier)
    }
}

struct TVAboutPanel: View {
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: AboutFocus?
    @State private var phoneDestination: AboutPhoneDestination?

    private enum AboutFocus: Hashable {
        case repository
        case feedback
    }

    private struct AboutPhoneDestination: Identifiable {
        let id: String
        let title: String
        let url: URL
        let instruction: String
    }

    var body: some View {
        TVModalScaffold(width: 1_120) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    versionSection
                    releaseSection
                    projectSection
                }
                .padding(TVDesign.dialogContentInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 880)
        }
        .defaultFocus($focused, .repository)
        .onExitCommand {
            isPresented = false
            dismiss()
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
        .accessibilityIdentifier("doutv.about.panel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 24) {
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
        ) as? String ?? "0.2.17"
    }

    private var buildNumber: String {
        Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "18"
    }

    private var repositoryURL: URL {
        URL(string: "https://github.com/s949492225/DouTV")!
    }

    private var issuesURL: URL {
        URL(string: "https://github.com/s949492225/DouTV/issues")!
    }

    private let releaseHighlights = [
        "统一页面、弹窗和浮层的磨砂玻璃材质与内向发丝高光。",
        "播放键改为点按切换播放，快速双击刷新当前内容流。",
        "重做设置与关于页，补上数据重置和项目入口。",
        "优化搜索、我的、直播和个人页的间距、对齐和焦点边界。"
    ]
}

private struct TVSettingsSection<Content: View>: View {
    let title: String
    let subtitle: String
    let content: () -> Content

    init(
        title: String,
        subtitle: String,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text(subtitle)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tvModuleSurface()
    }
}

private struct TVSettingsChoiceStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVSettingsChoiceBody(
            configuration: configuration,
            isSelected: isSelected
        )
    }
}

private struct TVSettingsChoiceBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .background(
                isFocused
                    ? Color.white.opacity(0.94)
                    : Color.white.opacity(isSelected ? 0.12 : 0.055),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused
                            ? Color.white
                            : Color.white.opacity(isSelected ? 0.18 : 0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.035 : 1)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVSettingsActionStyle: ButtonStyle {
    var shapeRadius: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        TVSettingsActionBody(
            configuration: configuration,
            shapeRadius: shapeRadius
        )
    }
}

private struct TVSettingsActionBody: View {
    let configuration: ButtonStyleConfiguration
    let shapeRadius: CGFloat
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .padding(.horizontal, 18)
            .foregroundStyle(.white)
            .background(
                isFocused
                    ? Color.white.opacity(0.18)
                    : Color.white.opacity(0.055),
                in: RoundedRectangle(
                    cornerRadius: shapeRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: shapeRadius,
                    style: .continuous
                )
                .tvStrokeInside(
                    isFocused
                        ? Color.white
                        : Color.white.opacity(0.065),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.02 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.16) : .clear,
                radius: 12
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.82 : 1)
                    : 0.42
            )
    }
}
