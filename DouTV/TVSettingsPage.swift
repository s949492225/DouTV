import DouTVCore
import SwiftUI

struct TVSettingsPage: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    @FocusState private var focused: SettingsFocus?
    @State private var showKeywordEditor = false
    @State private var confirmClearCache = false
    @State private var menuGuardUntil: TimeInterval = 0

    private enum SettingsFocus: Hashable {
        case quality(FeedVideoQuality)
        case danmakuEnabled
        case danmakuDensity(FeedDanmakuDensity)
        case danmakuFontSize(FeedDanmakuFontSize)
        case danmakuWeight(FeedDanmakuWeight)
        case danmakuTopMargin(FeedDanmakuTopMargin)
        case startsMuted
        case ambient
        case blockedKeywords
        case showsAds
        case clearSearchHistory
        case clearCache
        case resetPlayback
    }

    var body: some View {
        TVPageScaffold(
            accessibilityIdentifier: "doutv.settings.page"
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    VStack(
                        alignment: .leading,
                        spacing: TVDesign.moduleSpacing
                    ) {
                        qualitySection
                        playbackPreferencesSection
                        HStack(
                            alignment: .top,
                            spacing: TVDesign.moduleSpacing
                        ) {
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
                    .padding(.horizontal, TVDesign.focusClearance)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .defaultFocus($focused, .quality(.auto))
        .onExitCommand(perform: handleMenuExit)
        .fullScreenCover(
            isPresented: $showKeywordEditor,
            onDismiss: {
                menuGuardUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
            }
        ) {
            TVBlockedKeywordsDialog(model: model)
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

    private func handleMenuExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        onShowNavigation()
    }

    private var header: some View {
        TVPageMenuTitleRow(
            title: "设置",
            accessibilityIdentifier: "doutv.settings.title"
        )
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
            subtitle: "控制画面氛围、启动声音与弹幕样式"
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
                    settingsAction(
                        title: model.danmakuEnabled
                            ? "关闭视频弹幕"
                            : "显示视频弹幕",
                        detail: "控制视频画面上方的滚动弹幕",
                        symbol: model.danmakuEnabled
                            ? "captions.bubble.fill"
                            : "captions.bubble",
                        focus: .danmakuEnabled,
                        identifier: "doutv.settings.danmaku-enabled"
                    ) {
                        model.toggleDanmaku()
                    }
                    Text("弹幕密度")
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
                            .focused($focused, equals: .danmakuDensity(density))
                            .disabled(!model.danmakuEnabled)
                            .accessibilityIdentifier(
                                "doutv.settings.danmaku.\(density.rawValue)"
                            )
                        }
                    }

                    danmakuChoiceRowLabel("弹幕字号")
                    HStack(spacing: TVDesign.controlSpacing) {
                        ForEach(FeedDanmakuFontSize.allCases) { fontSize in
                            danmakuChoiceButton(
                                title: fontSize.title,
                                accessibilityCategory: "弹幕字号",
                                isSelected: model.danmakuFontSize == fontSize,
                                focus: .danmakuFontSize(fontSize),
                                identifier:
                                    "doutv.settings.danmaku.font-size." +
                                    fontSize.rawValue
                            ) {
                                model.setDanmakuFontSize(fontSize)
                            }
                        }
                    }

                    danmakuChoiceRowLabel("弹幕字重")
                    HStack(spacing: TVDesign.controlSpacing) {
                        ForEach(FeedDanmakuWeight.allCases) { weight in
                            danmakuChoiceButton(
                                title: weight.title,
                                accessibilityCategory: "弹幕字重",
                                displayWeight: weight.swiftUIWeight,
                                isSelected: model.danmakuWeight == weight,
                                focus: .danmakuWeight(weight),
                                identifier:
                                    "doutv.settings.danmaku.weight." +
                                    weight.rawValue
                            ) {
                                model.setDanmakuWeight(weight)
                            }
                        }
                    }

                    danmakuChoiceRowLabel("顶部距离")
                    HStack(spacing: TVDesign.controlSpacing) {
                        ForEach(FeedDanmakuTopMargin.allCases) { margin in
                            danmakuChoiceButton(
                                title: margin.title,
                                accessibilityCategory: "弹幕顶部距离",
                                isSelected: model.danmakuTopMargin == margin,
                                focus: .danmakuTopMargin(margin),
                                identifier:
                                    "doutv.settings.danmaku.top-margin." +
                                    margin.rawValue
                            ) {
                                model.setDanmakuTopMargin(margin)
                            }
                        }
                    }
                }
            }
        }
    }

    private func danmakuChoiceRowLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .foregroundStyle(TVDesign.secondaryText)
    }

    private func danmakuChoiceButton(
        title: String,
        accessibilityCategory: String,
        displayWeight: Font.Weight = .semibold,
        isSelected: Bool,
        focus: SettingsFocus,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Text(title)
                    .font(
                        .system(
                            size: TVDesign.bodySize,
                            weight: displayWeight
                        )
                    )
                if isSelected {
                    Capsule()
                        .fill(TVDesign.accent)
                        .frame(width: 34, height: 4)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(TVSettingsChoiceStyle(isSelected: isSelected))
        .focused($focused, equals: focus)
        .disabled(!model.danmakuEnabled)
        .accessibilityLabel("\(accessibilityCategory) \(title)")
        .accessibilityValue(isSelected ? "已选择" : "未选择")
        .accessibilityIdentifier(identifier)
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
private struct TVBlockedKeywordsDialog: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?
    @State private var input = ""
    @State private var feedback: String?

    private enum Field: Hashable {
        case add
        case keyword(String)
    }

    var body: some View {
        TVDialogScaffold(width: 920) {
            ScrollView {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("按关键词屏蔽视频")
                            .font(
                                .system(
                                    size: TVDesign.pageContentTitleSize,
                                    weight: .bold
                                )
                            )
                        Text("过滤推荐流中标题、作者或音乐包含关键词的内容")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }

                    TVSettingsSection(
                        title: "添加关键词",
                        subtitle: "一次输入一个词，可省略 #"
                    ) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(
                                spacing: TVDesign.inputAdjacentContentSpacing
                            ) {
                                TVShadowTextInput(
                                    text: $input,
                                    prompt: "例如：美食、vlog、旅行",
                                    accessibilityIdentifier:
                                        "doutv.blocked-keywords.input",
                                    height: TVDesign.inputHeight,
                                    multiline: false,
                                isExternallyFocused: focused == nil,
                                    onSubmit: add
                                )

                                Button("添加") {
                                    add()
                                }
                                .buttonStyle(
                                    TVSettingsActionStyle(shapeRadius: 20)
                                )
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
                                    .font(
                                        .system(
                                            size: TVDesign.secondarySize,
                                            weight: .medium
                                        )
                                    )
                                    .foregroundStyle(.orange)
                                    .padding(
                                        .top,
                                        TVDesign.inputAdjacentContentSpacing
                                    )
                                    .accessibilityIdentifier(
                                        "doutv.blocked-keywords.feedback"
                                    )
                            }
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
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 820)
        }
        .onExitCommand {
            dismiss()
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
