import DouTVCore
import SwiftUI

struct TVFollowMetricFocusRequest: Equatable {
    let kind: FeedRelationKind
    let generation: UUID
}

struct TVProfilePage: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    let onOpenLibraryPlayback: (
        FeedItem,
        DouyinLibraryKind
    ) -> Void
    let onOpenCollections: () -> Void
    let onOpenFollowPage: (
        FeedRelationKind,
        FeedUserProfile
    ) -> Void
    let isCovered: Bool
    let followMetricFocusRequest: TVFollowMetricFocusRequest?
    let collectionFocusRequest: UUID?
    @Environment(\.resetFocus) private var resetFocus
    @State private var pageInstanceID = UUID()
    @State private var showLogin = false
    @State private var confirmLogout = false
    @State private var selectedLibraryKind: DouyinLibraryKind = .posts
    @State private var libraryFocusArmed = false
    @State private var menuGuardUntil: TimeInterval = 0
    @State private var defaultFollowPageKind: FeedRelationKind = .following
    @State private var defaultCollectionFocus = false
    @State private var pendingLibraryReturn:
        (kind: DouyinLibraryKind, itemID: String)?
    @Namespace private var profileFocusScope
    @State private var profileFocusTask: Task<Void, Never>?
    @State private var libraryReturnTask: Task<Void, Never>?
    @FocusState private var focused: ProfileFocus?

    private enum ProfileFocus: Hashable {
        case login
        case followPage(FeedRelationKind)
        case collectionTopics
        case libraryTab(DouyinLibraryKind)
        case libraryAction(DouyinLibraryKind)
        case libraryItem(DouyinLibraryKind, String)
        case libraryLoadMore(DouyinLibraryKind)
        case logout
    }

    private var profileSurfaceCovered: Bool {
        profileOverlayVisible || isCovered
    }

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            TVPageScaffold(
                accessibilityIdentifier: "doutv.profile.page.surface"
            ) {
                VStack(
                    alignment: .leading,
                    spacing: TVDesign.moduleSpacing
                ) {
                    TVPageMenuTitleRow(
                        title: "我的",
                        accessibilityIdentifier: "doutv.profile.title"
                    )
                    profileHeader
                        .accessibilityHidden(profileSurfaceCovered)
                    profileScrollContent
                        .accessibilityHidden(profileSurfaceCovered)
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
                .accessibilityElement(
                    children: profileSurfaceCovered ? .ignore : .contain
                )
                .accessibilityHidden(profileSurfaceCovered)
            }
            .focusScope(profileFocusScope)
            .disabled(profileSurfaceCovered)
            .accessibilityHidden(profileSurfaceCovered)

        }
        .preferredColorScheme(.dark)
        .disabled(profileSurfaceCovered)
        .allowsHitTesting(!profileSurfaceCovered)
        .accessibilityHidden(profileSurfaceCovered)
        .defaultFocus(
            $focused,
            isCovered ? nil : defaultFocus
        )
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            Task {
                await model.reloadAfterLoginIfNeeded()
                await model.loadAccountProfile()
                guard model.isLoggedIn,
                      !isCovered else {
                    return
                }
                defaultFollowPageKind = .following
                defaultCollectionFocus = false
                focused = .followPage(.following)
                try? await Task.sleep(for: .milliseconds(180))
                guard focused == .followPage(.following) else { return }
                libraryFocusArmed = true
            }
        }) {
            TVLoginDialog(model: model, login: model.login)
        }
        .task(id: model.currentAccountCacheScope) {
            if model.isLoggedIn {
                let previousFocus = focused
                await model.loadAccountProfile()
                guard !isCovered else { return }
                if focused == nil || focused == .login {
                    defaultFollowPageKind = .following
                    defaultCollectionFocus = false
                    focused = .followPage(.following)
                }
                try? await Task.sleep(for: .milliseconds(180))
                guard !isCovered else { return }
                defaultFollowPageKind = .following
                defaultCollectionFocus = false
                focused = .followPage(.following)
                libraryFocusArmed = true
                if let previousFocus {
                    if case .libraryTab(let kind) = previousFocus {
                        await model.loadLibrary(kind)
                    } else if case .libraryItem(let kind, _) = previousFocus {
                        await model.loadLibrary(kind)
                    }
                }
            } else {
                libraryFocusArmed = false
            }
        }
        .onChange(of: focused) { _, target in
            guard let target else { return }
            updateRootRouteFocus(target)
            guard case let .libraryTab(kind) = target else {
                return
            }
            guard libraryFocusArmed else { return }
            selectedLibraryKind = kind
            guard model.isLoggedIn else { return }
            Task { await model.loadLibrary(kind) }
        }
        .onChange(of: followMetricFocusRequest) { _, request in
            guard let request else { return }
            defaultFollowPageKind = request.kind
            defaultCollectionFocus = false
            scheduleProfilePageFocus(.followPage(request.kind))
        }
        .onChange(of: collectionFocusRequest) { _, request in
            guard request != nil else { return }
            scheduleProfilePageFocus(.collectionTopics)
        }
        .onChange(of: isCovered) { _, covered in
            if covered {
                profileFocusTask?.cancel()
                profileFocusTask = nil
                focused = nil
            }
        }
        .onChange(of: model.queuePlaybackContext) {
            previous,
            current in
            guard
                previous != nil,
                current == nil
            else {
                return
            }
            guard
                let previous,
                let libraryKind = previous.source.libraryKind
            else {
                return
            }
            pendingLibraryReturn = (
                libraryKind,
                previous.sourceItemID
            )
        }
        .alert("退出抖音账号？", isPresented: $confirmLogout) {
            Button("退出登录", role: .destructive) {
                model.logout()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("退出后仍可匿名浏览推荐。")
        }
        .onExitCommand(perform: handleMenuExit)
        .onDisappear {
            profileFocusTask?.cancel()
            profileFocusTask = nil
            libraryReturnTask?.cancel()
            libraryReturnTask = nil
        }
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Profile page state")
                .accessibilityValue(profilePageStateValue)
                .accessibilityIdentifier("doutv.profile.page.state")
        }
        #endif
    }

    private var profileScrollContent: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(
                    alignment: .leading,
                    spacing: TVDesign.shelfSpacing
                ) {
                    librarySection
                }
                .padding(.top, TVDesign.pageSectionSpacing)
                .padding(.bottom, TVDesign.safeAreaInset)
                .frame(
                    maxWidth: .infinity,
                    alignment: .leading
                )
            }
            .scrollIndicators(.hidden)
            .onChange(of: pendingLibraryReturn?.itemID) { _, itemID in
                guard
                    itemID != nil,
                    let pending = pendingLibraryReturn
                else {
                    return
                }
                selectedLibraryKind = pending.kind
                libraryReturnTask?.cancel()
                libraryReturnTask = Task { @MainActor in
                    await restorePendingLibraryItem(
                        pending,
                        scrollProxy: scrollProxy
                    )
                }
            }
        }
    }

    private func restorePendingLibraryItem(
        _ pending: (kind: DouyinLibraryKind, itemID: String),
        scrollProxy: ScrollViewProxy
    ) async {
        for _ in 0..<20 where isCovered {
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard !Task.isCancelled, !isCovered else {
            pendingLibraryReturn = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        let scrollID = "profile-library-" + pending.itemID
        withAnimation(.easeOut(duration: 0.18)) {
            scrollProxy.scrollTo(scrollID, anchor: .center)
        }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled, !isCovered else {
            pendingLibraryReturn = nil
            return
        }
        guard model.libraryItems(for: pending.kind).contains(
            where: { $0.id == pending.itemID }
        ) else {
            focused = .libraryTab(pending.kind)
            resetFocus(in: profileFocusScope)
            pendingLibraryReturn = nil
            libraryReturnTask = nil
            return
        }
        focused = .libraryItem(
            pending.kind,
            pending.itemID
        )
        pendingLibraryReturn = nil
        libraryReturnTask = nil
    }

    #if DEBUG
    private var profilePageStateValue: String {
        let active = model.routeFocusStack.activeNode
        return [
            "page:\(pageInstanceID.uuidString)",
            "route:\(active?.routeID ?? "none")",
            "activeInstance:\(active?.instanceID.uuidString ?? "none")",
            "last:\(active?.lastFocusedControlID ?? "none")",
            "depth:\(model.routeFocusStack.nodes.count)",
            "generation:\(model.routeFocusStack.generation)",
            "queue:\(model.authorPlaybackQueueInstanceID?.uuidString ?? "none")",
            "libraryLoads:" + DouyinLibraryKind.allCases.map {
                "\($0.rawValue):\(model.libraryLoadCounts[$0] ?? 0)"
            }.joined(separator: ",")
        ].joined(separator: ",")
    }
    #endif

    private var profileOverlayVisible: Bool {
        model.queuePlaybackContext != nil
            || isCovered
    }

    private func handleMenuExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        onShowNavigation()
    }

    private var profileHeader: some View {
        HStack(alignment: .top, spacing: 16) {
            Group {
                if model.isLoggedIn {
                    profileHeaderContent
                } else {
                    Button {
                        showLogin = true
                    } label: {
                        profileHeaderContent
                    }
                    .buttonStyle(TVProfileHeaderStyle())
                    .focused($focused, equals: .login)
                    .onMoveCommand { direction in
                        if direction == .down {
                            DispatchQueue.main.async {
                                focused = .libraryTab(selectedLibraryKind)
                            }
                        }
                    }
                    .accessibilityLabel("尚未登录，登录抖音")
                    .accessibilityHint("打开扫码登录")
                    .accessibilityIdentifier("profile.login")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.header")
    }

    private var profileHeaderContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 24) {
                TVRemoteImage(
                    url: model.accountProfile?.avatar.flatMap(URL.init(string:))
                ) {
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.46, blue: 0.68),
                                Color(red: 1.0, green: 0.72, blue: 0.50)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(
                            systemName: model.isLoggedIn
                                ? "person.fill"
                                : "person"
                        )
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(Color.black.opacity(0.78))
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(Circle())
                .overlay {
                    Circle().stroke(Color.white.opacity(0.18), lineWidth: 1)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(profileTitle)
                        .font(
                            .system(
                                size: TVDesign.pageContentTitleSize,
                                weight: .bold
                            )
                        )
                        .accessibilityIdentifier("profile.header.title")
                    Text(profileSubtitle)
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                Spacer()
                if !model.isLoggedIn {
                    Image(systemName: "chevron.right")
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                        .accessibilityHidden(true)
                }
            }

            if model.isLoggedIn, let profile = model.accountProfile {
                HStack(spacing: 12) {
                    profileStaticMetric(
                        title: "获赞",
                        value: profile.likes,
                        identifier: "profile.metrics.likes"
                    )
                    profileMetric(
                        .following,
                        value: profile.following,
                        profile: profile
                    )
                    profileMetric(
                        .followers,
                        value: profile.followers,
                        profile: profile
                    )
                    Spacer(minLength: 24)
                    logoutButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onMoveCommand { direction in
            if direction == .down {
                DispatchQueue.main.async {
                    focused = .libraryTab(selectedLibraryKind)
                }
            }
        }
        .focusSection()
    }

    private var profileTitle: String {
        guard model.isLoggedIn else { return "尚未登录" }
        guard let name = model.accountProfile?.name, !name.isEmpty else {
            return "我的抖音"
        }
        return name
    }

    private func profileMetric(
        _ kind: FeedRelationKind,
        value: Int,
        profile: FeedUserProfile
    ) -> some View {
        Button {
            updateRootRouteFocus(.followPage(kind))
            profileFocusTask?.cancel()
            profileFocusTask = nil
            defaultFollowPageKind = kind
            defaultCollectionFocus = false
            focused = .followPage(kind)
            onOpenFollowPage(kind, profile)
        } label: {
            HStack(spacing: 8) {
                Text(FeedFormatting.compactCount(value))
                    .font(.system(size: TVDesign.secondarySize, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(kind.title)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 20)
            .frame(alignment: .center)
            .frame(minHeight: 64)
        }
        .buttonStyle(TVProfileMetricStyle())
        .focused($focused, equals: .followPage(kind))
        .onMoveCommand { direction in
            if direction == .down {
                DispatchQueue.main.async {
                    focused = .libraryTab(selectedLibraryKind)
                }
            }
        }
        .accessibilityLabel("\(kind.title) \(value)")
        .accessibilityHint("查看\(kind.title)列表")
        .accessibilityIdentifier("profile.\(kind.rawValue).open")
    }

    private func profileStaticMetric(
        title: String,
        value: Int,
        identifier: String
    ) -> some View {
        HStack(spacing: 8) {
            Text(FeedFormatting.compactCount(value))
                .font(.system(size: TVDesign.secondarySize, weight: .bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Text(title)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 20)
        .frame(alignment: .center)
        .frame(minHeight: 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value)")
        .accessibilityIdentifier(identifier)
    }

    private var logoutButton: some View {
        Button(role: .destructive) {
            confirmLogout = true
        } label: {
            Label(
                "退出登录",
                systemImage: "rectangle.portrait.and.arrow.right"
            )
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .padding(.horizontal, 22)
            .frame(minHeight: 64)
        }
        .buttonStyle(TVProfileLogoutStyle())
        .focused($focused, equals: .logout)
        .onMoveCommand { direction in
            if direction == .left {
                focused = .followPage(.followers)
            } else if direction == .down {
                focused = .libraryTab(selectedLibraryKind)
            }
        }
        .accessibilityHint("清除本机登录状态并继续匿名浏览")
        .accessibilityIdentifier("profile.logout")
    }

    private var profileSubtitle: String {
        guard model.isLoggedIn else {
            return "点击登录抖音"
        }
        guard let profile = model.accountProfile else {
            return "正在从网络更新账号资料"
        }
        return profile.signature.isEmpty ? "抖音账号" : profile.signature
    }

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("内容库")
                .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))
                .accessibilityIdentifier("profile.library.title")
            libraryTabBar
            libraryShelf(selectedLibraryKind)
        }
    }

    private var libraryTabBar: some View {
        HStack(spacing: TVDesign.controlSpacing) {
            ForEach(DouyinLibraryKind.allCases) { kind in
                Button {
                    selectedLibraryKind = kind
                } label: {
                    Text(kind.title)
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 58)
                        .contentShape(Capsule())
                }
                .buttonStyle(
                    TVProfileLibraryTabStyle(
                        isSelected: selectedLibraryKind == kind
                    )
                )
                .focused($focused, equals: .libraryTab(kind))
                .zIndex(
                    focused == .libraryTab(kind)
                        ? 1
                        : 0
                )
                .accessibilityAddTraits(
                    selectedLibraryKind == kind ? .isSelected : []
                )
                .accessibilityValue(
                    selectedLibraryKind == kind ? "已选择" : "未选择"
                )
                .accessibilityIdentifier(
                    "profile.library.tab.\(kind.rawValue)"
                )
                .onMoveCommand { direction in
                    if direction == .down,
                       kind == .collections,
                       model.isLoggedIn {
                        focused = .collectionTopics
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TVDesign.focusClearance * 2)
        .padding(.vertical, TVDesign.focusClearance + 4)
        .zIndex(2)
        .focusSection()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.library.tabs")
    }

    @ViewBuilder
    private func libraryShelf(_ kind: DouyinLibraryKind) -> some View {
        let items = model.libraryItems(for: kind)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text(kind.title)
                    .font(.system(size: TVDesign.itemTitleSize, weight: .bold))
                    .accessibilityIdentifier(
                        "profile.library.shelf.title.\(kind.rawValue)"
                    )
                Spacer()
                Text(libraryStatusText(kind, items: items))
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }

            if kind == .collections, model.isLoggedIn {
                Button {
                    onOpenCollections()
                } label: {
                    Label(
                        "音乐、合集与短剧",
                        systemImage: "rectangle.stack.fill"
                    )
                }
                .buttonStyle(TVProfileActionStyle())
                .focused($focused, equals: .collectionTopics)
                .accessibilityHint("查看收藏的音乐、合集与短剧")
                .accessibilityIdentifier("profile.collections.open")
            }

            if !model.isLoggedIn {
                Label("登录后显示\(kind.title)", systemImage: kind.symbol)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .frame(minHeight: 60)
                    .accessibilityHidden(true)
            } else if items.isEmpty, model.isLibraryLoading(kind) {
                HStack(spacing: 14) {
                    ProgressView().controlSize(.small)
                    Text("正在从网络加载\(kind.title)")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .frame(minHeight: 76)
            } else if items.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text(model.libraryError(for: kind) ?? "暂无\(kind.title)")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(2)
                    if model.libraryError(for: kind) != nil {
                        Button("重新加载") {
                            Task { await model.loadLibrary(kind, reset: true) }
                        }
                        .buttonStyle(TVProfileActionStyle())
                        .focused($focused, equals: .libraryAction(kind))
                        .accessibilityIdentifier("profile.library.retry.\(kind.rawValue)")
                    }
                }
            } else {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(
                            .fixed(TVProfileLibraryMetrics.cardWidth),
                            spacing: TVProfileLibraryMetrics.columnSpacing
                        ),
                        count: TVProfileLibraryMetrics.columnCount
                    ),
                    alignment: .leading,
                    spacing: 24
                ) {
                        ForEach(items) { item in
                            Button {
                                onOpenLibraryPlayback(
                                    item,
                                    kind
                                )
                            } label: {
                                libraryItemCard(item, kind: kind)
                            }
                            .buttonStyle(TVProfileCardStyle())
                            .focused($focused, equals: .libraryItem(kind, item.id))
                            .id("profile-library-\(item.id)")
                            .accessibilityLabel(
                                "\(item.desc.isEmpty ? kind.title : item.desc)，作者 \(item.author.name)"
                            )
                            .accessibilityHint("在当前播放器中播放")
                            .accessibilityIdentifier("profile.library.item.\(kind.rawValue)")
                        }

                        if model.libraryHasMore(kind) {
                            Button {
                                Task { await model.loadLibrary(kind) }
                            } label: {
                                VStack(spacing: 16) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 38, weight: .semibold))
                                    Text("加载更多")
                                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .aspectRatio(230.0 / 300.0, contentMode: .fit)
                                .background(
                                    Color.white.opacity(0.06),
                                    in: RoundedRectangle(
                                        cornerRadius: TVDesign.cardCornerRadius,
                                        style: .continuous
                                    )
                                )
                            }
                            .buttonStyle(TVProfileCardStyle())
                            .focused($focused, equals: .libraryLoadMore(kind))
                            .accessibilityIdentifier("profile.library.more.\(kind.rawValue)")
                        }
                    }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(
                    .horizontal,
                    20 + TVDesign.focusClearance
                )
                .padding(.vertical, 20)
                .focusSection()

                if let error = model.libraryError(for: kind) {
                    Text("网络更新失败，正在显示缓存：\(error)")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                } else if model.isLibraryLoading(kind) {
                    Text("正在从网络更新…")
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
            }
        }
    }

    private func libraryStatusText(
        _ kind: DouyinLibraryKind,
        items: [FeedItem]
    ) -> String {
        if !model.isLoggedIn {
            return "登录后同步"
        }
        if model.isLibraryLoading(kind) {
            return items.isEmpty ? "正在加载" : "正在更新"
        }
        if let error = model.libraryError(for: kind) {
            return items.isEmpty ? "网络错误" : "缓存 · \(error)"
        }
        return "\(items.count) 条"
    }

    private func libraryItemCard(
        _ item: FeedItem,
        kind: DouyinLibraryKind
    ) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                TVRemoteImage(url: item.coverURL) {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.12),
                            Color.black.opacity(0.74)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "play.rectangle.fill")
                            .font(.system(size: 40, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height
                )
                .clipped()

                LinearGradient(
                    colors: [
                        .clear,
                        .black.opacity(0.22),
                        .black.opacity(0.88)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 7) {
                    Text(item.desc.isEmpty ? kind.title : item.desc)
                        .font(
                            .system(
                                size: TVDesign.bodySize,
                                weight: .semibold
                            )
                        )
                        .lineLimit(2)
                        .accessibilityIdentifier(
                            "profile.library.card.title." +
                            "\(kind.rawValue).\(item.id)"
                        )
                    Text("@\(item.author.name)")
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .padding(16)
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TVDesign.cardCornerRadius,
                    style: .continuous
                )
            )
        }
        .frame(width: TVProfileLibraryMetrics.cardWidth)
        .aspectRatio(230.0 / 300.0, contentMode: .fit)
    }

    private func scheduleProfilePageFocus(_ target: ProfileFocus) {
        profileFocusTask?.cancel()
        if case let .followPage(kind) = target {
            defaultFollowPageKind = kind
            defaultCollectionFocus = false
        } else if target == .collectionTopics {
            defaultCollectionFocus = true
        }
        profileFocusTask = Task { @MainActor in
            for attempt in 0..<3 {
                try? await Task.sleep(
                    for: .milliseconds(attempt == 0 ? 80 : 120)
                )
                guard
                    !Task.isCancelled,
                    !isCovered,
                    model.activeRouteID == "route.root.profile",
                    attempt == 0 || focused == target
                else {
                    return
                }
                focused = nil
                await Task.yield()
                guard
                    !Task.isCancelled,
                    !isCovered,
                    model.activeRouteID == "route.root.profile"
                else {
                    return
                }
                focused = target
            }
        }
    }

    private var defaultFocus: ProfileFocus {
        if !model.isLoggedIn {
            return .login
        }
        if defaultCollectionFocus {
            return .collectionTopics
        }
        return .followPage(defaultFollowPageKind)
    }

    private func updateRootRouteFocus(_ target: ProfileFocus?) {
        guard
            let token = model.activeRouteToken,
            token.routeID == "route.root.profile"
        else {
            return
        }
        model.updateActiveRouteFocus(
            for: token,
            controlID: target.map(profileFocusIdentifier)
        )
    }

    private func profileFocusIdentifier(_ target: ProfileFocus) -> String {
        switch target {
        case .login:
            "login"
        case .followPage(let kind):
            "followPage.\(kind.rawValue)"
        case .collectionTopics:
            "collections"
        case .libraryTab(let kind):
            "library.tab.\(kind.rawValue)"
        case .libraryAction(let kind):
            "library.action.\(kind.rawValue)"
        case .libraryItem(let kind, let id):
            "library.item.\(kind.rawValue).\(id)"
        case .libraryLoadMore(let kind):
            "library.more.\(kind.rawValue)"
        case .logout:
            "logout"
        }
    }
}

private struct TVProfileHeaderStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileHeaderBody(configuration: configuration)
    }
}

private struct TVProfileHeaderBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .padding(12)
            .background(
                isFocused ? Color.white.opacity(0.08) : Color.clear,
                in: RoundedRectangle(
                    cornerRadius: TVDesign.innerControlCornerRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: TVDesign.innerControlCornerRadius,
                    style: .continuous
                )
                .stroke(
                    isFocused ? Color.white.opacity(0.9) : Color.clear,
                    lineWidth: 2
                )
            }
            .scaleEffect(isFocused ? 1.01 : 1, anchor: .leading)
            .shadow(
                color: isFocused ? .white.opacity(0.16) : .clear,
                radius: 12
            )
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .focusEffectDisabled()
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct TVProfileLibraryTabStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVProfileLibraryTabBody(
            configuration: configuration,
            isSelected: isSelected
        )
    }
}

private struct TVProfileLibraryTabBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(
                isFocused ? Color.black : Color.white
            )
            .background(
                isFocused
                    ? Color.white.opacity(0.94)
                    : Color.white.opacity(isSelected ? 0.13 : 0.001),
                in: Capsule()
            )
            .shadow(
                color: isFocused ? .white.opacity(0.16) : .clear,
                radius: 12
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVProfileLogoutStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileLogoutBody(configuration: configuration)
    }
}

private struct TVProfileLogoutBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                isFocused
                    ? Color.red.opacity(0.72)
                    : Color.white.opacity(0.075),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused
                        ? Color.white.opacity(0.92)
                        : Color.white.opacity(0.08),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(
                color: isFocused ? .black.opacity(0.4) : .clear,
                radius: 14,
                y: 6
            )
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVProfileActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileActionBody(configuration: configuration)
    }
}

private struct TVProfileActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .padding(.horizontal, 24)
            .frame(minHeight: 64)
            .background(
                isFocused ? Color.white.opacity(0.22) : Color.white.opacity(0.08),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.1),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.06 : 1)
            .tvFocusGlow(isFocused: isFocused, opacity: 0.2, radius: 12)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}

private enum TVProfileLibraryMetrics {
    static let columnCount = 6
    static let cardWidth: CGFloat = 272
    static let columnSpacing: CGFloat = 20
}

private struct TVProfileCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileCardBody(configuration: configuration)
    }
}

private struct TVProfileCardBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.03 : 1)
            .shadow(color: isFocused ? .white.opacity(0.25) : .clear, radius: 18)
            .focusEffectDisabled()
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}

private struct TVProfileMetricStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVProfileMetricBody(configuration: configuration)
    }
}

private struct TVProfileMetricBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                isFocused ? Color.white.opacity(0.94) : Color.clear,
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.clear,
                    lineWidth: isFocused ? 2 : 1
                )
            }
            .foregroundStyle(isFocused ? Color.black : Color.white)
            .scaleEffect(isFocused ? 1.035 : 1)
            .shadow(color: isFocused ? .white.opacity(0.18) : .clear, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
