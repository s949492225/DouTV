import DouTVCore
import SwiftUI

struct TVLiveBrowserPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var appRouter: TVAppRootRouter
    let onShowNavigation: () -> Void
    @State private var didLoad = false
    @State private var lastFocused: LiveBrowserFocusTarget?
    @State private var focusTask: Task<Void, Never>?
    @State private var routeRestoreTask: Task<Void, Never>?
    @State private var focusGeneration = 0
    @FocusState private var focused: LiveBrowserFocusTarget?
    @Namespace private var browserFocusScope

    private let gridColumns = [
        GridItem(.flexible(), spacing: 48),
        GridItem(.flexible(), spacing: 48),
        GridItem(.flexible(), spacing: 48)
    ]

    var body: some View {
        browser
        .task {
            guard !didLoad else { return }
            didLoad = true
            requestFocus(.refresh)
            await model.loadLiveRooms()
            await Task.yield()
            restorePreferredFocus(preferCurrent: true)
        }
        .focusScope(browserFocusScope)
        .onChange(of: model.livePlaybackContext) { previous, current in
            guard previous != nil, current == nil else { return }
            restorePreferredFocusAfterRoutePop()
        }
        .onExitCommand(perform: onShowNavigation)
    }

    private var browser: some View {
        ZStack {
            TVAmbientBackdrop(
                coverURL: (model.currentLiveRoom ?? model.liveRooms.first)?
                    .cover
                    .flatMap(URL.init(string:))
            )
            TVPageScaffold(
                accessibilityIdentifier: "doutv.live.browser.page.surface"
            ) {
                VStack(
                    alignment: .leading,
                    spacing: TVDesign.pageSectionSpacing
                ) {
                    browserHeader
                        .focusSection()

                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(
                                alignment: .leading,
                                spacing: TVDesign.pageSectionSpacing
                            ) {
                                if model.liveRoomsLoading,
                                   model.liveRooms.isEmpty {
                                    loadingState
                                } else if let message = model.channelMessage,
                                          model.liveRooms.isEmpty {
                                    errorState(message)
                                } else if model.liveRooms.isEmpty {
                                    emptyState
                                } else {
                                    if !model.followedLiveRooms.isEmpty {
                                        followedShelf
                                            .id("live-browser-section-followed")
                                    }
                                    featuredShelf
                                        .id("live-browser-section-featured")
                                    allRoomsGrid
                                        .id("live-browser-section-grid")
                                }
                            }
                            .padding(.bottom, 60)
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                        }
                        .scrollIndicators(.hidden)
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity
                        )
                        .onChange(of: focused) { _, target in
                            scrollBrowser(proxy, to: target)
                        }
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if focused == nil {
                requestFocus(.refresh)
            }
        }
        .onChange(of: focused) { _, target in
            if let target {
                lastFocused = target
            }
        }
        .onDisappear {
            cancelFocusRequest()
            routeRestoreTask?.cancel()
            routeRestoreTask = nil
        }
    }

    private var browserHeader: some View {
        TVPageMenuTitleRow(
            title: "正在直播",
            accessibilityIdentifier: "doutv.live.browser.title"
        ) {
            Button {
                Task {
                    await model.loadLiveRooms(reset: true)
                    await Task.yield()
                    reconcileFocus(preferCurrent: false)
                }
            } label: {
                HStack(spacing: 10) {
                    if model.liveRoomsLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Label("刷新直播", systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(TVLiveSecondaryButtonStyle())
            .focused($focused, equals: .refresh)
            .onMoveCommand { direction in
                if direction == .down, !model.liveRooms.isEmpty {
                    requestFocus(
                        LiveBrowserFocusResolver.preferred(
                            currentRoomID: nil,
                            followedRoomIDs: model.followedLiveRooms.map(\.id),
                            liveRoomIDs: model.liveRooms.map(\.id)
                        ),
                        after: 40
                    )
                }
            }
            .accessibilityIdentifier("doutv.live.browser.refresh")
        }
    }

    private var featuredShelf: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("热门推荐")
                .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 36) {
                        ForEach(
                            model.liveRooms.prefix(
                                LiveBrowserFocusResolver.featuredLimit
                            )
                        ) { room in
                            Button {
                                open(room)
                            } label: {
                                TVLiveRoomCard(
                                    room: room,
                                    width: 390,
                                    imageHeight: 220,
                                    isCurrent: model.currentLiveRoom?.id == room.id
                                )
                            }
                            .buttonStyle(TVLiveCardButtonStyle())
                            .focused($focused, equals: .featured(room.id))
                            .id(
                                LiveBrowserFocusTarget
                                    .featured(room.id)
                                    .scrollAnchor ?? ""
                            )
                            .accessibilityLabel(accessibilityLabel(room))
                            .accessibilityIdentifier("doutv.live.featured.\(room.id)")
                        }
                    }
                    .padding(.vertical, 24)
                    .padding(
                        .horizontal,
                        TVDesign.trailingPanelScreenInset
                            + TVDesign.focusClearance
                    )
                }
                .scrollIndicators(.hidden)
                .focusSection()
                .onAppear {
                    scrollShelf(proxy, to: focused)
                }
                .onChange(of: focused) { _, target in
                    scrollShelf(proxy, to: target)
                }
            }
        }
    }

    private var followedShelf: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Text("关注的直播")
                    .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))
                Text("\(model.followedLiveRooms.count) 位正在直播")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                if model.followedLiveLoading {
                    ProgressView().controlSize(.small)
                }
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 24) {
                        ForEach(model.followedLiveRooms) { room in
                            Button {
                                open(room)
                            } label: {
                                followedLiveCard(room)
                            }
                            .buttonStyle(TVLiveCardButtonStyle())
                            .focused($focused, equals: .followed(room.id))
                            .id(
                                LiveBrowserFocusTarget
                                    .followed(room.id)
                                    .scrollAnchor ?? ""
                            )
                            .accessibilityLabel(accessibilityLabel(room))
                            .accessibilityIdentifier(
                                "doutv.live.followed.\(room.id)"
                            )
                        }
                    }
                    .padding(.vertical, 24)
                    .padding(
                        .horizontal,
                        TVDesign.trailingPanelScreenInset
                            + TVDesign.focusClearance
                    )
                }
                .scrollIndicators(.hidden)
                .focusSection()
                .onAppear {
                    scrollShelf(proxy, to: focused)
                }
                .onChange(of: focused) { _, target in
                    scrollShelf(proxy, to: target)
                }
            }
        }
    }

    private var allRoomsGrid: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("全部直播")
                .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 30) {
                ForEach(model.liveRooms) { room in
                    Button {
                        open(room)
                    } label: {
                        TVLiveRoomCard(
                            room: room,
                            width: nil,
                            imageHeight: 226,
                            isCurrent: model.currentLiveRoom?.id == room.id
                        )
                    }
                    .buttonStyle(TVLiveCardButtonStyle())
                    .focused($focused, equals: .grid(room.id))
                    .id(
                        LiveBrowserFocusTarget
                            .grid(room.id)
                            .scrollAnchor ?? ""
                    )
                    .accessibilityLabel(accessibilityLabel(room))
                    .accessibilityIdentifier("doutv.live.room.\(room.id)")
                }
            }
            .padding(.vertical, 24)
            .padding(
                .horizontal,
                TVDesign.trailingPanelScreenInset + TVDesign.focusClearance
            )
            .focusSection()
        }
    }

    private var loadingState: some View {
        VStack(
            alignment: .leading,
            spacing: TVDesign.pageSectionSpacing
        ) {
            HStack(spacing: 16) {
                Text("热门推荐")
                    .font(
                        .system(
                            size: TVDesign.sectionTitleSize,
                            weight: .bold
                        )
                    )
                ProgressView()
                    .controlSize(.small)
                Spacer()
            }
            HStack(spacing: 24) {
                ForEach(0..<3, id: \.self) { _ in
                    liveBrowserSkeletonCard()
                        .frame(width: 390)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("全部直播")
                .font(
                    .system(
                        size: TVDesign.sectionTitleSize,
                        weight: .bold
                    )
                )
            LazyVGrid(columns: gridColumns, spacing: 30) {
                ForEach(0..<6, id: \.self) { _ in
                    liveBrowserSkeletonCard()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在发现直播频道")
        .accessibilityIdentifier("doutv.live.browser.loading")
    }

    private func liveBrowserSkeletonCard() -> some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(height: 220)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(height: 30)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .frame(width: 150, height: 24)
        }
        .accessibilityHidden(true)
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 56, weight: .light))
            Text("暂时无法加载直播")
                .font(
                    .system(
                        size: TVDesign.pageContentTitleSize,
                        weight: .bold
                    )
                )
            Text(message)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 780)
            Button("重新加载") {
                Task {
                    await model.loadLiveRooms(reset: true)
                    await Task.yield()
                    if model.liveRooms.isEmpty,
                       model.channelMessage != nil {
                        requestFocus(.retry)
                    } else {
                        restorePreferredFocus(preferCurrent: true)
                    }
                }
            }
            .buttonStyle(TVLiveSecondaryButtonStyle())
            .focused($focused, equals: .retry)
            .accessibilityIdentifier("doutv.live.browser.retry")
        }
        .frame(maxWidth: .infinity, minHeight: 640)
        .onAppear {
            requestFocus(.retry)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "暂时没有直播",
            systemImage: "dot.radiowaves.left.and.right",
            description: Text("稍后刷新，或返回推荐流继续观看")
        )
        .frame(maxWidth: .infinity, minHeight: 640)
        .accessibilityIdentifier("doutv.live.browser.empty")
    }

    private func followedLiveCard(
        _ room: DouyinLiveRoom
    ) -> some View {
        VStack(spacing: 7) {
            ZStack(alignment: .bottom) {
                TVRemoteImage(
                    url: room.avatar.flatMap(URL.init(string:))
                ) {
                    Circle()
                        .fill(.white.opacity(0.12))
                        .overlay {
                            Text(String(room.owner.prefix(1)))
                                .font(
                                    .system(
                                        size: 28,
                                        weight: .bold
                                    )
                                )
                        }
                }
                .frame(width: 76, height: 76)
                .clipShape(Circle())
                .padding(4)
                .overlay {
                    Circle().stroke(
                        TVDesign.live,
                        lineWidth: 3
                    )
                }

                Text("直播中")
                    .font(
                        .system(
                            size: 17,
                            weight: .bold
                        )
                    )
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(TVDesign.live, in: Capsule())
                    .offset(y: 9)
            }

            Text(room.owner)
                .font(
                    .system(
                        size: TVDesign.secondarySize,
                        weight: .semibold
                    )
                )
                .lineLimit(1)
                .frame(width: 112)
                .padding(.top, 6)
        }
        .frame(width: 126, height: 132)
    }

    private func reconcileFocus(preferCurrent: Bool = false) {
        guard
            model.livePlaybackContext == nil,
            !appRouter.hasPageRoutes
        else {
            return
        }
        let followedIDs = model.followedLiveRooms.map(\.id)
        let liveIDs = model.liveRooms.map(\.id)
        let target: LiveBrowserFocusTarget
        if preferCurrent {
            target = LiveBrowserFocusResolver.preferred(
                currentRoomID: model.currentLiveRoom?.id,
                followedRoomIDs: followedIDs,
                liveRoomIDs: liveIDs
            )
        } else {
            target = LiveBrowserFocusResolver.resolved(
                retaining: focused ?? lastFocused,
                currentRoomID: model.currentLiveRoom?.id,
                followedRoomIDs: followedIDs,
                liveRoomIDs: liveIDs
            )
        }
        requestFocus(target)
    }

    private func restorePreferredFocus(preferCurrent: Bool) {
        reconcileFocus(preferCurrent: preferCurrent)
    }

    private func restorePreferredFocusAfterRoutePop() {
        routeRestoreTask?.cancel()
        routeRestoreTask = Task { @MainActor in
            for _ in 0..<10 where appRouter.hasPageRoutes {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled, !appRouter.hasPageRoutes else {
                return
            }
            restorePreferredFocus(preferCurrent: true)
            routeRestoreTask = nil
        }
    }

    private func requestFocus(
        _ target: LiveBrowserFocusTarget,
        after milliseconds: Int = 60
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
                model.livePlaybackContext == nil,
                !appRouter.hasPageRoutes
            else {
                return
            }
            let resolvedTarget = resolvedFocusTarget(target)
            focused = resolvedTarget
            if resolvedTarget.scrollAnchor != nil {
                try? await Task.sleep(for: .milliseconds(120))
                guard
                    !Task.isCancelled,
                    generation == focusGeneration,
                    model.livePlaybackContext == nil,
                    !appRouter.hasPageRoutes
                else {
                    return
                }
                focused = resolvedFocusTarget(resolvedTarget)
            }
            focusTask = nil
        }
    }

    private func resolvedFocusTarget(
        _ target: LiveBrowserFocusTarget
    ) -> LiveBrowserFocusTarget {
        let followedIDs = model.followedLiveRooms.map(\.id)
        let liveIDs = model.liveRooms.map(\.id)
        if target == .retry,
           model.liveRooms.isEmpty == false || model.channelMessage == nil {
            return LiveBrowserFocusResolver.preferred(
                currentRoomID: model.currentLiveRoom?.id,
                followedRoomIDs: followedIDs,
                liveRoomIDs: liveIDs
            )
        }
        return LiveBrowserFocusResolver.resolved(
            retaining: target,
            currentRoomID: model.currentLiveRoom?.id,
            followedRoomIDs: followedIDs,
            liveRoomIDs: liveIDs
        )
    }

    private func cancelFocusRequest() {
        focusTask?.cancel()
        focusTask = nil
        focusGeneration += 1
    }

    private func scrollBrowser(
        _ proxy: ScrollViewProxy,
        to target: LiveBrowserFocusTarget?
    ) {
        guard let target else { return }
        switch target {
        case .featured:
            proxy.scrollTo(
                "live-browser-section-featured",
                anchor: .center
            )
        case .grid:
            guard let anchor = target.scrollAnchor else { return }
            proxy.scrollTo(anchor, anchor: .center)
        case .followed:
            proxy.scrollTo(
                "live-browser-section-followed",
                anchor: .center
            )
        case .refresh, .retry:
            break
        }
    }

    private func scrollShelf(
        _ proxy: ScrollViewProxy,
        to target: LiveBrowserFocusTarget?
    ) {
        guard let target, let anchor = target.scrollAnchor else {
            return
        }
        switch target {
        case .featured, .followed:
            proxy.scrollTo(anchor, anchor: .center)
        case .grid, .refresh, .retry:
            break
        }
    }

    private func open(_ room: DouyinLiveRoom) {
        guard room.bestHLS != nil else {
            model.showToast("这个直播间暂时没有可播放线路")
            return
        }
        guard let routeToken = appRouter.pushRootPage(
            routeID: "route.live.playback.page",
            focusScopeID: "live.playback.page.focus",
            initialFocusControlID: "player"
        ) else {
            return
        }
        guard model.playLive(room, externalRouteToken: routeToken) else {
            _ = appRouter.popRootPage(matching: routeToken.instanceID)
            return
        }
    }

    private func accessibilityLabel(_ room: DouyinLiveRoom) -> String {
        let title = room.title.isEmpty ? "\(room.owner) 的直播" : room.title
        return "\(title)，主播 \(room.owner)，\(room.viewers) 人观看，\(model.currentLiveRoom?.id == room.id ? "当前频道，" : "")按下进入"
    }
}

private struct TVLiveRoomCard: View {
    let room: DouyinLiveRoom
    let width: CGFloat?
    let imageHeight: CGFloat
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topLeading) {
                cover
                    .frame(height: imageHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                liveBadge
                    .padding(14)

                VStack {
                    HStack {
                        Spacer()
                        if isCurrent {
                            Label("正在观看", systemImage: "play.fill")
                                .font(.system(size: 25, weight: .semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(.black.opacity(0.72), in: Capsule())
                                .padding(14)
                        }
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        Label(room.viewers, systemImage: "person.2.fill")
                            .font(.system(size: 25, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.64), in: Capsule())
                            .padding(14)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        isCurrent ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isCurrent ? 4 : 1
                    )
            }

            Text(room.title.isEmpty ? "\(room.owner) 正在直播" : room.title)
                .font(.system(size: TVDesign.itemTitleSize, weight: .semibold))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(room.owner)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }

    @ViewBuilder
    private var cover: some View {
        TVRemoteImage(
            url: room.cover.flatMap(URL.init(string:)),
            maxPixel: 960
        ) {
            LinearGradient(
                colors: [
                    Color(red: 0.13, green: 0.18, blue: 0.24),
                    Color(red: 0.05, green: 0.06, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
    }

    private var liveBadge: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(.white)
                .frame(width: 8, height: 8)
            Text("LIVE")
                .font(.system(size: TVDesign.secondarySize, weight: .heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.vertical, 7)
        .background(TVDesign.live, in: Capsule())
    }
}

struct TVLiveCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveCardButtonBody(configuration: configuration)
    }
}

private struct TVLiveCardButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .scaleEffect(isFocused ? 1.055 : 1)
            .brightness(isFocused ? 0.06 : 0)
            .shadow(
                color: isFocused ? .white.opacity(0.34) : .black.opacity(0.36),
                radius: isFocused ? 22 : 10,
                y: isFocused ? 0 : 6
            )
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct TVLiveSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveSecondaryButtonBody(configuration: configuration)
    }
}

private struct TVLiveSecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .padding(.horizontal, 28)
            .frame(minHeight: 72)
            .background(
                isFocused ? Color.white.opacity(0.25) : Color.white.opacity(0.09),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.14),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(
                isEnabled
                    ? (configuration.isPressed ? 0.8 : 1)
                    : 0.42
            )
    }
}
