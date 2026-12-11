import DouTVCore
import SwiftUI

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
        case quality(FeedVideoQuality)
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
                    qualitySection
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
                    title: "快退 \(Int(model.progressSeekStep)) 秒",
                    detail: "回到稍前画面",
                    symbol: "gobackward",
                    focus: .seekBackward
                ) {
                    model.seek(by: -model.progressSeekStep)
                }
                moreAction(
                    title: "快进 \(Int(model.progressSeekStep)) 秒",
                    detail: "跳到稍后画面",
                    symbol: "goforward",
                    focus: .seekForward
                ) {
                    model.seek(by: model.progressSeekStep)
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

    @ViewBuilder
    private var qualitySection: some View {
        if hasVideoQualityChoices {
            TVSettingsSection(
                title: "清晰度",
                subtitle: "默认自动；切换后保留当前播放位置"
            ) {
                HStack(spacing: 10) {
                    ForEach(FeedVideoQuality.allCases) { quality in
                        Button {
                            model.setVideoQuality(quality)
                        } label: {
                            VStack(spacing: 6) {
                                Text(quality.title)
                                    .font(
                                        .system(
                                            size: TVDesign.secondarySize,
                                            weight: .semibold
                                        )
                                    )
                                if model.videoQuality == quality {
                                    Capsule()
                                        .fill(TVDesign.accent)
                                        .frame(width: 30, height: 4)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 58)
                        }
                        .buttonStyle(
                            TVSettingsChoiceStyle(
                                isSelected: model.videoQuality == quality
                            )
                        )
                        .focused(
                            $focused,
                            equals: .quality(quality)
                        )
                        .accessibilityValue(
                            model.videoQuality == quality
                                ? "已选择"
                                : "未选择"
                        )
                        .accessibilityIdentifier(
                            "doutv.more.quality.\(quality.rawValue)"
                        )
                    }
                }
            }
        }
    }

    private var hasVideoQualityChoices: Bool {
        model.current?.gears?.contains(where: { $0.resolution > 0 }) == true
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
        case .quality(let quality): "quality-\(quality.rawValue)"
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
