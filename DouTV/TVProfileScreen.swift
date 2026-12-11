import DouTVCore
import SwiftUI

enum TVProfileSubroute: Equatable {
    case root
    case relations(FeedRelationKind)
    case authorPlayback(String)
}

@MainActor
final class TVProfileRouteController: ObservableObject {
    @Published private(set) var current: TVProfileSubroute = .root
    @Published private(set) var focusStack = TVRouteFocusStack()
    let pageInstanceID = UUID()

    init() {
        _ = focusStack.reset(
            to: "profile.subroute.root",
            focusScopeID: "profile.root.focus"
        )
    }

    var activeToken: TVRouteFocusToken? {
        focusStack.activeToken
    }

    var activeInstanceID: UUID? {
        focusStack.activeNode?.instanceID
    }

    @discardableResult
    func pushRelations(
        _ kind: FeedRelationKind
    ) -> TVRouteFocusToken {
        let token = focusStack.push(
            routeID: "profile.subroute.relations.\(kind.rawValue)",
            focusScopeID: "profile.relations.\(kind.rawValue).focus"
        )
        current = .relations(kind)
        return token
    }

    @discardableResult
    func pushAuthorPlayback(
        authorID: String
    ) -> TVRouteFocusToken {
        let token = focusStack.push(
            routeID: "profile.subroute.author.\(authorID)",
            focusScopeID: "profile.author.playback.focus",
            initialFocusControlID: "author.panel.loading"
        )
        current = .authorPlayback(authorID)
        return token
    }

    @discardableResult
    func pop(
        matching token: TVRouteFocusToken
    ) -> TVRouteFocusPopResult? {
        let active = activeToken(for: token.instanceID) ?? token
        guard let result = focusStack.pop(matching: active) else {
            return nil
        }
        current = subroute(for: focusStack.activeNode?.routeID)
        return result
    }

    func isActive(_ token: TVRouteFocusToken) -> Bool {
        focusStack.isActive(token)
    }

    func isActive(instanceID: UUID) -> Bool {
        activeInstanceID == instanceID
    }

    func activeToken(for instanceID: UUID) -> TVRouteFocusToken? {
        guard activeInstanceID == instanceID else { return nil }
        return focusStack.activeToken
    }

    @discardableResult
    func updateFocus(
        for token: TVRouteFocusToken,
        controlID: String?
    ) -> Bool {
        focusStack.updateFocus(for: token, controlID: controlID)
    }

    private func subroute(for routeID: String?) -> TVProfileSubroute {
        guard let routeID else { return .root }
        if routeID.hasPrefix("profile.subroute.author.") {
            return .authorPlayback(
                String(routeID.dropFirst(
                    "profile.subroute.author.".count
                ))
            )
        }
        if routeID == "profile.subroute.relations.following" {
            return .relations(.following)
        }
        if routeID == "profile.subroute.relations.followers" {
            return .relations(.followers)
        }
        return .root
    }
}

struct TVProfileScreen: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onShowNavigation: () -> Void
    let onOpenCurrentVideo: () -> Void
    @StateObject private var routeController = TVProfileRouteController()
    @State private var showLogin = false
    @State private var confirmLogout = false
    @State private var showCollections = false
    @State private var relationTarget: RelationTarget?
    @State private var selectedLibraryKind: DouyinLibraryKind = .posts
    @State private var navigationReopenBlockedUntil: TimeInterval = 0
    @State private var authorPlaybackMenuDispatch = 0
    @State private var libraryFocusArmed = false
    @State private var pendingLibraryReturn:
        (kind: DouyinLibraryKind, itemID: String)?
    @Namespace private var authorPlaybackFocusScope
    @FocusState private var focused: ProfileFocus?

    private enum ProfileFocus: Hashable {
        case login
        case relation(FeedRelationKind)
        case collectionTopics
        case libraryTab(DouyinLibraryKind)
        case libraryAction(DouyinLibraryKind)
        case libraryItem(DouyinLibraryKind, String)
        case libraryLoadMore(DouyinLibraryKind)
        case logout
    }

    private struct RelationTarget: Identifiable {
        let id = UUID()
        let kind: FeedRelationKind
        let profile: FeedUserProfile
        let routeToken: TVRouteFocusToken
    }

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            if routeController.current == .root {
                TVPageGlassScaffold(
                    accessibilityIdentifier: "doutv.profile.page.surface",
                    style: .plain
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
                            .onChange(
                                of: pendingLibraryReturn?.itemID
                            ) { _, itemID in
                                guard
                                    itemID != nil,
                                    let pending = pendingLibraryReturn
                                else {
                                    return
                                }
                                selectedLibraryKind = pending.kind
                                Task { @MainActor in
                                    try? await Task.sleep(
                                        for: .milliseconds(60)
                                    )
                                    let scrollID =
                                        "profile-library-\(pending.itemID)"
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        scrollProxy.scrollTo(
                                            scrollID,
                                            anchor: .center
                                        )
                                    }
                                    try? await Task.sleep(
                                        for: .milliseconds(120)
                                    )
                                    guard routeController.current == .root else {
                                        pendingLibraryReturn = nil
                                        return
                                    }
                                    focused = .libraryItem(
                                        pending.kind,
                                        pending.itemID
                                    )
                                    pendingLibraryReturn = nil
                                }
                            }
                        }
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .topLeading
                    )
                }
                .disabled(profileOverlayVisible)
                .accessibilityHidden(profileOverlayVisible)
            }

            if showCollections {
                floatingPage(
                    width: TVDesign.collectionsPageWidth,
                    height: TVDesign.collectionsPageHeight
                ) {
                    TVCollectionsPanel(
                        model: model,
                        onClose: closeCollections,
                        onPlay: openCollectionPlayback
                    )
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(19)
            }

            relationOverlayLayer
            authorPlaybackOverlayLayer
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: routeController.current
        )
        .preferredColorScheme(.dark)
        .disabled(model.libraryPlaybackContext != nil)
        .allowsHitTesting(model.libraryPlaybackContext == nil)
        .accessibilityHidden(model.libraryPlaybackContext != nil)
        .defaultFocus($focused, defaultFocus)
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            Task {
                await model.reloadAfterLoginIfNeeded()
                await model.loadAccountProfile()
                guard model.isLoggedIn,
                      routeController.current == .root else {
                    return
                }
                focused = .relation(.following)
                try? await Task.sleep(for: .milliseconds(180))
                guard focused == .relation(.following) else { return }
                libraryFocusArmed = true
            }
        }) {
            TVLoginView(model: model, login: model.login)
        }
        .task(id: model.isLoggedIn) {
            if model.isLoggedIn {
                await model.loadAccountProfile()
                guard routeController.current == .root else { return }
                if focused == nil || focused == .login {
                    focused = .relation(.following)
                }
                try? await Task.sleep(for: .milliseconds(180))
                guard routeController.current == .root else { return }
                focused = .relation(.following)
                libraryFocusArmed = true
            } else {
                libraryFocusArmed = false
            }
        }
        .onChange(of: focused) { _, target in
            updateRootRouteFocus(target)
            guard case let .libraryTab(kind) = target else {
                return
            }
            guard libraryFocusArmed else { return }
            selectedLibraryKind = kind
            guard model.isLoggedIn else { return }
            Task { await model.loadLibrary(kind) }
        }
        .onChange(of: model.libraryPlaybackContext) {
            previous,
            current in
            guard
                previous != nil,
                current == nil,
                routeController.current == .root
            else {
                return
            }
            pendingLibraryReturn = previous.map {
                ($0.kind, $0.sourceItemID)
            }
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
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Profile route state")
                .accessibilityValue(profileRouteStateValue)
                .accessibilityIdentifier("doutv.profile.route.state")
        }
        #endif
    }

    #if DEBUG
    private var profileRouteStateValue: String {
        let active = routeController.focusStack.activeNode
        return [
            "page:\(routeController.pageInstanceID.uuidString)",
            "subroute:\(profileSubrouteValue(routeController.current))",
            "activeInstance:\(active?.instanceID.uuidString ?? "none")",
            "last:\(active?.lastFocusedControlID ?? "none")",
            "depth:\(routeController.focusStack.nodes.count)",
            "generation:\(routeController.focusStack.generation)",
            "queue:\(model.authorPlaybackQueueInstanceID?.uuidString ?? "none")",
            "libraryLoads:" + DouyinLibraryKind.allCases.map {
                "\($0.rawValue):\(model.libraryLoadCounts[$0] ?? 0)"
            }.joined(separator: ",")
        ].joined(separator: ",")
    }

    private func profileSubrouteValue(
        _ route: TVProfileSubroute
    ) -> String {
        switch route {
        case .root:
            "root"
        case .relations(let kind):
            "relations.\(kind.rawValue)"
        case .authorPlayback(let authorID):
            "author.\(authorID)"
        }
    }
    #endif

    private var profileOverlayVisible: Bool {
        showCollections
            || routeController.current != .root
            || model.libraryPlaybackContext != nil
    }

    private func handleMenuExit() {
        if case .authorPlayback = routeController.current {
            handleAuthorPlaybackMenu()
            return
        }
        if case .relations = routeController.current {
            closeRelations()
            return
        }
        if showCollections {
            closeCollections()
            return
        }
        guard ProcessInfo.processInfo.systemUptime >= navigationReopenBlockedUntil else {
            return
        }
        onShowNavigation()
    }

    private func blockNavigationReopen() {
        navigationReopenBlockedUntil = ProcessInfo.processInfo.systemUptime + 0.35
    }

    @ViewBuilder
    private var relationOverlayLayer: some View {
        if let target = relationTarget {
            floatingPage(
                width: TVDesign.relationsPageWidth,
                height: TVDesign.relationsPageHeight
            ) {
                TVRelationsPanel(
                    model: model,
                    profile: target.profile,
                    kind: target.kind,
                    isCovered: !routeController.isActive(
                        instanceID: target.routeToken.instanceID
                    ),
                    routeInstanceID: target.routeToken.instanceID,
                    isRouteActive: routeController.isActive(instanceID:),
                    activeRouteToken: routeController.activeToken(for:),
                    updateRouteFocus: routeController.updateFocus(for:controlID:),
                    canRemoveFollowers: target.kind == .followers,
                    onClose: closeRelations,
                    onOpenUser: openRelationUser
                )
            }
            .tvTrailingPanelEntrance()
            .transition(.identity)
            .zIndex(20)
        }
    }

    @ViewBuilder
    private var authorPlaybackOverlayLayer: some View {
        if case .authorPlayback(let authorID) = routeController.current,
           model.isProfileOwnedAuthorPlayback,
           model.authorPlaybackContext != nil {
            TVAuthorPlaybackScreen(
                model: model,
                uiState: model.authorPlaybackUIState,
                focusScope: authorPlaybackFocusScope,
                handlesMenuCommands: false,
                externalMenuCommand: authorPlaybackMenuDispatch,
                routeIsActive: {
                    routeController.current
                        == .authorPlayback(authorID)
                        && routeController.focusStack.activeNode?.routeID
                            .hasPrefix("profile.subroute.author.") == true
                },
                onRouteFocusChanged: { target in
                    guard let token = routeController.activeToken else {
                        return
                    }
                    routeController.updateFocus(
                        for: token,
                        controlID: target == .playback
                            ? "video"
                            : String(describing: target)
                    )
                },
                onAuthorPanelRouteFocusChanged: { controlID in
                    guard let token = routeController.activeToken else {
                        return
                    }
                    routeController.updateFocus(
                        for: token,
                        controlID: controlID
                    )
                },
                onClose: closeAuthorPlaybackSubroute
            )
            .transition(
                reduceMotion ? .identity : .opacity
            )
            .zIndex(30)
            .onExitCommand(perform: handleAuthorPlaybackMenu)
        }
    }

    private func handleAuthorPlaybackMenu() {
        guard case .authorPlayback = routeController.current else {
            return
        }
        if model.authorPlaybackUIState.showAuthor {
            authorPlaybackMenuDispatch &+= 1
            return
        }
        if model.current == nil {
            closeAuthorPlaybackSubroute()
            return
        }
        let lastControl = routeController.focusStack
            .activeNode?
            .lastFocusedControlID
        if model.authorPlaybackUIState.showComments
            || model.authorPlaybackUIState.showMore
            || model.authorPlaybackUIState.showLogin
            || model.progressVisible
            || lastControl != "video" {
            authorPlaybackMenuDispatch &+= 1
        } else {
            closeAuthorPlaybackSubroute()
        }
    }

    private func floatingPage<Content: View>(
        width: CGFloat,
        height: CGFloat,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        GeometryReader { proxy in
            ZStack {
                Color.clear
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                content()
                    .frame(
                        width: min(
                            width,
                            max(
                                0,
                                proxy.size.width
                                    - TVDesign.floatingPageInset * 2
                            )
                        ),
                        height: min(
                            height,
                            max(
                                0,
                                proxy.size.height
                                    - TVDesign.floatingPageInset * 2
                            )
                        )
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            updateRootRouteFocus(.relation(kind))
            focused = nil
            let routeToken = routeController.pushRelations(kind)
            relationTarget = RelationTarget(
                kind: kind,
                profile: profile,
                routeToken: routeToken
            )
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
        .focused($focused, equals: .relation(kind))
        .onMoveCommand { direction in
            if direction == .down {
                DispatchQueue.main.async {
                    focused = .libraryTab(selectedLibraryKind)
                }
            }
        }
        .accessibilityLabel("\(kind.title) \(value)")
        .accessibilityHint("查看\(kind.title)列表")
        .accessibilityIdentifier("profile.relations.\(kind.rawValue)")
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
                focused = .relation(.followers)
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
                    showCollections = true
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
                        repeating: GridItem(.flexible(), spacing: 20),
                        count: 6
                    ),
                    alignment: .leading,
                    spacing: 24
                ) {
                        ForEach(items) { item in
                            Button {
                                _ = model.beginLibraryPlayback(
                                    item,
                                    kind: kind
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
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geometry in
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
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.22), .black.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 7) {
                Text(item.desc.isEmpty ? kind.title : item.desc)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .lineLimit(2)
                Text("@\(item.author.name)")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .padding(16)
        }
        .aspectRatio(230.0 / 300.0, contentMode: .fit)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TVDesign.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private func closeRelations() {
        guard let target = relationTarget else { return }
        blockNavigationReopen()
        focused = nil
        routeController.pop(matching: target.routeToken)
        relationTarget = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard routeController.current == .root else {
                return
            }
            focused = .relation(target.kind)
        }
    }

    private func closeCollections() {
        blockNavigationReopen()
        withAnimation(.easeInOut(duration: 0.2)) {
            showCollections = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            focused = .collectionTopics
        }
    }

    private func openCollectionPlayback() {
        showCollections = false
        onOpenCurrentVideo()
    }

    private func openRelationUser(
        _ user: FeedRelationUser,
        _ returnState: FeedRelationListReturnState
    ) {
        blockNavigationReopen()
        authorPlaybackMenuDispatch = 0
        let routeToken = routeController.pushAuthorPlayback(
            authorID: user.id
        )
        Task {
            await model.openRelationAuthorPlayback(
                user,
                returnState: returnState,
                externalRouteToken: routeToken
            )
        }
    }

    private func closeAuthorPlaybackSubroute() {
        guard case .authorPlayback = routeController.current else {
            return
        }
        let token = routeController.activeToken
        model.endAuthorPlayback()
        if let token {
            routeController.pop(matching: token)
        }
        authorPlaybackMenuDispatch = 0
    }

    private var defaultFocus: ProfileFocus {
        if !model.isLoggedIn {
            return .login
        }
        return .relation(.following)
    }

    private func updateRootRouteFocus(_ target: ProfileFocus?) {
        guard
            let token = routeController.activeToken,
            token.routeID == "profile.subroute.root"
        else {
            return
        }
        routeController.updateFocus(
            for: token,
            controlID: target.map(profileFocusIdentifier)
        )
    }

    private func profileFocusIdentifier(_ target: ProfileFocus) -> String {
        switch target {
        case .login:
            "login"
        case .relation(let kind):
            "relation.\(kind.rawValue)"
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
