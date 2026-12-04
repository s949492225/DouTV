import DouTVCore
import SwiftUI
import UIKit

struct TVFeedScreen: View {
    @ObservedObject var model: FeedViewModel
    let preferredFocusNamespace: Namespace.ID
    let prefersDefaultFocus: Bool
    let isActive: Bool
    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: TVFocusTarget?
    @FocusState private var channelLoginFocused: Bool
    @State private var showComments = false
    @State private var showMore = false
    @State private var showLogin = false
    @State private var showSearch = false
    @State private var pagingLocked = false
    @State private var seekFeedback: String?
    @State private var seekFeedbackTask: Task<Void, Never>?
    @State private var activeHoldDirection: FeedDirection?
    @State private var holdSpeed: Float = 2
    @State private var holdCycleTask: Task<Void, Never>?
    @State private var horizontalTapTask: Task<Void, Never>?
    @State private var horizontalReleaseTask: Task<Void, Never>?
    @State private var lastHorizontalDirection: FeedDirection?
    @State private var lastHorizontalMoveAt: TimeInterval = 0
    private let commentsPanelWidth: CGFloat = 560

    var body: some View {
        ZStack {
            TVAmbientBackdrop(
                coverURL: model.selectedChannel == .live
                    ? model.currentLiveRoom?.cover.flatMap(URL.init(string:))
                    : model.current?.coverURL
            )

            ZStack {
                if model.current != nil {
                    TVPlayerSurface(player: model.playback.player)
                        .ignoresSafeArea()

                    Button {
                        revealActionRail()
                    } label: {
                        Color.clear
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focused($focused, equals: .playback)
                    .prefersDefaultFocus(prefersDefaultFocus, in: preferredFocusNamespace)
                    .onMoveCommand(perform: handleFallbackHorizontalMove)
                    .frame(width: 1_180, height: 760)
                    .accessibilityLabel("短视频画面")
                    .accessibilityHint(playbackAccessibilityHint)
                    .accessibilityIdentifier("doutv.playback")

                    Button {
                        advanceShort(.previous)
                    } label: {
                        Label(videoPositionText, systemImage: "chevron.up")
                            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                            .padding(.horizontal, 22)
                            .frame(minWidth: 250, minHeight: 68)
                    }
                    .buttonStyle(TVVideoPositionStyle())
                    .focused($focused, equals: .edgeGuard)
                    .onMoveCommand { direction in
                        switch direction {
                        case .up:
                            advanceShort(.previous)
                        case .down:
                            focused = .playback
                        default:
                            break
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 42)
                    .accessibilityLabel("上一条视频，\(videoPositionText)")
                    .accessibilityIdentifier("doutv.video.position")
                }

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.42), location: 0),
                        .init(color: .clear, location: 0.22),
                        .init(color: .clear, location: 0.56),
                        .init(color: .black.opacity(0.82), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                if model.initialLoadFinished, let item = model.current {
                    feedChrome(item)
                        .id(item.id)
                        .transition(.opacity)
                } else if model.loading || !model.initialLoadFinished {
                    loadingView
                } else if let error = model.errorMessage {
                    errorView(error)
                }

                if let message = model.channelMessage {
                    channelMessageView(message)
                }

                if model.channelLoading {
                    channelLoadingBadge
                }
            }
            .padding(.trailing, showComments ? commentsPanelWidth : 0)
            .focusSection()
            .animation(.easeInOut(duration: 0.22), value: showComments)

            if showComments {
                HStack {
                    Spacer()
                    TVCommentsPanel(model: model, onClose: {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            showComments = false
                        }
                    })
                    .frame(width: commentsPanelWidth)
                    .padding(.vertical, 48)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .zIndex(2)
            }

            if let toast = model.toast {
                toastView(toast)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let seekFeedback {
                seekFeedbackView(seekFeedback)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
                    .zIndex(4)
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.controlsVisible)
        .animation(.easeOut(duration: 0.16), value: model.current?.id)
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .defaultFocus($focused, .playback)
        .overlay {
            TVRemotePressObserver(
                isActive: isActive,
                captureDirectionalPresses: {
                    focused == .playback
                        && !showComments
                        && !showMore
                        && !showSearch
                        && !showLogin
                },
                onDirectionBegan: handleDirectionalPressBegan,
                onHoldBegan: handleDirectionalHoldBegan,
                onDirectionEnded: handleDirectionalPressEnded
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
        .onAppear {
            requestFeedFocus()
        }
        .onPlayPauseCommand {
            model.togglePlayback()
        }
        .onChange(of: focused) { _, target in
            model.userInteracted()
            if target == .edgeGuard {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(120))
                    guard focused == .edgeGuard else { return }
                    focused = .playback
                }
            }
        }
        .onChange(of: model.controlsVisible) { _, visible in
            if !visible {
                focused = .playback
            }
        }
        .onChange(of: model.initialLoadFinished) { _, finished in
            if finished, model.current != nil, model.channelMessage == nil {
                requestFeedFocus()
            }
        }
        .onChange(of: model.current?.id) { _, _ in
            DispatchQueue.main.async {
                focused = .playback
            }
        }
        .onChange(of: model.channelMessage) { _, message in
            if message != nil {
                DispatchQueue.main.async {
                    channelLoginFocused = !model.isLoggedIn && model.selectedChannel == .following
                }
            }
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            } else {
                model.endCover()
            }
        }
        .onChange(of: showSearch) { _, shown in
            if shown {
                model.beginCover()
            } else {
                model.endCover()
            }
        }
        .sheet(isPresented: $showMore, onDismiss: restorePlaybackFocus) {
            TVMorePanel(model: model, isPresented: $showMore)
        }
        .sheet(
            isPresented: $showLogin,
            onDismiss: {
                model.endCover()
                focused = .playback
                Task { await model.reloadAfterLoginIfNeeded() }
            }
        ) {
            TVLoginView(login: model.login)
        }
        .sheet(isPresented: $showSearch, onDismiss: restorePlaybackFocus) {
            TVSearchPanel(model: model)
        }
        .onChange(of: showComments) { _, shown in
            if !shown {
                restorePlaybackFocus()
            }
        }
    }

    @ViewBuilder
    private func feedChrome(_ item: FeedItem) -> some View {
        ZStack {
            if model.controlsVisible {
                GeometryReader { proxy in
                    let availableWidth = max(proxy.size.width - TVDesign.contentInset * 2, 640)
                    let aspectRatio = item.height > 0
                        ? CGFloat(item.width) / CGFloat(item.height)
                        : 9.0 / 16.0
                    let mediaHeight = max(proxy.size.height * 0.86, 480)
                    let mediaWidth = min(max(mediaHeight * aspectRatio, 320), availableWidth - 620)
                    let sideWidth = min(
                        400,
                        max(300, availableWidth - mediaWidth - 250 - 48)
                    )
                    let shellWidth = min(
                        availableWidth,
                        sideWidth + mediaWidth + 250 + 48
                    )

                    HStack(spacing: 24) {
                        metadata(item)
                            .frame(width: sideWidth, alignment: .leading)

                        Spacer(minLength: 0)

                        actionRail(item)
                            .frame(width: 250)
                    }
                    .frame(width: shellWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .transition(.opacity)
            }

            if model.controlsVisible {
                playbackChrome
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
                progressChrome(item)
                    .transition(.opacity)
            }
        }
    }

    private func metadata(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                AsyncImage(url: item.author.avatar.flatMap(URL.init(string:))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Circle()
                            .fill(.white.opacity(0.16))
                            .overlay {
                                Text(String(item.author.name.prefix(1)))
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                            }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.72), lineWidth: 1.5))

                Text("@\(item.author.name)")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .foregroundStyle(.white)
            }

            Text(item.desc)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(3)
                .frame(maxWidth: 960, alignment: .leading)
                .shadow(color: .black.opacity(0.7), radius: 8, y: 3)
                .accessibilityIdentifier("doutv.title")

            HStack(spacing: 18) {
                Label(item.music.isEmpty ? "原声" : item.music, systemImage: "music.note")
                    .lineLimit(1)
                if item.isAd == true {
                    Text("广告")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.16), in: Capsule())
                }
            }
            .font(.system(size: TVDesign.secondarySize, weight: .medium))
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .padding(.leading, 2)
    }

    private func actionRail(_ item: FeedItem) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                actionButton(
                    title: "搜索",
                    symbol: "magnifyingglass",
                    tint: .white,
                    identifier: "doutv.search.open",
                    accessibilityLabel: "搜索",
                    buttonWidth: 117,
                    minHeight: 100
                ) {
                    showSearch = true
                }
                .focused($focused, equals: .search)

                actionButton(
                    title: "更多",
                    symbol: "ellipsis",
                    tint: .white,
                    identifier: "doutv.action.more",
                    accessibilityLabel: "更多选项",
                    buttonWidth: 117,
                    minHeight: 100
                ) {
                    showMore = true
                }
                .focused($focused, equals: .more)
            }
            .frame(width: 250)

            Divider()
                .overlay(Color.white.opacity(0.18))
                .frame(width: 180)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.digg + (isLiked ? 1 : 0)),
                symbol: isLiked ? "heart.fill" : "heart",
                tint: isLiked ? TVDesign.accent : .white,
                identifier: "doutv.action.like",
                accessibilityLabel: isLiked
                    ? "取消点赞，\(FeedFormatting.compactCount(item.stats.digg + 1)) 个赞"
                    : "点赞，\(FeedFormatting.compactCount(item.stats.digg)) 个赞"
            ) {
                if model.isLoggedIn {
                    model.toggleLike()
                } else {
                    showLogin = true
                }
            }
            .focused($focused, equals: .like)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.collect + (isCollected ? 1 : 0)),
                symbol: isCollected ? "bookmark.fill" : "bookmark",
                tint: isCollected ? Color.yellow : .white,
                identifier: "doutv.action.collect",
                accessibilityLabel: isCollected ? "取消收藏" : "收藏"
            ) {
                if model.isLoggedIn {
                    model.toggleCollect()
                } else {
                    showLogin = true
                }
            }
            .focused($focused, equals: .collect)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.comment),
                symbol: "text.bubble.fill",
                tint: .white,
                identifier: "doutv.action.comments",
                accessibilityLabel: "评论，\(FeedFormatting.compactCount(item.stats.comment)) 条"
            ) {
                showComments = true
                Task { await model.loadComments() }
            }
            .focused($focused, equals: .comments)
        }
        .focusSection()
    }

    private func actionButton(
        title: String,
        symbol: String,
        tint: Color,
        identifier: String,
        accessibilityLabel: String,
        buttonWidth: CGFloat = 250,
        minHeight: CGFloat = 150,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .frame(width: 70, height: 70)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay {
                        Circle().stroke(Color.white.opacity(0.12), lineWidth: 1)
                    }
                Text(title)
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(width: buttonWidth)
            .frame(minHeight: minHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(TVRemoteLikeButtonStyle())
        .onMoveCommand { direction in
            if direction == .left {
                leaveActionRail()
            }
        }
        .onExitCommand(perform: leaveActionRail)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    private var playbackChrome: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(.ultraThinMaterial)
                            .frame(width: 88, height: 88)
                            .overlay {
                                Circle().stroke(
                                    focused == .playback
                                        ? Color.white
                                        : Color.white.opacity(0.22),
                                    lineWidth: focused == .playback ? 3 : 1
                                )
                            }
                        Circle()
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                            .frame(width: 98, height: 98)
                            .scaleEffect(focused == .playback ? 1.08 : 1)
                        if model.playback.playbackError != nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(.orange)
                        } else if model.playback.isBuffering {
                            ProgressView()
                                .controlSize(.large)
                                .tint(.white)
                        } else {
                            Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)

                    Text(
                        model.playback.playbackError == nil
                            ? playbackHint
                            : "加载失败 · Select 重试 · ↓ 下一条"
                    )
                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .accessibilityHidden(true)
                }
                Spacer()
            }
            Spacer()
        }
        .allowsHitTesting(true)
    }

    private func progressChrome(_ item: FeedItem) -> some View {
        let total = model.playback.duration > 0 ? model.playback.duration : item.duration
        let progress = total > 0
            ? min(max(model.playback.currentTime / total, 0), 1)
            : model.progress
        return VStack {
            Spacer()
            VStack(spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.2))
                        Capsule()
                            .fill(Color.white.opacity(0.92))
                            .frame(width: proxy.size.width * progress)
                    }
                }
                .frame(height: 4)

                HStack {
                    Text(FeedFormatting.duration(model.playback.currentTime))
                    Spacer()
                    Text(FeedFormatting.duration(total))
                }
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
            }
            .padding(.horizontal, TVDesign.contentInset)
            .padding(.bottom, 24)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("播放进度 \(Int(progress * 100))%")
        .accessibilityIdentifier("doutv.progress")
    }

    private var loadingView: some View {
        VStack(spacing: 24) {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
            Text("正在连接抖音")
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .accessibilityIdentifier("doutv.loading")
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 26) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(TVDesign.secondaryText)
            Text("暂时无法加载推荐")
                .font(.system(size: 36, weight: .bold, design: .rounded))
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .regular))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
            HStack(spacing: 18) {
                Button("重试") {
                    Task { await model.retry() }
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .accessibilityIdentifier("doutv.retry")
            }
        }
        .padding(58)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    private func channelMessageView(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: model.selectedChannel == .live ? "dot.radiowaves.left.and.right" : "person.2.fill")
                .font(.system(size: 42, weight: .light))
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(TVDesign.secondaryText)
                .frame(maxWidth: 700)
            HStack(spacing: 16) {
                if !model.isLoggedIn, model.selectedChannel == .following {
                    Button("登录抖音") {
                        showLogin = true
                    }
                    .buttonStyle(TVFocusableCapsuleStyle())
                    .focused($channelLoginFocused)
                    .accessibilityIdentifier("doutv.channel.login")
                }
            }
        }
        .padding(52)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        }
    }

    private func toastView(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 36)
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.toast")
    }

    private func seekFeedbackView(_ text: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: text.hasPrefix("快退") ? "gobackward.10" : "goforward.10")
                .font(.system(size: 42, weight: .semibold))
            Text(text)
                .font(.system(size: 25, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 34)
        .padding(.vertical, 24)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("doutv.seek.feedback")
    }

    private var channelLoadingBadge: some View {
        VStack {
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)
                Text(model.selectedChannel == .live ? "正在进入直播" : "正在加载关注流")
            }
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 122)
            Spacer()
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.channel.loading")
    }

    private var isLiked: Bool {
        model.current.map { model.liked.contains($0.id) } ?? false
    }

    private var isCollected: Bool {
        model.current.map { model.collected.contains($0.id) } ?? false
    }

    private var videoPositionText: String {
        guard let index = model.currentIndex else { return "1 / 1" }
        return "\(index + 1) / \(max(model.sequence.items.count, 1))"
    }

    private var playbackHint: String {
        "↑ ↓ 切换视频 · ← → 快退/快进 · Select 打开操作栏"
    }

    private var playbackAccessibilityHint: String {
        "上下切换视频，左右轻按快退快进 10 秒，长按倍速快退快进；按选择键打开右侧操作栏"
    }

    private func restorePlaybackFocus() {
        model.revealControls()
        requestFeedFocus()
    }

    private func requestFeedFocus() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            focused = .playback
            resetFocus(in: preferredFocusNamespace)
        }
    }

    private func revealActionRail() {
        model.revealControls()
        focused = .like
    }

    private func leaveActionRail() {
        model.dismissControls()
        focused = .playback
    }

    private func handleDirectionalPressBegan(_ type: UIPress.PressType) {
        switch type {
        case .upArrow:
            advanceShort(.previous)
        case .downArrow:
            advanceShort(.next)
        case .leftArrow:
            scheduleHorizontalTap(direction: .previous)
        case .rightArrow:
            scheduleHorizontalTap(direction: .next)
        default:
            break
        }
    }

    private func handleDirectionalHoldBegan(_ type: UIPress.PressType) {
        switch type {
        case .leftArrow:
            beginHorizontalHold(.previous)
        case .rightArrow:
            beginHorizontalHold(.next)
        default:
            break
        }
    }

    private func handleDirectionalPressEnded(_ type: UIPress.PressType, didHold: Bool) {
        if didHold {
            endHorizontalHold()
            return
        }
    }

    private func beginHorizontalHold(_ direction: FeedDirection) {
        focused = .playback
        horizontalTapTask?.cancel()
        horizontalTapTask = nil
        activeHoldDirection = direction
        holdSpeed = 2
        model.beginSeekHold(direction, speed: holdSpeed)
        showHoldFeedback(direction: direction, speed: holdSpeed)
        holdCycleTask?.cancel()
        holdCycleTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, activeHoldDirection == direction else { return }
                holdSpeed = holdSpeed >= 4 ? 2 : holdSpeed + 1
                model.beginSeekHold(direction, speed: holdSpeed)
                showHoldFeedback(direction: direction, speed: holdSpeed)
            }
        }
    }

    private func endHorizontalHold() {
        guard activeHoldDirection != nil else { return }
        holdCycleTask?.cancel()
        holdCycleTask = nil
        activeHoldDirection = nil
        model.endSeekHold()
        focused = .playback
        seekFeedbackTask?.cancel()
        seekFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.14)) {
                seekFeedback = nil
            }
        }
    }

    private func scheduleHorizontalTap(direction: FeedDirection) {
        horizontalTapTask?.cancel()
        horizontalTapTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            guard !Task.isCancelled, activeHoldDirection == nil else {
                return
            }
            focused = .playback
            let seconds = direction == .next
                ? ShortsRemoteRouter.seekInterval
                : -ShortsRemoteRouter.seekInterval
            seek(by: seconds)
        }
    }

    private func handleFallbackHorizontalMove(_ direction: MoveCommandDirection) {
        let feedDirection: FeedDirection
        switch direction {
        case .left: feedDirection = .previous
        case .right: feedDirection = .next
        default: return
        }
        focused = .playback
        DispatchQueue.main.async {
            focused = .playback
        }
        let now = ProcessInfo.processInfo.systemUptime
        let repeating = lastHorizontalDirection == feedDirection
            && now - lastHorizontalMoveAt < 0.32
        lastHorizontalDirection = feedDirection
        lastHorizontalMoveAt = now

        if repeating {
            horizontalTapTask?.cancel()
            if activeHoldDirection == nil {
                beginHorizontalHold(feedDirection)
            }
        } else {
            scheduleHorizontalTap(direction: feedDirection)
        }

        horizontalReleaseTask?.cancel()
        horizontalReleaseTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, lastHorizontalDirection == feedDirection else { return }
            lastHorizontalDirection = nil
            if activeHoldDirection != nil {
                endHorizontalHold()
            }
        }
    }

    private func showHoldFeedback(direction: FeedDirection, speed: Float) {
        let prefix = direction == .next ? "快进" : "快退"
        withAnimation(.easeOut(duration: 0.1)) {
            seekFeedback = "\(Int(speed))× \(prefix)"
        }
    }

    private func advanceShort(_ direction: FeedDirection) {
        guard !pagingLocked else { return }
        pagingLocked = true
        model.advance(direction)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            focused = .playback
            pagingLocked = false
        }
    }

    private func seek(by seconds: Double) {
        guard seconds != 0 else { return }
        model.seek(by: seconds)
        focused = .playback
        let prefix = seconds < 0 ? "快退" : "快进"
        let time = FeedFormatting.duration(model.playback.currentTime)
        withAnimation(.easeOut(duration: 0.12)) {
            seekFeedback = "\(prefix) \(Int(abs(seconds))) 秒 · \(time)"
        }
        seekFeedbackTask?.cancel()
        seekFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_400))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.16)) {
                seekFeedback = nil
            }
        }
    }
}

private struct TVFocusableCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVFocusableCapsuleBody(configuration: configuration)
    }
}

private struct TVVideoPositionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVVideoPositionBody(configuration: configuration)
    }
}

private struct TVVideoPositionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white.opacity(0.82))
            .background(
                isFocused ? Color.white : Color.black.opacity(0.36),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    Color.white.opacity(isFocused ? 0.9 : 0.14),
                    lineWidth: isFocused ? 2 : 1
                )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(color: isFocused ? .white.opacity(0.3) : .clear, radius: 12)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.8 : 0.9)
    }
}

private struct TVFocusableCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 30)
            .frame(height: 58)
            .background(
                isFocused ? Color.white.opacity(0.24) : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.12),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.06 : 1)
            .shadow(color: isFocused ? .white.opacity(0.28) : .clear, radius: 14)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
