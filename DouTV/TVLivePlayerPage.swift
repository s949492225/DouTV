import DouTVCore
import SwiftUI
import UIKit

struct TVLivePlayerPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var playback: PlaybackController
    @ObservedObject private var liveWarm = TVLiveWarmController.shared
    let room: DouyinLiveRoom
    let onFocusChanged: ((String) -> Void)?
    let onReturn: () -> Void

    @FocusState private var focused: LivePlayerFocus?
    @Environment(\.resetFocus) private var resetFocus
    @State private var footerVisible = false
    @State private var chatVisible = false
    @State private var qualityPanelVisible = false
    @State private var pendingQualityControlFocus = false
    @State private var activeDialog: LivePlayerDialog?
    @State private var loginDialogWasPresented = false
    @State private var focusTask: Task<Void, Never>?
    @State private var focusGeneration = 0
    @State private var menuDismissGuardUntil: TimeInterval = 0
    @Namespace private var liveFocusScope

    init(
        model: FeedViewModel,
        room: DouyinLiveRoom,
        onFocusChanged: ((String) -> Void)? = nil,
        onReturn: @escaping () -> Void
    ) {
        _model = ObservedObject(wrappedValue: model)
        _playback = ObservedObject(wrappedValue: model.playback)
        self.room = room
        self.onFocusChanged = onFocusChanged
        self.onReturn = onReturn
    }

    private enum LivePlayerFocus: Hashable {
        case player
        case control(LivePlaybackControl)
        case qualityOption(String)
        case retry
        case footer(String)
    }

    private enum LivePlayerDialog: String, Equatable, Identifiable {
        case chatComposer
        case login

        var id: String { rawValue }
    }

    private var activeRoom: DouyinLiveRoom {
        model.currentLiveRoom ?? room
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                VStack(spacing: 0) {
                    playerCanvas
                        .frame(
                            height: footerVisible
                                ? max(420, geometry.size.height * 0.64)
                                : geometry.size.height
                        )
                        .disabled(
                            chatVisible
                                || footerVisible
                                || qualityPanelVisible
                        )
                        .accessibilityHidden(
                            chatVisible
                                || footerVisible
                                || qualityPanelVisible
                        )

                    if footerVisible {
                        contentFooter
                            .frame(height: max(300, geometry.size.height * 0.34))
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                if chatVisible {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)

                        TVLiveChatPanel(
                            model: model,
                            room: activeRoom,
                            onClose: closeChatFromMenu,
                            onCompose: openChatComposerDialog,
                            onRequireLogin: openLiveLogin
                        )
                        .frame(
                            width: TVDesign.trailingPanelWidth,
                            height: TVDesign.trailingPanelHeight(
                                for: geometry.size.height
                            )
                        )
                        .clipShape(TVDesign.floatingPageShape)
                        .overlay {
                            Color.clear
                                .frame(
                                    width: TVDesign.trailingPanelWidth,
                                    height: TVDesign.trailingPanelHeight(
                                        for: geometry.size.height
                                    )
                                )
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("直播聊天边栏")
                                .accessibilityIdentifier(
                                    "doutv.live.chat.panel.frame"
                                )
                        }
                        .padding(TVDesign.trailingPanelScreenInset)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .trailing
                    )
                    .tvTrailingPanelEntrance()
                    .transition(.identity)
                    .zIndex(3)
                }

                if qualityPanelVisible {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        qualityPanel
                            .frame(
                                width: TVDesign.trailingPanelWidth,
                                height: TVDesign.trailingPanelHeight(
                                    for: geometry.size.height
                                )
                            )
                            .padding(TVDesign.trailingPanelScreenInset)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .trailing
                    )
                    .tvTrailingPanelEntrance()
                    .transition(.identity)
                    .zIndex(4)
                }

            }
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .focusScope(liveFocusScope)
        .animation(.easeInOut(duration: 0.22), value: footerVisible)
        .overlay {
            TVRemoteInputObserver(
                isActive: true,
                captureDirectionalPresses: {
                    focused == .player
                        && !model.controlsVisible
                        && !footerVisible
                        && !chatVisible
                        && !qualityPanelVisible
                        && model.playback.playbackError == nil
                },
                onDirectionBegan: handlePlayerDirectionBegan,
                onHoldBegan: { _ in },
                onDirectionEnded: { _, _ in }
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
        .defaultFocus($focused, .player)
        .onAppear {
            model.prepareLiveChat(for: activeRoom)
            requestInitialFocus()
        }
        .onPlayPauseCommand {
            model.toggleLivePlayback()
        }
        .onExitCommand(perform: handleExit)
        .onChange(of: model.controlsVisible) { _, visible in
            guard
                !footerVisible,
                !chatVisible,
                !qualityPanelVisible
            else {
                return
            }
            if visible, model.playback.playbackError == nil {
                if pendingQualityControlFocus {
                    requestFocus(.control(.quality), after: 80) {
                        model.controlsVisible
                            && activeRoom.qualityOptions.count > 1
                    }
                    return
                }
                requestFocus(.control(.playPause), after: 40)
            } else if !visible {
                requestFocus(.player, after: 40)
            }
        }
        .onChange(of: model.currentLiveRoom?.id) { _, _ in
            pendingQualityControlFocus = false
            model.prepareLiveChat(for: activeRoom)
            if footerVisible {
                requestFocus(.footer(footerTargetID), after: 80) {
                    footerVisible
                }
            }
        }
        .onChange(of: model.playback.playbackError) { _, error in
            if error != nil {
                chatVisible = false
                footerVisible = false
                qualityPanelVisible = false
                model.dismissControls()
                requestFocus(.retry, after: 100) {
                    model.playback.playbackError != nil
                        && !footerVisible
                        && !chatVisible
                }
            } else if focused == .retry {
                requestFocus(
                    model.controlsVisible
                        ? .control(.playPause)
                        : .player,
                    after: 80
                )
            }
        }
        .onDisappear {
            if activeDialog != nil {
                model.endCover()
            }
            cancelFocusRequest()
            model.stopLiveChat()
        }
        .onChange(of: focused) { _, target in
            if target == .control(.quality) {
                pendingQualityControlFocus = false
            }
            onFocusChanged?(liveFocusControlID(target))
        }
        .onChange(of: activeDialog?.id) { previous, current in
            if previous == nil, current != nil {
                model.beginCover()
            } else if previous != nil, current == nil {
                model.endCover()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("直播播放页")
        .accessibilityIdentifier("doutv.live.player.page")
        .fullScreenCover(
            item: $activeDialog,
            onDismiss: {
                menuDismissGuardUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
                guard loginDialogWasPresented else { return }
                loginDialogWasPresented = false
                Task { await model.reloadAfterLoginIfNeeded() }
            }
        ) { modal in
            switch modal {
            case .chatComposer:
                TVLiveChatComposerDialog(
                    model: model,
                    room: activeRoom,
                    isPresented: Binding(
                        get: { activeDialog == .chatComposer },
                        set: { isPresented in
                            if !isPresented {
                                activeDialog = nil
                            }
                        }
                    )
                )
            case .login:
                TVLoginDialog(model: model, login: model.login)
            }
        }
    }

    private var playerCanvas: some View {
        ZStack {
            TVAmbientBackdrop(
                coverURL: activeRoom.cover.flatMap(URL.init(string:))
            )

            TVPlayerSurface(player: playback.player)
                .ignoresSafeArea()

            Color.clear
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("下一间直播预热")
                .accessibilityValue(
                    liveWarm.nextRoomReady ? "已预热出画" : "预热中"
                )
                .accessibilityIdentifier("doutv.live.warm.status")

            if !footerVisible,
               !chatVisible,
               !model.controlsVisible,
               model.playback.playbackError == nil {
                playerFocusSurface
            }

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.54), location: 0),
                    .init(color: .clear, location: 0.2),
                    .init(color: .clear, location: 0.7),
                    .init(color: .black.opacity(0.62), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
            .ignoresSafeArea()

            persistentLiveHeader

            if showsLiveInitialLoading {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .padding(28)
                    .background(.black.opacity(0.56), in: Circle())
                    .accessibilityLabel("直播正在缓冲")
                    .accessibilityIdentifier("doutv.live.buffering")
            } else if let error = model.playback.playbackError {
                playbackError(error)
                    .zIndex(2)
            }

            if model.controlsVisible, model.playback.playbackError == nil {
                playerControls
                    .zIndex(1)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }

        }
        .focusSection()
    }

    private var playerFocusSurface: some View {
        Button(action: revealControls) {
            Color.clear
                .contentShape(Rectangle())
        }
        .buttonStyle(TVLivePlayerFocusButtonStyle())
        .focused($focused, equals: .player)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .onMoveCommand { direction in
            guard !model.controlsVisible else { return }
            if direction == .up {
                openFooter()
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("直播播放器")
        .accessibilityHint("向上浏览频道，按选择键显示播放控件")
        .accessibilityValue(livePlaybackAccessibilityValue)
        .accessibilityIdentifier("doutv.live.player.surface")
    }

    private struct TVLivePlayerFocusButtonStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .focusEffectDisabled()
                .opacity(configuration.isPressed ? 0.98 : 1)
        }
    }

    private var livePlaybackAccessibilityValue: String {
        if model.playback.playbackError != nil {
            return "播放失败"
        }
        guard let item = model.playback.player.currentItem else {
            return "正在连接"
        }
        switch item.status {
        case .readyToPlay:
            return model.playback.usedLivePreload
                ? "直播已就绪，已预热"
                : "直播已就绪"
        case .failed:
            return "播放失败"
        case .unknown:
            return "缓冲中"
        @unknown default:
            return "正在连接"
        }
    }

    private var persistentLiveHeader: some View {
        VStack {
            HStack(alignment: .center, spacing: 24) {
                liveBackIndicator
                HStack(spacing: 16) {
                    hostAvatar
                    VStack(alignment: .leading, spacing: 5) {
                        Text(activeRoom.owner)
                            .font(
                                .system(
                                    size: TVDesign.itemTitleSize,
                                    weight: .semibold
                                )
                            )
                            .lineLimit(1)
                            .accessibilityIdentifier(
                                "doutv.live.player.host"
                            )
                        Text(
                            activeRoom.title.isEmpty
                                ? "\(activeRoom.owner) 正在直播"
                                : activeRoom.title
                        )
                        .font(
                            .system(
                                size: TVDesign.bodySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                        .accessibilityValue(
                            model.playback.usedLivePreload
                                ? (
                                    model.playback.livePreloadHadFrame
                                        ? "已预热出画"
                                        : "已连接预热流"
                                )
                                : "现场连接"
                        )
                        .accessibilityIdentifier("doutv.live.player.title")
                        HStack(spacing: 12) {
                            Label(
                                activeRoom.viewers,
                                systemImage: "person.2.fill"
                            )
                            if let likes = activeRoom.likes, !likes.isEmpty {
                                Label(likes, systemImage: "heart.fill")
                            }
                        }
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(TVDesign.secondaryText)
                    }
                }
                .shadow(color: .black.opacity(0.8), radius: 8, y: 3)
                Spacer()
            }
            .padding(.horizontal, TVDesign.contentInset)
            // tvOS adds a 20 pt container inset around the full-screen
            // GeometryReader; apply only the remaining overscan distance so
            // the passive back glyph lands on the physical 60 pt origin.
            .padding(.top, TVDesign.topInset - 20)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    private var liveBackIndicator: some View {
        ZStack {
            TVAdaptiveGlassFill(shape: Circle())
            Circle().stroke(
                Color.white.opacity(TVDesign.glassBorderOpacity),
                lineWidth: 1
            )
            Image(systemName: "chevron.backward")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
        }
            .frame(
                width: TVDesign.passiveMenuIndicatorSize,
                height: TVDesign.passiveMenuIndicatorSize
            )
            .contentShape(Circle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("返回直播浏览")
            .accessibilityHint("使用菜单键关闭当前直播播放页")
            .accessibilityIdentifier("doutv.live.player.back")
    }

    private var hostAvatar: some View {
        TVRemoteImage(
            url: activeRoom.avatar.flatMap(URL.init(string:)),
            loadedAccessibilityIdentifier: "doutv.live.player.host.avatar"
        ) {
            Circle()
                .fill(.white.opacity(0.16))
                .overlay {
                    Text(String(activeRoom.owner.prefix(1)))
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                }
        }
        .frame(width: 64, height: 64)
        .clipShape(Circle())
        .overlay {
            Circle().stroke(Color.white.opacity(0.74), lineWidth: 2)
        }
        .accessibilityHidden(true)
    }

    private var playerControls: some View {
        VStack {
            Spacer()
            HStack(alignment: .bottom, spacing: 32) {
                if model.playback.playbackError == nil {
                    HStack(spacing: 14) {
                        Button {
                            model.togglePlayback()
                        } label: {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30, weight: .bold))
                                .frame(width: 76, height: 76)
                                .background {
                                    TVAdaptiveGlassFill(shape: Circle())
                                }
                                .overlay {
                                    Circle().tvStrokeInside(
                                        Color.white.opacity(0.5),
                                        lineWidth: 2
                                    )
                                }
                        }
                        .buttonStyle(TVLiveControlButtonStyle())
                        .focused($focused, equals: .control(.playPause))
                        .onMoveCommand {
                            handleLiveControlMove($0, from: .playPause)
                        }
                        .accessibilityLabel(
                            model.isPlaying ? "暂停直播" : "继续播放直播"
                        )
                        .accessibilityIdentifier("doutv.live.playpause")

                        if !showsLiveInitialLoading {
                            Text(model.isPlaying ? "播放中" : "已暂停")
                                .font(
                                    .system(
                                        size: TVDesign.secondarySize,
                                        weight: .semibold
                                    )
                                )
                                .foregroundStyle(.white.opacity(0.86))
                                .padding(.horizontal, 16)
                                .frame(minHeight: 48)
                                .background {
                                    TVAdaptiveGlassFill(shape: Capsule())
                                }
                                .overlay {
                                    Capsule().tvStrokeInside(
                                        Color.white.opacity(0.12),
                                        lineWidth: 1
                                    )
                                }
                                .accessibilityIdentifier(
                                    "doutv.live.playback.state"
                                )
                        }
                    }
                    .focusSection()
                }

                Spacer()

                VStack(spacing: 16) {
                    if canFollowHost {
                        liveActionButton(
                            activeRoom.isFollowing ? "已关注" : "关注主播",
                            symbol: activeRoom.isFollowing
                                ? "checkmark.circle.fill"
                                : "person.badge.plus",
                            control: .followHost,
                            identifier: "doutv.live.host.follow"
                        ) {
                            Task { await model.toggleLiveHostFollow() }
                        }
                    }

                    if activeRoom.qualityOptions.count > 1 {
                        liveActionButton(
                            "清晰度",
                            symbol: "sparkles.tv",
                            control: .quality,
                            identifier: "doutv.live.quality.open",
                            detail: model.liveQualityTitle(for: activeRoom)
                        ) {
                            openQualityPanel()
                        }
                    }

                    liveActionButton(
                        "聊天",
                        symbol: "text.bubble.fill",
                        control: .chat,
                        identifier: "doutv.live.chat.open"
                    ) {
                        openChat()
                    }

                    liveActionButton(
                        "浏览频道",
                        symbol: "rectangle.stack.fill",
                        control: .browse,
                        identifier: "doutv.live.footer.open"
                    ) {
                        openFooter()
                    }
                }
                .focusSection()
            }
            .padding(.horizontal, TVDesign.contentInset)
            .padding(.bottom, 60)
        }
    }

    private var canFollowHost: Bool {
        model.isLoggedIn
            && activeRoom.ownerUID?.isEmpty == false
            && model.playback.playbackError == nil
    }

    private func liveActionButton(
        _ title: String,
        symbol: String,
        control: LivePlaybackControl,
        identifier: String,
        detail: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .semibold))
                    .frame(width: 28)
                Text(title)
                    .font(
                        .system(
                            size: TVDesign.bodySize,
                            weight: .semibold
                        )
                    )
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail)
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(1)
                }
            }
                .padding(.horizontal, 20)
                .frame(
                    width: 220,
                    height: 64,
                    alignment: .leading
                )
                .background {
                    TVAdaptiveGlassFill(shape: Capsule())
                }
        }
        .buttonStyle(TVLiveControlButtonStyle())
        .focused($focused, equals: .control(control))
        .onMoveCommand {
            handleLiveControlMove($0, from: control)
        }
        .accessibilityLabel(
            detail.map { "\(title)，\($0)" } ?? title
        )
        .accessibilityIdentifier(identifier)
    }

    private func playbackError(_ message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48, weight: .semibold))
                .foregroundStyle(.orange)
            Text("直播加载失败")
                .font(.system(size: TVDesign.titleSize, weight: .bold))
            Text(message)
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
            HStack(spacing: 18) {
                Button("重新连接") {
                    model.playLive(activeRoom)
                    focused = .retry
                }
                .buttonStyle(TVLiveSecondaryButtonStyle())
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.live.retry")
            }
        }
        .padding(40)
        .tvFrostedPanel(
            shape: AnyShape(
                RoundedRectangle(
                    cornerRadius: 30,
                    style: .continuous
                )
            ),
            elevated: true
        )
    }

    private var qualityPanel: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("直播清晰度")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("当前：\(model.liveQualityTitle(for: activeRoom))")
                    .font(
                        .system(
                            size: TVDesign.secondarySize,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(
                .horizontal,
                TVDesign.panelHeaderInset + TVDesign.focusClearance
            )
            .padding(.top, TVDesign.panelTopInset)
            .padding(.bottom, TVDesign.panelSectionSpacing)

            Divider()
                .overlay(Color.white.opacity(0.12))

            ScrollView {
                VStack(spacing: TVDesign.controlSpacing) {
                    qualityOptionButton(
                        key: "auto",
                        title: "自动",
                        detail: "优先使用抖音当前提供的最佳线路"
                    )
                    ForEach(activeRoom.qualityOptions) { option in
                        qualityOptionButton(
                            key: option.key,
                            title: option.title,
                            detail: option.key
                        )
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.vertical, TVDesign.panelContentInset)
            }
            .scrollIndicators(.hidden)
        }
        .tvFrostedPanel(
            shape: TVDesign.floatingPageShape,
            elevated: true
        )
        .overlay {
            TVDesign.floatingPageShape
                .stroke(Color.clear, lineWidth: 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("直播清晰度面板")
                .accessibilityIdentifier("doutv.live.quality.panel")
        }
        .focusSection()
        .defaultFocus(
            $focused,
            .qualityOption(qualityPanelFocusKey)
        )
        .onExitCommand(perform: closeQualityPanel)
        .onAppear {
            requestFocus(
                .qualityOption(qualityPanelFocusKey),
                after: 80
            ) {
                qualityPanelVisible
            }
        }
    }

    private var qualityPanelFocusKey: String {
        guard
            let key = model.liveQualityKey,
            activeRoom.qualityOptions.contains(where: { $0.key == key })
        else {
            return "auto"
        }
        return key
    }

    private func qualityOptionButton(
        key: String,
        title: String,
        detail: String
    ) -> some View {
        let selected = qualityPanelFocusKey == key
        return Button {
            applyQuality(key)
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(
                            .system(
                                size: TVDesign.bodySize,
                                weight: .semibold
                            )
                        )
                    Text(detail)
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(TVDesign.secondaryText)
                }
                Spacer(minLength: 0)
                if selected {
                    Label("当前", systemImage: "checkmark.circle.fill")
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                }
            }
            .frame(maxWidth: .infinity, minHeight: 72)
        }
        .buttonStyle(TVLiveQualityButtonStyle(isSelected: selected))
        .focused($focused, equals: .qualityOption(key))
        .accessibilityLabel(
            "直播清晰度 \(title)，\(detail)"
        )
        .accessibilityValue(selected ? "已选择" : "未选择")
        .accessibilityIdentifier("doutv.live.quality.\(key.lowercased())")
    }

    private var contentFooter: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                Text("切换直播")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Spacer()
                if let focusedFooterChannel {
                    Text(
                        focusedFooterChannel.title.isEmpty
                            ? focusedFooterChannel.owner
                            : focusedFooterChannel.title
                    )
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                    .frame(maxWidth: 760, alignment: .trailing)
                    .accessibilityIdentifier("doutv.live.footer.focused-title")
                }
            }
            .padding(.horizontal, TVDesign.contentInset)
            .padding(.top, 20)

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 20) {
                        ForEach(model.liveRooms) { channel in
                            Button {
                                model.playLive(channel)
                            } label: {
                                TVLiveFooterCard(
                                    room: channel,
                                    isCurrent: activeRoom.id == channel.id
                                )
                            }
                            .buttonStyle(TVLiveCardButtonStyle())
                            .focused($focused, equals: .footer(channel.id))
                            .prefersDefaultFocus(
                                footerVisible && activeRoom.id == channel.id,
                                in: liveFocusScope
                            )
                            .onMoveCommand { direction in
                                if direction == .down {
                                    closeFooter()
                                }
                            }
                            .id(channel.id)
                            .accessibilityLabel(
                                "\(channel.title.isEmpty ? channel.owner + "的直播" : channel.title)，\(channel.viewers)人观看，\(activeRoom.id == channel.id ? "当前频道，" : "")按下切换"
                            )
                            .accessibilityIdentifier("doutv.live.footer.room.\(channel.id)")
                        }
                    }
                    .padding(.horizontal, TVDesign.contentInset)
                    .padding(.vertical, 12)
                }
                .scrollIndicators(.hidden)
                .focusSection()
                .onAppear {
                    let target = footerTargetID
                    proxy.scrollTo(target, anchor: .center)
                    requestFocus(.footer(target), after: 80) {
                        footerVisible && model.liveRooms.contains {
                            $0.id == target
                        }
                    }
                }
                .onChange(of: activeRoom.id) { _, _ in
                    let target = footerTargetID
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                    requestFocus(.footer(target), after: 80) {
                        footerVisible
                    }
                }
                .onChange(of: focused) { _, value in
                    guard case .footer(let id) = value else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
        .background {
            TVAdaptiveGlassFill(shape: Rectangle())
        }
        .background(.black.opacity(0.22))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 1)
        }
        .defaultFocus($focused, .footer(footerTargetID))
    }

    private var focusedFooterChannel: DouyinLiveRoom? {
        guard case .footer(let id) = focused else { return nil }
        return model.liveRooms.first { $0.id == id }
    }

    private var showsLiveInitialLoading: Bool {
        LivePlaybackPresentation.showsLoading(
            isBuffering: model.playback.isBuffering,
            hasReadyMedia: model.playback.hasReadyMedia
        )
    }

    private var availableLiveControls: [LivePlaybackControl] {
        var controls: [LivePlaybackControl] = [.playPause]
        if canFollowHost {
            controls.append(.followHost)
        }
        if activeRoom.qualityOptions.count > 1 {
            controls.append(.quality)
        }
        controls.append(contentsOf: [.chat, .browse])
        return controls
    }

    private var footerTargetID: String {
        if model.liveRooms.contains(where: { $0.id == activeRoom.id }) {
            return activeRoom.id
        }
        return model.liveRooms.first?.id ?? activeRoom.id
    }

    private func handleLiveControlMove(
        _ direction: MoveCommandDirection,
        from control: LivePlaybackControl
    ) {
        model.registerPlaybackInteraction()
        let mappedDirection: TVMoveDirection
        switch direction {
        case .up:
            mappedDirection = .up
        case .down:
            mappedDirection = .down
        case .left:
            mappedDirection = .left
        case .right:
            mappedDirection = .right
        @unknown default:
            return
        }
        guard
            let target = LivePlaybackControlFocusRouter.move(
                from: control,
                direction: mappedDirection,
                available: availableLiveControls
            ),
            target != control
        else {
            requestFocus(.control(control))
            return
        }
        requestFocus(.control(target))
    }

    private func handlePlayerDirectionBegan(_ type: UIPress.PressType) {
        if type == .upArrow {
            openFooter()
        }
    }

    private func revealControls() {
        guard model.playback.playbackError == nil else {
            requestFocus(.retry)
            return
        }
        model.revealControls()
        model.registerPlaybackInteraction()
        requestFocus(.control(.playPause), after: 40) {
            model.controlsVisible
                && !footerVisible
                && !chatVisible
        }
    }

    private func openFooter() {
        guard
            !footerVisible,
            model.playback.playbackError == nil
        else {
            return
        }
        guard !model.liveRooms.isEmpty else {
            model.showToast("暂无可切换的直播频道")
            return
        }
        if chatVisible {
            chatVisible = false
        }
        model.hideControls()
        cancelFocusRequest()
        withAnimation(.easeInOut(duration: 0.22)) {
            footerVisible = true
        }
        let target = footerTargetID
        requestFocus(.footer(target), after: 100) {
            footerVisible && model.liveRooms.contains { $0.id == target }
        }
    }

    private func openQualityPanel() {
        guard
            activeRoom.qualityOptions.count > 1,
            model.playback.playbackError == nil
        else {
            return
        }
        footerVisible = false
        chatVisible = false
        model.hideControls()
        cancelFocusRequest()
        qualityPanelVisible = true
        requestFocus(
            .qualityOption(qualityPanelFocusKey),
            after: 100
        ) {
            qualityPanelVisible
        }
    }

    private func closeQualityPanel() {
        cancelFocusRequest()
        qualityPanelVisible = false
        resetFocus(in: liveFocusScope)
        requestFocus(.player, after: 160) {
            !qualityPanelVisible
                && !chatVisible
                && !footerVisible
        }
    }

    private func applyQuality(_ key: String) {
        cancelFocusRequest()
        qualityPanelVisible = false
        pendingQualityControlFocus = true
        model.setLiveQuality(key == "auto" ? nil : key)
        model.revealControls()
        requestFocus(.control(.quality), after: 180) {
            !qualityPanelVisible
                && !chatVisible
                && !footerVisible
                && model.controlsVisible
                && activeRoom.qualityOptions.count > 1
        }
    }

    private func closeFooter() {
        cancelFocusRequest()
        withAnimation(.easeInOut(duration: 0.22)) {
            footerVisible = false
        }
        requestFocus(.player, after: 80) {
            !footerVisible && !chatVisible
        }
    }

    private func openChat() {
        if footerVisible {
            footerVisible = false
        }
        model.prepareLiveChat(for: activeRoom)
        model.hideControls()
        cancelFocusRequest()
        chatVisible = true
    }

    private func closeChat() {
        cancelFocusRequest()
        chatVisible = false
        requestFocus(.player, after: 80) {
            !chatVisible && !footerVisible
        }
    }

    private func closeChatFromMenu() {
        guard consumeMenuDismiss() else { return }
        closeChat()
    }

    private func openChatComposerDialog() {
        activeDialog = .chatComposer
    }

    private func openLiveLogin() {
        loginDialogWasPresented = true
        activeDialog = .login
    }

    private func handleExit() {
        guard consumeMenuDismiss() else { return }
        if qualityPanelVisible {
            closeQualityPanel()
        } else if chatVisible {
            closeChat()
        } else if footerVisible {
            closeFooter()
        } else if model.controlsVisible {
            model.dismissControls()
            requestFocus(.player, after: 60)
        } else {
            onReturn()
        }
    }

    private func liveFocusControlID(_ target: LivePlayerFocus?) -> String {
        switch target {
        case .player:
            "player"
        case .control(let control):
            "control.\(liveControlIdentifier(control))"
        case .qualityOption(let key):
            "quality.\(key)"
        case .retry:
            "retry"
        case .footer(let id):
            "footer.\(id)"
        case nil:
            "none"
        }
    }

    private func liveControlIdentifier(_ control: LivePlaybackControl) -> String {
        switch control {
        case .playPause:
            "play-pause"
        case .followHost:
            "follow-host"
        case .quality:
            "quality"
        case .chat:
            "chat"
        case .browse:
            "browse"
        }
    }

    private func consumeMenuDismiss() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= menuDismissGuardUntil else { return false }
        menuDismissGuardUntil = now + 0.35
        return true
    }

    private func requestInitialFocus() {
        if model.playback.playbackError != nil {
            requestFocus(.retry, after: 60)
        } else if model.controlsVisible {
            requestFocus(.control(.playPause), after: 60) {
                model.controlsVisible
                    && !footerVisible
                    && !chatVisible
            }
        } else {
            requestFocus(.player, after: 60)
        }
    }

    private func requestFocus(
        _ target: LivePlayerFocus,
        after milliseconds: Int = 0,
        condition: @escaping @MainActor () -> Bool = { true }
    ) {
        focusTask?.cancel()
        focusGeneration += 1
        let generation = focusGeneration
        focusTask = Task { @MainActor in
            if milliseconds > 0 {
                try? await Task.sleep(
                    for: .milliseconds(milliseconds)
                )
            }
            guard
                !Task.isCancelled,
                generation == focusGeneration,
                condition()
            else {
                return
            }
            focused = target
            focusTask = nil
        }
    }

    private func cancelFocusRequest() {
        focusTask?.cancel()
        focusTask = nil
        focusGeneration += 1
    }
}

private struct TVLiveFooterCard: View {
    let room: DouyinLiveRoom
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                TVRemoteImage(
                    url: room.cover.flatMap(URL.init(string:)),
                    maxPixel: 720
                ) {
                    LinearGradient(
                        colors: [Color.white.opacity(0.15), Color.black],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(.white.opacity(0.42))
                    }
                }
                .frame(width: 287, height: 162)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("LIVE")
                    .font(.system(size: TVDesign.secondarySize, weight: .heavy))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(TVDesign.live, in: Capsule())
                    .padding(10)

                if isCurrent {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 30, weight: .bold))
                                .padding(10)
                        }
                        Spacer()
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isCurrent ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isCurrent ? 4 : 1
                    )
            }

            Text(room.title.isEmpty ? room.owner : room.title)
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .lineLimit(2)
                .frame(width: 287, alignment: .topLeading)
                .frame(minHeight: 62, alignment: .topLeading)

            Text(
                [
                    room.owner,
                    room.viewers,
                    room.likes.map { "\($0) 赞" }
                ]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            )
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
        }
        .padding(12)
        .background(.white.opacity(isCurrent ? 0.13 : 0.06), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct TVLiveChatPanel: View {
    @ObservedObject var model: FeedViewModel
    let room: DouyinLiveRoom
    let onClose: () -> Void
    let onCompose: () -> Void
    let onRequireLogin: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: ChatFocus?
    @Namespace private var panelFocusScope

    private enum ChatFocus: Hashable {
        case input
        case retry
        case reaction(String)
        case message(String)
    }

    private let reactions = ["👍", "🔥", "哈哈哈哈", "好看"]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            messageList
            Divider().overlay(Color.white.opacity(0.12))
            quickReactions
            composerTrigger
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: false)
        .focusSection()
        .focusScope(panelFocusScope)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.live.chat.panel")
        .onExitCommand(perform: onClose)
        .defaultFocus($focused, .input)
        .onAppear {
            focused = .input
            resetFocus(in: panelFocusScope)
        }
        .onChange(of: model.liveChatError) { _, error in
            guard
                let error,
                !error.isEmpty,
                model.liveChatMessages.isEmpty
            else {
                return
            }
            focused = .retry
            resetFocus(in: panelFocusScope)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("直播聊天")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                    .accessibilityIdentifier("doutv.live.chat.title")
                Text(room.title.isEmpty ? room.owner : room.title)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(
            .horizontal,
            TVDesign.panelHeaderInset + TVDesign.focusClearance
        )
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var messageList: some View {
        Group {
            if model.liveChatLoading, model.liveChatMessages.isEmpty {
                VStack(spacing: 16) {
                    ProgressView()
                        .controlSize(.large)
                    Text("正在连接直播聊天")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = model.liveChatError,
                      model.liveChatMessages.isEmpty {
                VStack(spacing: 18) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 44, weight: .light))
                    Text(error)
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 450)
                    Button("重新加载聊天") {
                        model.prepareLiveChat(for: room, force: true)
                    }
                    .buttonStyle(TVLiveChatRowStyle())
                    .focused($focused, equals: .retry)
                    .accessibilityIdentifier("doutv.live.chat.retry")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.liveChatMessages.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 44, weight: .light))
                    Text("聊天会显示在这里")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                    Text("可以先发一条快捷互动")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: TVDesign.controlSpacing) {
                            ForEach(model.liveChatMessages) { message in
                                chatMessageRow(message)
                                .focusable()
                                .focusEffectDisabled()
                                .focused($focused, equals: .message(message.id))
                                .accessibilityLabel("\(message.author)：\(message.text)")
                                .accessibilityAddTraits(.isStaticText)
                                .accessibilityIdentifier("doutv.live.chat.message")
                                .id(message.id)
                            }
                        }
                        .padding(
                            .horizontal,
                            TVDesign.panelContentInset
                                + TVDesign.focusClearance
                        )
                        .padding(.vertical, 18)
                    }
                    .focusSection()
                    .onAppear {
                        guard let newest = model.liveChatMessages.last?.id else {
                            return
                        }
                        proxy.scrollTo(newest, anchor: .bottom)
                    }
                    .onChange(of: model.liveChatMessages.count) { _, _ in
                        guard focused == .input || focused == nil else {
                            return
                        }
                        guard let newest = model.liveChatMessages.last?.id else {
                            return
                        }
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo(newest, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    private func chatMessageRow(_ message: LiveChatMessage) -> some View {
        let isFocused = focused == .message(message.id)
        return VStack(alignment: .leading, spacing: 6) {
            Text(message.author)
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .foregroundStyle(
                    message.isOwn
                        ? TVDesign.accent
                        : Color.white.opacity(0.72)
                )
            Text(message.text)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            isFocused ? Color.white.opacity(0.14) : Color.white.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isFocused ? Color.white : Color.white.opacity(0.06),
                    lineWidth: isFocused ? 2 : 1
                )
        }
        .scaleEffect(isFocused ? 1.015 : 1)
        .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
        .animation(.easeOut(duration: 0.14), value: isFocused)
    }

    private var quickReactions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快捷互动")
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .foregroundStyle(TVDesign.secondaryText)
                .padding(.horizontal, TVDesign.panelContentInset)

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: TVDesign.controlSpacing
            ) {
                ForEach(reactions, id: \.self) { reaction in
                    Button {
                        send(reaction)
                    } label: {
                        Text(reaction)
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 68)
                    }
                    .buttonStyle(TVLiveChatReactionStyle())
                    .focused($focused, equals: .reaction(reaction))
                    .accessibilityIdentifier("doutv.live.chat.reaction")
                }
            }
            .padding(
                .horizontal,
                TVDesign.panelContentInset + TVDesign.focusClearance
            )
        }
        .padding(.vertical, 14)
        .focusSection()
    }

    private var composerTrigger: some View {
        VStack(spacing: 10) {
            if let error = model.liveChatError, !error.isEmpty {
                Text(error)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                if model.isLoggedIn {
                    onCompose()
                } else {
                    onRequireLogin()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "keyboard")
                    Text(model.isLoggedIn ? "写直播评论" : "登录后参与直播聊天")
                    Spacer()
                    if model.liveChatPosting {
                        ProgressView().controlSize(.small)
                    }
                }
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 72)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(TVLiveChatRowStyle())
            .focused($focused, equals: .input)
            .accessibilityIdentifier("doutv.live.chat.compose")
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, 20)
        .focusSection()
    }

    private func send(_ text: String) {
        guard model.isLoggedIn else {
            onRequireLogin()
            return
        }
        Task {
            _ = await model.sendLiveChatMessage(text, in: room)
        }
    }
}

private struct TVLiveChatComposerDialog: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject private var emojiStore = TVCommentEmojiStore.shared
    let room: DouyinLiveRoom
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showPhoneContinuation = false
    @State private var menuGuardUntil: TimeInterval = 0
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case phone
        case send
    }

    var body: some View {
        TVDialogScaffold(width: 900) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("发送直播评论")
                            .font(.system(size: TVDesign.titleSize, weight: .bold))
                        Text(room.title.isEmpty ? room.owner : room.title)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                    Spacer()
                }
                .padding(.bottom, TVDesign.moduleSpacing)

                TVShadowTextInput(
                    text: $draft,
                    prompt: "写点什么…",
                    accessibilityIdentifier: "doutv.live.chat.input",
                    height: TVDesign.inputHeight,
                    multiline: true,
                    isExternallyFocused: focused == nil,
                    emojiImages: emojiStore.images,
                    emojiTokens: emojiStore.knownDisplayNames
                )
                .overlay {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(
                            "doutv.live.chat.input.surface"
                        )
                }

                if let error = model.liveChatError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(
                            .top,
                            TVDesign.inputAdjacentContentSpacing
                        )
                }

                HStack(spacing: 16) {
                    Text("登录状态与推荐流共用")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)

                    if phoneContinuationURL != nil {
                        Button {
                            showPhoneContinuation = true
                        } label: {
                            Label("在手机上继续", systemImage: "qrcode")
                        }
                        .buttonStyle(TVLiveSecondaryButtonStyle())
                        .focused($focused, equals: .phone)
                        .accessibilityIdentifier("doutv.live.chat.phone")
                    }

                    Spacer()
                    Button {
                        Task {
                            if await model.sendLiveChatMessage(draft, in: room) {
                                isPresented = false
                                dismiss()
                            }
                        }
                    } label: {
                        if model.liveChatPosting {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("发送", systemImage: "paperplane.fill")
                        }
                    }
                    .buttonStyle(TVLiveSecondaryButtonStyle())
                    .focused($focused, equals: .send)
                    .disabled(
                        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || model.liveChatPosting
                    )
                    .accessibilityIdentifier("doutv.live.chat.send")
                }
                .padding(
                    .top,
                    model.liveChatError?.isEmpty == false
                        ? TVDesign.moduleSpacing
                        : TVDesign.inputAdjacentContentSpacing
                )
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
            )
        }
        .onExitCommand(perform: handleMenuExit)
        .fullScreenCover(
            isPresented: $showPhoneContinuation,
            onDismiss: {
                menuGuardUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
            }
        ) {
            if let phoneContinuationURL {
                TVPhoneContinuationDialog(
                    title: room.title.isEmpty ? room.owner : room.title,
                    url: phoneContinuationURL,
                    accessibilityPrefix: "doutv.live.chat.phone"
                )
            }
        }
        .task {
            await model.loadCommentEmojis()
            await emojiStore.load(catalog: model.commentEmojis)
        }
        .onChange(of: model.commentEmojis) { _, emojis in
            Task { await emojiStore.load(catalog: emojis) }
        }
    }

    private func handleMenuExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        dismiss()
    }

    private var phoneContinuationURL: URL? {
        TVPhoneContinuationDestination.live(webRID: room.webRID)
    }
}

private struct TVLiveControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveControlButtonBody(configuration: configuration)
    }
}

private struct TVLiveControlButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(.white)
            .scaleEffect(isFocused ? 1.065 : 1)
            .shadow(color: isFocused ? .white.opacity(0.5) : .black.opacity(0.65), radius: isFocused ? 18 : 8)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

private struct TVLiveQualityButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVLiveQualityButtonBody(
            configuration: configuration,
            isSelected: isSelected
        )
    }
}

private struct TVLiveQualityButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .padding(.horizontal, 18)
            .background(
                Color.white.opacity(
                    isFocused ? 0.2 : (isSelected ? 0.12 : 0.055)
                ),
                in: RoundedRectangle(
                    cornerRadius: 20,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: 20,
                    style: .continuous
                )
                .tvStrokeInside(
                    isFocused
                        ? Color.white
                        : (isSelected
                            ? Color.white.opacity(0.34)
                            : Color.white.opacity(0.08)),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.025 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.2) : .clear,
                radius: 12
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVLiveChatRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveChatRowBody(configuration: configuration)
    }
}

private struct TVLiveChatRowBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.clear,
                        lineWidth: 3
                    )
            }
            .scaleEffect(isFocused ? 1.025 : 1)
            .brightness(isFocused ? 0.06 : 0)
            .shadow(color: isFocused ? .white.opacity(0.25) : .clear, radius: 12)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

private struct TVLiveChatReactionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveChatReactionBody(configuration: configuration)
    }
}

private struct TVLiveChatReactionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                isFocused ? Color.white.opacity(0.18) : Color.white.opacity(0.055),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
