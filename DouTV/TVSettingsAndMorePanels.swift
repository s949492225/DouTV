import DouTVCore
import SwiftUI

struct TVSettingsScreen: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    @FocusState private var focused: SettingsFocus?
    @State private var showKeywordEditor = false
    @State private var confirmClearCache = false

    private enum SettingsFocus: Hashable {
        case quality(FeedVideoQuality)
        case danmaku(FeedDanmakuDensity)
        case startsMuted
        case ambient
        case blockedKeywords
        case showsAds
        case clearSearchHistory
        case clearCache
        case resetPlayback
    }

    var body: some View {
        TVPageGlassScaffold(
            accessibilityIdentifier: "doutv.settings.page"
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    qualitySection
                    playbackPreferencesSection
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
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .defaultFocus($focused, .quality(.auto))
        .onExitCommand {
            onShowNavigation()
        }
        .fullScreenCover(isPresented: $showKeywordEditor) {
            TVBlockedKeywordsScreen(model: model)
        }
        .alert("清除媒体缓存？", isPresented: $confirmClearCache) {
            Button("清除", role: .destructive) {
                model.clearMediaCache()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会清除网络图片和视频响应缓存，不会退出登录或删除账号数据。")
        }
        .task {
            model.refreshCacheUsage()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("设置")
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                Text("清晰度、播放、推荐与存储")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
    }

    private var qualitySection: some View {
        TVSettingsSection(
            title: "清晰度",
            subtitle: "自动会使用当前作品最清晰的可播放档位"
        ) {
            HStack(spacing: TVDesign.controlSpacing) {
                ForEach(FeedVideoQuality.allCases) { quality in
                    Button {
                        model.setVideoQuality(quality)
                    } label: {
                        VStack(spacing: 7) {
                            Text(quality.title)
                                .font(
                                    .system(
                                        size: TVDesign.bodySize,
                                        weight: .semibold
                                    )
                                )
                            if model.videoQuality == quality {
                                Capsule()
                                    .fill(TVDesign.accent)
                                    .frame(width: 34, height: 4)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                    }
                    .buttonStyle(
                        TVSettingsChoiceStyle(
                            isSelected: model.videoQuality == quality
                        )
                    )
                    .focused($focused, equals: .quality(quality))
                    .accessibilityIdentifier(
                        "doutv.settings.quality.\(quality.rawValue)"
                    )
                }
            }
        }
    }

    private var recommendationSection: some View {
        TVSettingsSection(
            title: "推荐",
            subtitle: "关键词过滤与推荐内容开关"
        ) {
            VStack(
                alignment: .leading,
                spacing: TVDesign.controlSpacing
            ) {
                settingsAction(
                    title: "屏蔽关键词",
                    detail: model.blockedKeywords.isEmpty
                        ? "未设置"
                        : "已屏蔽 \(model.blockedKeywords.count) 个",
                    symbol: "eye.slash.fill",
                    focus: .blockedKeywords,
                    identifier: "doutv.settings.blocked-keywords"
                ) {
                    showKeywordEditor = true
                }
                settingsAction(
                    title: model.showsAds ? "显示广告" : "隐藏广告",
                    detail: "控制推荐流中的广告内容",
                    symbol: "megaphone.fill",
                    focus: .showsAds,
                    identifier: "doutv.settings.ads"
                ) {
                    model.toggleShowsAds()
                }
            }
        }
    }

    private var playbackPreferencesSection: some View {
        TVSettingsSection(
            title: "播放偏好",
            subtitle: "沿用参考 App 中适合电视的播放设置"
        ) {
            VStack(alignment: .leading, spacing: TVDesign.controlSpacing) {
                HStack(spacing: TVDesign.controlSpacing) {
                    settingsAction(
                        title: model.ambientEnabled ? "环境光已开" : "环境光已关",
                        detail: "视频留白跟随画面颜色",
                        symbol: "sun.max.fill",
                        focus: .ambient,
                        identifier: "doutv.settings.ambient"
                    ) {
                        model.toggleAmbient()
                    }
                    settingsAction(
                        title: model.startsMuted
                            ? "打开时默认静音"
                            : "打开时恢复声音",
                        detail: "仅影响下次启动",
                        symbol: "speaker.slash.fill",
                        focus: .startsMuted,
                        identifier: "doutv.settings.starts-muted"
                    ) {
                        model.toggleStartsMuted()
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("弹幕显示")
                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                    HStack(spacing: TVDesign.controlSpacing) {
                        ForEach(FeedDanmakuDensity.allCases) { density in
                            Button {
                                model.setDanmakuDensity(density)
                            } label: {
                                VStack(spacing: 7) {
                                    Text(density.title)
                                        .font(
                                            .system(
                                                size: TVDesign.bodySize,
                                                weight: .semibold
                                            )
                                        )
                                    if model.danmakuDensity == density {
                                        Capsule()
                                            .fill(TVDesign.accent)
                                            .frame(width: 34, height: 4)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 76)
                            }
                            .buttonStyle(
                                TVSettingsChoiceStyle(
                                    isSelected: model.danmakuDensity == density
                                )
                            )
                            .focused($focused, equals: .danmaku(density))
                            .accessibilityIdentifier(
                                "doutv.settings.danmaku.\(density.rawValue)"
                            )
                        }
                    }
                }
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
                settingsAction(
                    title: "清除媒体缓存",
                    detail: ByteCountFormatter.string(
                        fromByteCount: model.cacheBytes,
                        countStyle: .file
                    ),
                    symbol: "externaldrive.fill",
                    focus: .clearCache,
                    identifier: "doutv.settings.clear-cache"
                ) {
                    model.refreshCacheUsage()
                    confirmClearCache = true
                }
            }
        }
    }

    private func settingsAction(
        title: String,
        detail: String,
        symbol: String,
        focus: SettingsFocus,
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

struct TVPlaybackMorePanel: View {
    @ObservedObject var model: FeedViewModel
    let onClose: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: Action?
    @Namespace private var panelFocusScope

    private enum Action: Hashable {
        case dislike
        case watchLater
        case refresh
        case speed(Float)
        case playPause
        case seekBackward
        case seekForward
        case previous
        case next
        case mute
        case autoplay
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))

            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    contentSection
                    transportSection
                }
                .padding(TVDesign.panelContentInset)
            }
            .scrollIndicators(.hidden)
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape)
        .overlay {
            TVDesign.floatingPageShape
                .stroke(Color.clear, lineWidth: 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("更多操作面板")
                .accessibilityIdentifier("doutv.playback.more.surface")
        }
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .watchLater)
        .onExitCommand(perform: onClose)
        .onAppear {
            focused = .watchLater
            resetFocus(in: panelFocusScope)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("当前作品更多操作")
        .accessibilityIdentifier("doutv.playback.more.panel")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("更多")
                .font(.system(size: TVDesign.titleSize, weight: .bold))
            Text(
                model.current?.desc.isEmpty == false
                    ? model.current?.desc ?? "当前作品"
                    : "当前作品"
            )
            .font(.system(size: TVDesign.secondarySize, weight: .medium))
            .foregroundStyle(TVDesign.secondaryText)
            .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TVDesign.panelHeaderInset)
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var contentSection: some View {
        TVSettingsSection(
            title: "内容",
            subtitle: "推荐反馈与本机保存"
        ) {
            VStack(spacing: TVDesign.controlSpacing) {
                moreAction(
                    title: "不感兴趣",
                    detail: model.selectedChannel == .recommended
                        ? "减少此类推荐"
                        : "仅推荐流可用",
                    symbol: "hand.thumbsdown",
                    focus: .dislike
                ) {
                    onClose()
                    model.dislikeCurrent()
                }
                .disabled(model.selectedChannel != .recommended)

                moreAction(
                    title: model.currentIsInWatchLater
                        ? "移出稍后再看"
                        : "加入稍后再看",
                    detail: "只修改当前账号的稍后再看",
                    symbol: model.currentIsInWatchLater
                        ? "clock.badge.xmark"
                        : "clock.badge.checkmark",
                    focus: .watchLater
                ) {
                    Task { await model.toggleCurrentWatchLater() }
                }
                .disabled(model.current == nil)

                moreAction(
                    title: "刷新当前内容流",
                    detail: model.selectedChannel == .following
                        ? "重新加载关注流"
                        : "重新加载推荐视频",
                    symbol: "arrow.clockwise",
                    focus: .refresh
                ) {
                    Task { await model.refreshCurrentPlaybackPage() }
                }
            }
        }
    }

    private var transportSection: some View {
        TVSettingsSection(
            title: "播放",
            subtitle: "播放控制会立即作用于当前内容"
        ) {
            VStack(spacing: TVDesign.controlSpacing) {
                HStack(spacing: 10) {
                    ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { rate in
                        Button {
                            model.setPlaybackRate(rate)
                        } label: {
                            Text(
                                rate == 1
                                    ? "正常"
                                    : String(format: "%g×", rate)
                            )
                            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 58)
                        }
                        .buttonStyle(
                            TVSettingsChoiceStyle(
                                isSelected: model.playbackRate == rate
                            )
                        )
                        .focused($focused, equals: .speed(rate))
                        .accessibilityIdentifier("doutv.more.speed.\(rate)")
                    }
                }

                moreAction(
                    title: model.isPlaying ? "暂停播放" : "继续播放",
                    detail: model.isPlaying ? "暂停当前视频" : "恢复当前视频",
                    symbol: model.isPlaying ? "pause.fill" : "play.fill",
                    focus: .playPause
                ) {
                    model.togglePlayback()
                }
                moreAction(
                    title: "快退 10 秒",
                    detail: "回到稍前画面",
                    symbol: "gobackward.10",
                    focus: .seekBackward
                ) {
                    model.seek(by: -10)
                }
                moreAction(
                    title: "快进 10 秒",
                    detail: "跳到稍后画面",
                    symbol: "goforward.10",
                    focus: .seekForward
                ) {
                    model.seek(by: 10)
                }
                moreAction(
                    title: "上一条",
                    detail: "切换到前一条视频",
                    symbol: "backward.end.fill",
                    focus: .previous
                ) {
                    onClose()
                    model.advance(.previous)
                }
                moreAction(
                    title: "下一条",
                    detail: "切换到后一条视频",
                    symbol: "forward.end.fill",
                    focus: .next
                ) {
                    onClose()
                    model.advance(.next)
                }
                moreAction(
                    title: model.isMuted ? "恢复声音" : "静音",
                    detail: model.isMuted ? "重新打开音频" : "保留画面，关闭声音",
                    symbol: model.isMuted
                        ? "speaker.wave.2.fill"
                        : "speaker.slash.fill",
                    focus: .mute
                ) {
                    model.toggleMuted()
                }
                moreAction(
                    title: model.autoNext ? "自动连播已开" : "单条循环中",
                    detail: model.autoNext ? "播完自动下一条" : "播完重播当前条",
                    symbol: "play.square.stack",
                    focus: .autoplay
                ) {
                    model.toggleAutoNext()
                }
            }
        }
    }

    private func moreAction(
        title: String,
        detail: String,
        symbol: String,
        focus: Action,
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
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        }
        .buttonStyle(TVSettingsActionStyle())
        .focused($focused, equals: focus)
        .accessibilityIdentifier("doutv.more.\(focusIdentifier(focus))")
    }

    private func focusIdentifier(_ focus: Action) -> String {
        switch focus {
        case .dislike: "dislike"
        case .watchLater: "watch-later"
        case .refresh: "refresh"
        case .speed: "speed"
        case .playPause: "play-pause"
        case .seekBackward: "seek-back"
        case .seekForward: "seek-forward"
        case .previous: "previous"
        case .next: "next"
        case .mute: "mute"
        case .autoplay: "autoplay"
        }
    }
}

private struct TVBlockedKeywordsScreen: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?
    @State private var input = ""
    @State private var feedback: String?

    private enum Field: Hashable {
        case input
        case add
        case keyword(String)
    }

    var body: some View {
        TVModalScaffold(width: 920) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("按关键词屏蔽视频")
                            .font(.system(size: TVDesign.heroSize, weight: .bold))
                        Text("过滤推荐流中标题、作者或音乐包含关键词的内容")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }

                    TVSettingsSection(
                        title: "添加关键词",
                        subtitle: "一次输入一个词，可省略 #"
                    ) {
                        HStack(spacing: TVDesign.controlSpacing) {
                            TextField("例如：美食、vlog、旅行", text: $input)
                                .textFieldStyle(.plain)
                                .font(.system(size: TVDesign.bodySize, weight: .medium))
                                .padding(.horizontal, 20)
                                .frame(maxWidth: .infinity, minHeight: 72)
                                .background(
                                    Color.white.opacity(0.07),
                                    in: RoundedRectangle(
                                        cornerRadius: 20,
                                        style: .continuous
                                    )
                                )
                                .focused($focused, equals: .input)
                                .onSubmit(add)
                                .accessibilityIdentifier(
                                    "doutv.blocked-keywords.input"
                                )

                            Button("添加") {
                                add()
                            }
                            .buttonStyle(TVSettingsActionStyle(shapeRadius: 20))
                            .focused($focused, equals: .add)
                            .disabled(
                                input.trimmingCharacters(
                                    in: .whitespacesAndNewlines
                                ).isEmpty
                            )
                            .accessibilityIdentifier(
                                "doutv.blocked-keywords.add"
                            )
                        }

                        if let feedback {
                            Text(feedback)
                                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                                .foregroundStyle(.orange)
                                .accessibilityIdentifier(
                                    "doutv.blocked-keywords.feedback"
                                )
                        }
                    }

                    TVSettingsSection(
                        title: "已屏蔽（\(model.blockedKeywords.count)）",
                        subtitle: model.blockedKeywords.isEmpty
                            ? "尚未屏蔽任何关键词"
                            : "点按关键词可取消屏蔽"
                    ) {
                        if model.blockedKeywords.isEmpty {
                            Text("尚未屏蔽任何关键词")
                                .font(.system(size: TVDesign.bodySize, weight: .medium))
                                .foregroundStyle(TVDesign.secondaryText)
                                .frame(minHeight: 72)
                        } else {
                            LazyVGrid(
                                columns: [
                                    GridItem(
                                        .adaptive(minimum: 180, maximum: 280),
                                        spacing: 12
                                    )
                                ],
                                alignment: .leading,
                                spacing: 12
                            ) {
                                ForEach(model.blockedKeywords, id: \.self) { keyword in
                                    Button {
                                        model.removeBlockedKeyword(keyword)
                                        feedback = "已取消屏蔽：\(keyword)"
                                    } label: {
                                        HStack(spacing: 8) {
                                            Text("#\(keyword)")
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                            Image(systemName: "xmark.circle.fill")
                                        }
                                        .font(
                                            .system(
                                                size: TVDesign.secondarySize,
                                                weight: .semibold
                                            )
                                        )
                                        .padding(.horizontal, 16)
                                        .frame(minHeight: 56)
                                    }
                                    .buttonStyle(TVSettingsActionStyle(shapeRadius: 18))
                                    .focused($focused, equals: .keyword(keyword))
                                    .accessibilityLabel("取消屏蔽 \(keyword)")
                                    .accessibilityIdentifier(
                                        "doutv.blocked-keywords.item"
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(TVDesign.dialogContentInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 820)
        }
        .defaultFocus($focused, .input)
        .onExitCommand {
            dismiss()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(180))
            focused = .input
        }
        .accessibilityIdentifier("doutv.blocked-keywords.panel")
    }

    private func add() {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        let before = model.blockedKeywords.count
        model.addBlockedKeyword(value)
        if model.blockedKeywords.count > before {
            input = ""
            feedback = "已添加，新的推荐会按此关键词过滤"
        } else {
            feedback = "这个词已经在屏蔽列表中"
        }
    }
}

struct TVAboutScreen: View {
    let onShowNavigation: () -> Void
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
        TVPageGlassScaffold(
            accessibilityIdentifier: "doutv.about.page"
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    versionSection
                    projectSection
                    releaseSection
                }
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
        ) as? String ?? "0.2.19"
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
        "设置与关于改为独立全屏页面。",
        "当前作品控制移动到播放页右栏“更多”。",
        "我的页改为六标签内容库和六列电视网格。",
        "补齐搜索分类、消息、评论互动、直播关注和播放偏好。"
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
        .focusSection()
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
