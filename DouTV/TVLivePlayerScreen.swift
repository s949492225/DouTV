import DouTVCore
import SwiftUI
import UIKit

struct TVLivePlayerScreen: View {
    @ObservedObject var model: FeedViewModel
    let room: DouyinLiveRoom
    let onReturn: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: LivePlayerFocus?
    @State private var footerVisible = false
    @State private var chatVisible = false
    @State private var activeModal: LivePlayerModal?
    @State private var loginModalWasPresented = false
    @State private var seekFeedback: String?
    @State private var seekFeedbackTask: Task<Void, Never>?
    @Namespace private var liveFocusScope

    private enum LivePlayerFocus: Hashable {
        case player
        case playPause
        case followHost
        case chat
        case browse
        case returnLive
        case retry
        case footer(String)
    }

    private enum LivePlayerModal: String, Identifiable {
        case chatComposer
        case login

        var id: String { rawValue }
    }

    private var activeRoom: DouyinLiveRoom {
        model.currentLiveRoom ?? room
    }

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    playerCanvas
                        .frame(
                            height: footerVisible
                                ? max(420, geometry.size.height * 0.64)
                                : geometry.size.height
                        )
                        .disabled(chatVisible || footerVisible)
                        .accessibilityHidden(chatVisible || footerVisible)

                    if footerVisible {
                        contentFooter
                            .frame(height: max(300, geometry.size.height * 0.34))
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                if chatVisible {
                    TVLiveChatPanel(
                        model: model,
                        room: activeRoom,
                        onClose: closeChat,
                        onCompose: openChatComposer,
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
                            .accessibilityIdentifier("doutv.live.chat.panel.frame")
                    }
                    .padding(TVDesign.trailingPanelScreenInset)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(3)
                }
            }
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .focusScope(liveFocusScope)
        .animation(.easeInOut(duration: 0.22), value: footerVisible)
        .animation(.easeInOut(duration: 0.22), value: chatVisible)
        .overlay {
            TVRemoteInputObserver(
                isActive: true,
                captureDirectionalPresses: {
                    focused == .player && !footerVisible && !chatVisible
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
            focused = model.playback.playbackError == nil ? .player : .retry
            model.prepareLiveChat(for: activeRoom)
        }
        .onPlayPauseCommand {
            model.togglePlayback()
        }
        .onExitCommand(perform: handleExit)
        .onChange(of: model.controlsVisible) { _, visible in
            if !visible, !footerVisible, !chatVisible {
                focused = .player
            }
        }
        .onChange(of: model.currentLiveRoom?.id) { _, _ in
            if footerVisible, let id = model.currentLiveRoom?.id {
                focused = .footer(id)
            }
        }
        .onChange(of: model.playback.playbackError) { _, error in
            if error != nil, !footerVisible, !chatVisible {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(180))
                    guard model.playback.playbackError != nil,
                          !footerVisible,
                          !chatVisible else { return }
                    focused = .retry
                }
            }
        }
        .fullScreenCover(
            item: $activeModal,
            onDismiss: {
                guard loginModalWasPresented else { return }
                loginModalWasPresented = false
                Task { await model.reloadAfterLoginIfNeeded() }
            }
        ) { modal in
            switch modal {
            case .chatComposer:
                TVLiveChatComposer(
                    model: model,
                    room: activeRoom,
                    isPresented: Binding(
                        get: { activeModal == .chatComposer },
                        set: { isPresented in
                            if !isPresented {
                                activeModal = nil
                            }
                        }
                    )
                )
            case .login:
                TVLoginView(model: model, login: model.login)
            }
        }
    }

    private var playerCanvas: some View {
        ZStack {
            TVAmbientBackdrop(
                coverURL: activeRoom.cover.flatMap(URL.init(string:))
            )

            TVPlayerSurface(player: model.playback.player)
                .ignoresSafeArea()

            if !footerVisible, !chatVisible {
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

            if model.playback.isBuffering {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .padding(28)
                    .background(.black.opacity(0.56), in: Circle())
                    .accessibilityLabel("直播正在缓冲")
            } else if let error = model.playback.playbackError {
                playbackError(error)
                    .zIndex(2)
            }

            if model.controlsVisible, model.playback.playbackError == nil {
                playerControls
                    .zIndex(1)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }

            if let seekFeedback {
                liveSeekFeedback(seekFeedback)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
                    .zIndex(5)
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
            switch direction {
            case .up:
                openFooter()
            case .left:
                seekLive(by: -LivePlayerRemoteRouter.seekInterval)
            case .right:
                seekLive(by: LivePlayerRemoteRouter.seekInterval)
            default:
                break
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("直播播放器")
        .accessibilityHint("向上浏览频道，左右在支持时移时快退快进，按选择键显示播放控件")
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
            return "直播已就绪"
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
            HStack(alignment: .top, spacing: 18) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(.white)
                        .frame(width: 9, height: 9)
                    Text("LIVE")
                        .font(.system(size: 25, weight: .heavy))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(TVDesign.live, in: Capsule())
                .accessibilityLabel("正在直播")

                VStack(alignment: .leading, spacing: 5) {
                    Text(activeRoom.title.isEmpty ? "\(activeRoom.owner) 正在直播" : activeRoom.title)
                        .font(.system(size: TVDesign.itemTitleSize, weight: .semibold))
                        .lineLimit(2)
                        .accessibilityIdentifier("doutv.live.player.title")
                    HStack(spacing: 12) {
                        Text(activeRoom.owner)
                        Label(activeRoom.viewers, systemImage: "person.2.fill")
                        if let likes = activeRoom.likes, !likes.isEmpty {
                            Label(likes, systemImage: "heart.fill")
                        }
                    }
                    .font(.system(size: 25, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                }
                .shadow(color: .black.opacity(0.8), radius: 8, y: 3)

                Spacer()
            }
            .padding(.horizontal, TVDesign.contentInset)
            .padding(.top, 60)
            Spacer()
        }
        .allowsHitTesting(false)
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
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay {
                                    Circle().tvStrokeInside(
                                        Color.white.opacity(0.5),
                                        lineWidth: 2
                                    )
                                }
                        }
                        .buttonStyle(TVLiveControlButtonStyle())
                        .focused($focused, equals: .playPause)
                        .onMoveCommand { direction in
                            if direction == .up {
                                openFooter()
                            } else if direction == .right {
                                focused = canFollowHost ? .followHost : .chat
                            } else if direction == .down {
                                focused = .browse
                            }
                        }
                        .accessibilityLabel(
                            model.isPlaying ? "暂停直播" : "继续播放直播"
                        )
                        .accessibilityIdentifier("doutv.live.playpause")

                        if !model.playback.isBuffering {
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
                                .background(
                                    .ultraThinMaterial,
                                    in: Capsule()
                                )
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
                }

                Spacer()

                VStack(spacing: 16) {
                    if canFollowHost {
                        liveActionButton(
                            activeRoom.isFollowing ? "已关注" : "关注主播",
                            symbol: activeRoom.isFollowing
                                ? "checkmark.circle.fill"
                                : "person.badge.plus",
                            focus: .followHost,
                            identifier: "doutv.live.host.follow"
                        ) {
                            Task { await model.toggleLiveHostFollow() }
                        }
                    }

                    liveActionButton(
                        "聊天",
                        symbol: "text.bubble.fill",
                        focus: .chat,
                        identifier: "doutv.live.chat.open"
                    ) {
                        openChat()
                    }

                    liveActionButton(
                        "浏览频道",
                        symbol: "rectangle.stack.fill",
                        focus: .browse,
                        identifier: "doutv.live.footer.open"
                    ) {
                        openFooter()
                    }

                    if model.playback.isBehindLive {
                        liveActionButton(
                            "回到直播",
                            symbol: "dot.radiowaves.left.and.right",
                            focus: .returnLive,
                            identifier: "doutv.live.return"
                        ) {
                            model.seekToLiveEdge()
                            model.showToast("已回到直播")
                        }
                    }
                }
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
        focus: LivePlayerFocus,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .padding(.horizontal, 24)
                .frame(minWidth: 220, minHeight: 64)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(TVLiveControlButtonStyle())
        .focused($focused, equals: focus)
        .onMoveCommand { direction in
            if direction == .up {
                openFooter()
            } else if direction == .left {
                focused = .playPause
            }
        }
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
                .onMoveCommand { direction in
                    if direction == .up {
                        openFooter()
                    }
                }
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
                .onChange(of: focused) { _, value in
                    guard case .footer(let id) = value else { return }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
        .background(.ultraThinMaterial)
        .background(.black.opacity(0.22))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 1)
        }
        .defaultFocus($focused, .footer(activeRoom.id))
    }

    private var focusedFooterChannel: DouyinLiveRoom? {
        guard case .footer(let id) = focused else { return nil }
        return model.liveRooms.first { $0.id == id }
    }

    private func liveSeekFeedback(_ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: text.hasPrefix("快退") ? "gobackward.10" : "goforward.10")
                .font(.system(size: 40, weight: .semibold))
            Text(text)
                .font(.system(size: 25, weight: .semibold))
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 20)
        .background(.black.opacity(0.76), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.live.seek.feedback")
    }

    private func handlePlayerDirectionBegan(_ type: UIPress.PressType) {
        switch type {
        case .upArrow:
            openFooter()
        case .leftArrow:
            seekLive(by: -LivePlayerRemoteRouter.seekInterval)
        case .rightArrow:
            seekLive(by: LivePlayerRemoteRouter.seekInterval)
        default:
            break
        }
    }

    private func revealControls() {
        model.revealControls()
        focused = model.playback.playbackError == nil ? .playPause : .retry
    }

    private func openFooter() {
        guard !model.liveRooms.isEmpty else {
            model.showToast("暂无可切换的直播频道")
            return
        }
        if chatVisible {
            chatVisible = false
        }
        model.hideControls()
        focused = .footer(activeRoom.id)
        withAnimation(.easeInOut(duration: 0.22)) {
            footerVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            focused = .footer(activeRoom.id)
            resetFocus(in: liveFocusScope)
        }
    }

    private func closeFooter() {
        withAnimation(.easeInOut(duration: 0.22)) {
            footerVisible = false
        }
        focused = .player
    }

    private func openChat() {
        if footerVisible {
            footerVisible = false
        }
        model.prepareLiveChat(for: activeRoom)
        model.hideControls()
        focused = nil
        chatVisible = true
    }

    private func closeChat() {
        chatVisible = false
        focused = .player
    }

    private func openChatComposer() {
        activeModal = .chatComposer
    }

    private func openLiveLogin() {
        loginModalWasPresented = true
        activeModal = .login
    }

    private func handleExit() {
        if chatVisible {
            closeChat()
        } else if footerVisible {
            closeFooter()
        } else if model.controlsVisible {
            model.dismissControls()
            focused = .player
        } else {
            model.stopLiveForBrowser()
            onReturn()
        }
    }

    private func seekLive(by seconds: Double) {
        guard model.playback.supportsTimeshift, seconds != 0 else { return }
        model.seek(by: seconds)
        focused = .player
        let prefix = seconds < 0 ? "快退" : "快进"
        withAnimation(.easeOut(duration: 0.12)) {
            seekFeedback = "\(prefix) \(Int(abs(seconds))) 秒"
        }
        seekFeedbackTask?.cancel()
        seekFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.16)) {
                seekFeedback = nil
            }
        }
    }
}

private struct TVLiveFooterCard: View {
    let room: DouyinLiveRoom
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: room.cover.flatMap(URL.init(string:))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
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
        .padding(.horizontal, TVDesign.panelHeaderInset)
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var messageList: some View {
        Group {
            if model.liveChatMessages.isEmpty {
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
                        }
                    }
                    .padding(.horizontal, TVDesign.panelContentInset)
                    .padding(.vertical, 18)
                }
                .focusSection()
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
            .padding(.horizontal, TVDesign.panelContentInset)
        }
        .padding(.vertical, 14)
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
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.vertical, 20)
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

private struct TVLiveChatComposer: View {
    @ObservedObject var model: FeedViewModel
    let room: DouyinLiveRoom
    @Binding var isPresented: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var showPhoneContinuation = false
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case draft
        case phone
        case send
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 24) {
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

                TextField("写点什么…", text: $draft, axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.plain)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .padding(22)
                    .frame(minHeight: 130, alignment: .topLeading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                    .focused($focused, equals: .draft)
                    .accessibilityIdentifier("doutv.live.chat.input")

                if let error = model.liveChatError, !error.isEmpty {
                    Text(error)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.orange)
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
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 900)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
        }
        .defaultFocus($focused, .draft)
        .onExitCommand {
            dismiss()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(260))
            focused = .draft
        }
        .fullScreenCover(isPresented: $showPhoneContinuation) {
            if let phoneContinuationURL {
                TVPhoneContinuationSheet(
                    title: room.title.isEmpty ? room.owner : room.title,
                    url: phoneContinuationURL,
                    accessibilityPrefix: "doutv.live.chat.phone"
                )
            }
        }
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
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
