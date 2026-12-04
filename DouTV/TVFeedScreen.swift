import DouTVCore
import SwiftUI

struct TVFeedScreen: View {
    @ObservedObject var model: FeedViewModel
    @FocusState private var focused: TVFocusTarget?
    @FocusState private var channelBackFocused: Bool
    @FocusState private var channelLoginFocused: Bool
    @State private var showComments = false
    @State private var showMore = false
    @State private var showLogin = false
    @State private var showAccount = false
    @State private var showSearch = false

    var body: some View {
        ZStack {
            TVAmbientBackdrop(
                coverURL: model.selectedChannel == .live
                    ? model.currentLiveRoom?.cover.flatMap(URL.init(string:))
                    : model.current?.coverURL
            )

            if model.current != nil {
                TVPlayerSurface(player: model.playback.player)
                    .ignoresSafeArea()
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

            if model.selectedChannel == .live, let room = model.currentLiveRoom {
                liveChrome(room)
            } else if model.initialLoadFinished, let item = model.current {
                feedChrome(item)
                    .transition(.opacity)
            } else if model.loading || !model.initialLoadFinished {
                loadingView
            } else if let error = model.errorMessage {
                errorView(error)
            }

            if let message = model.channelMessage {
                channelMessageView(message)
            }

            if let toast = model.toast {
                toastView(toast)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.controlsVisible)
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .defaultFocus($focused, .playback)
        .onPlayPauseCommand {
            model.togglePlayback()
            if model.controlsVisible {
                focused = .playback
            }
        }
        .onExitCommand {
            if showComments {
                showComments = false
            } else if showMore {
                showMore = false
            } else if model.channelMessage != nil {
                model.dismissChannelMessage()
            } else if model.controlsVisible {
                model.hideControls()
            } else {
                model.revealControls()
                focused = .playback
            }
        }
        .onChange(of: focused) { _, _ in
            if !model.controlsVisible {
                model.revealControls()
            }
        }
        .onChange(of: model.controlsVisible) { _, visible in
            if !visible {
                focused = .playback
            }
        }
        .onChange(of: model.initialLoadFinished) { _, finished in
            if finished, model.current != nil, model.channelMessage == nil {
                focused = .playback
            }
        }
        .onChange(of: model.channelMessage) { _, message in
            if message != nil {
                DispatchQueue.main.async {
                    if !model.isLoggedIn, model.selectedChannel == .following {
                        channelLoginFocused = true
                    } else {
                        channelBackFocused = true
                    }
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
        .sheet(isPresented: $showComments) {
            TVCommentsPanel(model: model)
        }
        .sheet(isPresented: $showMore) {
            TVMorePanel(model: model, isPresented: $showMore)
        }
        .sheet(
            isPresented: $showLogin,
            onDismiss: {
                model.endCover()
                Task { await model.reloadAfterLoginIfNeeded() }
            }
        ) {
            TVLoginView(login: model.login)
        }
        .sheet(isPresented: $showAccount) {
            TVAccountPanel(model: model)
        }
        .sheet(isPresented: $showSearch) {
            TVSearchPanel(model: model)
        }
    }

    @ViewBuilder
    private func feedChrome(_ item: FeedItem) -> some View {
        ZStack {
            VStack {
                if model.controlsVisible {
                    channelBar
                        .padding(.top, TVDesign.topInset)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }

            if model.controlsVisible {
                HStack(alignment: .bottom) {
                    metadata(item)
                    Spacer(minLength: 120)
                    actionRail(item)
                }
                .tvScreenPadding()
                .padding(.bottom, 72)
                .transition(.opacity)
            }

            if model.controlsVisible {
                playbackChrome
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func liveChrome(_ room: DouyinLiveRoom) -> some View {
        ZStack {
            VStack {
                if model.controlsVisible {
                    channelBar
                        .padding(.top, TVDesign.topInset)
                }
                Spacer()
            }
            if model.controlsVisible {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Text("直播")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(TVDesign.accent, in: Capsule())
                            if !room.viewers.isEmpty {
                                Label(room.viewers, systemImage: "person.2.fill")
                                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                                    .foregroundStyle(TVDesign.secondaryText)
                            }
                        }
                        Text(room.title.isEmpty ? "\(room.owner) 正在直播" : room.title)
                            .font(.system(size: 35, weight: .semibold, design: .rounded))
                            .lineLimit(3)
                            .frame(maxWidth: 980, alignment: .leading)
                        Text("@\(room.owner)")
                            .font(.system(size: 23, weight: .semibold, design: .rounded))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                    Spacer()
                }
                .tvScreenPadding()
                .padding(.bottom, 72)
            }
            if model.controlsVisible {
                playbackChrome
            }
        }
    }

    private var channelBar: some View {
        HStack(spacing: 6) {
            Text("DouTV")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(TVDesign.accent)
                .padding(.trailing, 18)

            ForEach(FeedChannel.allCases, id: \.self) { channel in
                Button {
                    model.selectChannel(channel)
                    focused = .channel(channel)
                } label: {
                    HStack(spacing: 8) {
                        if model.selectedChannel == channel {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 6, height: 6)
                                .shadow(color: .white.opacity(0.6), radius: 5)
                        }
                        Text(channel.title)
                    }
                }
                .buttonStyle(TVChannelButtonStyle())
                .focused($focused, equals: .channel(channel))
                .accessibilityIdentifier("doutv.channel.\(channel.rawValue)")
            }

            Spacer()

            Button {
                model.revealControls()
                Task { await model.refresh() }
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
            .focused($focused, equals: .refresh)
            .accessibilityIdentifier("doutv.refresh")

            Button {
                showSearch = true
            } label: {
                Label("搜索", systemImage: "magnifyingglass")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
            .focused($focused, equals: .search)
            .accessibilityIdentifier("doutv.search.open")

            Button {
                if model.isLoggedIn {
                    showAccount = true
                } else {
                    showLogin = true
                }
            } label: {
                Label(
                    model.isLoggedIn ? "账号" : "登录",
                    systemImage: model.isLoggedIn
                        ? "person.crop.circle.badge.checkmark"
                        : "person.crop.circle"
                )
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .padding(.horizontal, 20)
                .frame(height: 52)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
            .focused($focused, equals: .account)
            .accessibilityIdentifier("doutv.account")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay {
            Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1)
        }
        .tvScreenPadding()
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
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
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
            .font(.system(size: 18, weight: .medium, design: .rounded))
            .foregroundStyle(TVDesign.secondaryText)
            .frame(maxWidth: 900, alignment: .leading)
        }
        .padding(.leading, 2)
    }

    private func actionRail(_ item: FeedItem) -> some View {
        VStack(spacing: 18) {
            actionButton(
                title: FeedFormatting.compactCount(item.stats.digg + (isLiked ? 1 : 0)),
                symbol: isLiked ? "heart.fill" : "heart",
                tint: isLiked ? TVDesign.accent : .white,
                identifier: "doutv.action.like"
            ) {
                model.toggleLike()
            }
            .focused($focused, equals: .like)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.comment),
                symbol: "text.bubble.fill",
                tint: .white,
                identifier: "doutv.action.comments"
            ) {
                showComments = true
                Task { await model.loadComments() }
            }
            .focused($focused, equals: .comments)

            actionButton(
                title: FeedFormatting.compactCount(item.stats.collect + (isCollected ? 1 : 0)),
                symbol: isCollected ? "bookmark.fill" : "bookmark",
                tint: isCollected ? Color.yellow : .white,
                identifier: "doutv.action.collect"
            ) {
                model.toggleCollect()
            }
            .focused($focused, equals: .collect)

            actionButton(
                title: "更多",
                symbol: "ellipsis",
                tint: .white,
                identifier: "doutv.action.more"
            ) {
                showMore = true
            }
            .focused($focused, equals: .more)
        }
    }

    private func actionButton(
        title: String,
        symbol: String,
        tint: Color,
        identifier: String,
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
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
        }
        .buttonStyle(TVRemoteLikeButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private var playbackChrome: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button {
                    model.togglePlayback()
                } label: {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 88, height: 88)
                        .background(.ultraThinMaterial, in: Circle())
                        .overlay {
                            Circle().stroke(Color.white.opacity(0.22), lineWidth: 1)
                        }
                }
                .buttonStyle(TVRemoteLikeButtonStyle())
                .focused($focused, equals: .playback)
                .onMoveCommand(perform: handlePlaybackMove)
                .accessibilityLabel(model.isPlaying ? "暂停" : "播放")
                .accessibilityIdentifier("doutv.playback")
                Spacer()
            }
            Spacer()
        }
        .allowsHitTesting(true)
    }

    private var loadingView: some View {
        VStack(spacing: 24) {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
            Text("正在连接抖音")
                .font(.system(size: 25, weight: .medium, design: .rounded))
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
                .font(.system(size: 22, weight: .regular, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 720)
            HStack(spacing: 18) {
                Button("重试") {
                    Task { await model.retry() }
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .accessibilityIdentifier("doutv.retry")
                Button("退出") {
                    model.pauseForInactivity()
                }
                .buttonStyle(TVFocusableCapsuleStyle())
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
                .font(.system(size: 25, weight: .medium, design: .rounded))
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
                Button("回到推荐") {
                    model.dismissChannelMessage()
                    focused = .channel(.recommended)
                    channelBackFocused = false
                    channelLoginFocused = false
                }
                .buttonStyle(TVFocusableCapsuleStyle())
                .focused($channelBackFocused)
                .accessibilityIdentifier("doutv.channel.back")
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
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 36)
        }
        .allowsHitTesting(false)
        .accessibilityIdentifier("doutv.toast")
    }

    private var isLiked: Bool {
        model.current.map { model.liked.contains($0.id) } ?? false
    }

    private var isCollected: Bool {
        model.current.map { model.collected.contains($0.id) } ?? false
    }

    private func handlePlaybackMove(_ direction: MoveCommandDirection) {
        let input: TVMoveDirection
        switch direction {
        case .up: input = .up
        case .down: input = .down
        case .left: input = .left
        case .right: input = .right
        @unknown default: return
        }
        switch ShortsRemoteRouter.command(for: input) {
        case .previousShort:
            model.advance(.previous)
        case .nextShort:
            model.advance(.next)
        case .focusChannels:
            model.revealControls()
            focused = .channel(.recommended)
        case .focusActions:
            model.revealControls()
            focused = .like
        case nil:
            break
        }
    }
}

private struct TVFocusableCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVFocusableCapsuleBody(configuration: configuration)
    }
}

private struct TVFocusableCapsuleBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 22, weight: .semibold, design: .rounded))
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
