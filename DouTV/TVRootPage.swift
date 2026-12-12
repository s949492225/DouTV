import DouTVCore
import SwiftUI

enum TVRootPageSection: Hashable {
    case following
    case recommended
    case live
    case search
    case messages
    case profile
    case settings
    case about

    var channel: FeedChannel? {
        switch self {
        case .following: .following
        case .recommended: .recommended
        case .live: .live
        case .search, .messages, .profile, .settings, .about: nil
        }
    }

    var routeKey: String {
        switch self {
        case .following: "following"
        case .recommended: "recommended"
        case .live: "live"
        case .search: "search"
        case .messages: "messages"
        case .profile: "profile"
        case .settings: "settings"
        case .about: "about"
        }
    }

    init?(uiStartValue: String?) {
        switch uiStartValue {
        case "following": self = .following
        case "recommended": self = .recommended
        case "live": self = .live
        case "search": self = .search
        case "messages": self = .messages
        case "profile": self = .profile
        case "settings": self = .settings
        case "about": self = .about
        default: return nil
        }
    }
}

struct TVRootPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var appRouter: TVAppRootRouter
    let isCovered: Bool
    @StateObject private var feedUIState = TVFeedUIState()
    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var rootFocusScope
    @State private var selection: TVRootPageSection = .recommended
    @State private var navigationVisible = false
    @State private var suppressNavigationReopen = false
    @State private var lastNavigationFocus: TVRootPageNavigationFocus?
    @State private var followMetricFocusRequest:
        TVFollowMetricFocusRequest?
    @State private var collectionTopicFocusRequest: UUID?
    @FocusState private var navigationFocus: TVRootPageNavigationFocus?

    private enum TVRootPageNavigationFocus: Hashable {
        case profile
        case section(TVRootPageSection)
        case settings
        case about
    }

    private let navigationItems = [
        TVRootPageNavigationItem(section: .following, title: "关注", symbol: "person.2.fill"),
        TVRootPageNavigationItem(section: .recommended, title: "推荐", symbol: "play.rectangle.on.rectangle"),
        TVRootPageNavigationItem(section: .live, title: "直播", symbol: "dot.radiowaves.left.and.right"),
        TVRootPageNavigationItem(section: .search, title: "搜索", symbol: "magnifyingglass"),
        TVRootPageNavigationItem(section: .messages, title: "消息", symbol: "bell.fill")
    ]

    init(
        model: FeedViewModel,
        appRouter: TVAppRootRouter,
        isCovered: Bool = false
    ) {
        self.model = model
        self.appRouter = appRouter
        self.isCovered = isCovered
        let environment = ProcessInfo.processInfo.environment
        _selection = State(
            initialValue: TVRootPageSection(
                uiStartValue: environment["DOUTV_UI_START_SECTION"]
            ) ?? .recommended
        )
    }

    var body: some View {
        ZStack {
            rootContent
                .id(rootContentTransitionID)
                .transition(rootPageTransition)
                .ignoresSafeArea(.container, edges: .horizontal)
                .disabled(
                    navigationVisible || isCovered
                )
                .allowsHitTesting(
                    !navigationVisible && !isCovered
                )
                .accessibilityHidden(
                    navigationVisible || isCovered
                )
                .accessibilityElement(
                    children: isCovered ? .ignore : .contain
                )

            if navigationVisible, !isCovered {
                navigationOverlay
                    .transition(navigationTransition)
                    .zIndex(20)
            }

        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: rootContentTransitionID
        )
        .focusScope(rootFocusScope)
        .onChange(of: model.authorPlaybackContext) { previous, current in
            guard previous != nil, current == nil else { return }
            appRouter.noteMenuDismissal()
            guard previous?.launchContext?.opensAuthorPanel != true else {
                return
            }
            guard !feedUIState.showAuthor else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                resetFocus(in: rootFocusScope)
            }
        }
        .task {
            activateRootFocusRoute(selection)
            if selection != .recommended {
                model.setFeedPresentationActive(false)
                model.pauseForInactivity()
            }
            await model.start()
            switch selection {
            case .following, .recommended, .live:
                if let channel = selection.channel {
                    model.selectChannel(channel)
                }
            case .search, .messages, .profile, .settings, .about:
                break
            }
        }
        .onChange(of: selection) { _, section in
            activateRootFocusRoute(section)
            switch section {
            case .following, .recommended:
                if let channel = section.channel {
                    model.selectChannel(channel)
                }
                model.setFeedPresentationActive(true)
            case .live:
                model.setFeedPresentationActive(false)
                model.selectChannel(.live)
            case .search, .messages, .profile, .settings, .about:
                model.setFeedPresentationActive(false)
                model.pauseForInactivity()
            }
        }
        .onChange(
            of: model.routeFocusStack.activeNode?.lastFocusedControlID
        ) { _, controlID in
            guard
                let controlID
            else {
                return
            }
            _ = appRouter.updateFocus(
                for: appRouter.baseRouteToken,
                controlID: controlID
            )
        }
    }

    private func activateRootFocusRoute(_ section: TVRootPageSection) {
        model.resetFocusRoute(
            to: "route.root.\(section.routeKey)",
            focusScopeID: "root.\(section.routeKey).focus"
        )
        _ = appRouter.updateFocus(
            for: appRouter.baseRouteToken,
            controlID: "section.\(section.routeKey)"
        )
    }

    private var rootContentTransitionID: String {
        switch selection {
        case .following, .recommended:
            "feed"
        case .live, .search, .messages, .profile, .settings, .about:
            selection.routeKey
        }
    }

    private var rootPageTransition: AnyTransition {
        reduceMotion ? .identity : .opacity
    }

    private var navigationTransition: AnyTransition {
        guard !reduceMotion else { return .identity }
        let insertion = AnyTransition.opacity
            .combined(with: .offset(x: -36, y: 0))
            .combined(
                with: .scale(
                    scale: 0.985,
                    anchor: UnitPoint(x: 0, y: 0.5)
                )
            )
        let removal = AnyTransition.opacity
            .combined(with: .offset(x: -18, y: 0))
        return .asymmetric(insertion: insertion, removal: removal)
    }

    private var rootContent: some View {
        ZStack {
            sectionContent
                .opacity(appRouter.hasPageRoutes ? 0 : 1)
                .accessibilityElement(
                    children: appRouter.hasPageRoutes
                        ? .ignore
                        : .contain
                )
                .disabled(appRouter.hasPageRoutes)
                .accessibilityHidden(appRouter.hasPageRoutes)

            if let route = appRouter.followPageRoute {
                followPage(route)
                    .transition(reduceMotion ? .identity : .opacity)
                    .zIndex(5)
            } else if appRouter.containsRootPage(
                routeID: "route.collections.page"
            ) {
                collectionsPage
                    .transition(reduceMotion ? .identity : .opacity)
                    .zIndex(5)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: baseRootPageAnimationKey
        )
    }

    private var baseRootPageAnimationKey: String? {
        if let followPage = appRouter.followPageRoute {
            return "follow:\(followPage.id.uuidString)"
        }
        if let collectionsToken {
            return "collections:\(collectionsToken.instanceID.uuidString)"
        }
        return nil
    }

    private var collectionsToken: TVRouteFocusToken? {
        appRouter.focusStack.nodes.first {
            $0.routeID == "route.collections.page"
        }?.token
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch selection {
        case .following:
            TVFeedPage(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                navigationVisible: navigationVisible,
                onShowNavigation: showNavigation,
                onOpenRecommendations: { select(.recommended) },
                uiState: feedUIState
            )
        case .recommended:
            TVFeedPage(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                navigationVisible: navigationVisible,
                onShowNavigation: showNavigation,
                onOpenRecommendations: { select(.recommended) },
                uiState: feedUIState
            )
        case .live:
            TVLiveBrowserPage(
                model: model,
                appRouter: appRouter,
                onShowNavigation: showNavigation
            )
        case .search:
            TVSearchPage(
                model: model,
                appRouter: appRouter,
                onDismiss: { select(.recommended) },
                onShowNavigation: showNavigation
            )
        case .messages:
            TVMessagesPage(
                model: model,
                onShowNavigation: showNavigation,
                onOpenCurrentVideo: { select(.recommended) }
            )
        case .profile:
            TVProfilePage(
                model: model,
                onShowNavigation: showNavigation,
                onOpenLibraryPlayback: openLibraryPlayback,
                onOpenCollections: openCollections,
                onOpenFollowPage: openFollowPage,
                isCovered: appRouter.hasPageRoutes,
                followMetricFocusRequest: followMetricFocusRequest,
                collectionFocusRequest: collectionTopicFocusRequest
            )
        case .settings:
            TVSettingsPage(
                model: model,
                onShowNavigation: showNavigation
            )
        case .about:
            TVAboutPage(onShowNavigation: showNavigation)
        }
    }

    private func followPage(
        _ route: TVFollowPageRoute
    ) -> some View {
        TVFollowListPage(
            model: model,
            profile: route.profile,
            kind: route.kind,
            isCovered:
                isCovered
                || !appRouter.isActive(
                    instanceID: route.instanceID
                ),
            routeInstanceID: route.instanceID,
            isRouteActive: appRouter.isActive(instanceID:),
            activeRouteToken: appRouter.activeToken(for:),
            updateRouteFocus: appRouter.updateFocus(for:controlID:),
            canRemoveFollowers: route.kind == .followers,
            onAccountScopeChanged: closeFollowPageForAccountChange,
            onOpenUser: { user, returnState in
                openFollowAuthorPlaybackPage(
                    user,
                    returnState: returnState
                )
            }
        )
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .id(route.id)
        .ignoresSafeArea()
        .onExitCommand(perform: closeFollowPage)
    }

    private var collectionsPage: some View {
        TVCollectionsPage(
            model: model,
            isCovered:
                isCovered
                || appRouter.activeRouteID != "route.collections.page",
            onClose: closeCollections,
            onAccountScopeChanged: closeCollectionsForAccountChange,
            onFocusChanged: { controlID in
                guard let collectionsToken else { return }
                _ = appRouter.updateFocus(
                    for: collectionsToken,
                    controlID: controlID
                )
            },
            onPlay: openCollectionsPlayback
        )
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .id(collectionsToken?.instanceID)
        .ignoresSafeArea()
    }

    private func openFollowPage(
        _ kind: FeedRelationKind,
        _ profile: FeedUserProfile
    ) {
        guard selection == .profile else { return }
        guard appRouter.pushFollowPage(
            kind: kind,
            profile: profile
        ) != nil else { return }
        followMetricFocusRequest = nil
    }

    private func openCollections() {
        guard appRouter.pushRootPage(
            routeID: "route.collections.page",
            focusScopeID: "collections.focus",
            initialFocusControlID: "tab"
        ) != nil else {
            return
        }
        collectionTopicFocusRequest = nil
    }

    private func closeCollections() {
        guard
            !appRouter.isMenuInteractionGuarded,
            appRouter.activeRouteID == "route.collections.page",
            let token = appRouter.activeToken,
            appRouter.popRootPage(matching: token.instanceID)
        else {
            return
        }
        collectionTopicFocusRequest = UUID()
    }

    private func closeCollectionsForAccountChange() {
        guard
            appRouter.activeRouteID == "route.collections.page",
            let token = appRouter.activeToken,
            appRouter.popRootPage(matching: token.instanceID)
        else {
            return
        }
        collectionTopicFocusRequest = UUID()
    }

    private func openCollectionsPlayback(
        kind: DouyinCollectionKind,
        topicID: String,
        items: [FeedItem],
        startID: String
    ) {
        let source = QueuePlaybackSource.collection(
            kind: kind,
            topicID: topicID
        )
        guard
            appRouter.activeRouteID == "route.collections.page",
            let token = appRouter.pushRootPage(
                routeID: source.routeID,
                focusScopeID: source.focusScopeID,
                initialFocusControlID: "video",
                allowNested: true
            )
        else {
            return
        }
        guard model.beginCollectionPlayback(
            items,
            startID: startID,
            kind: kind,
            topicID: topicID,
            externalRouteToken: token
        ) else {
            _ = appRouter.popRootPage(matching: token.instanceID)
            return
        }
    }

    private func closeFollowPage() {
        guard
            !appRouter.isMenuInteractionGuarded,
            let route = appRouter.followPageRoute,
            appRouter.popFollowPage()
        else {
            return
        }
        followMetricFocusRequest = TVFollowMetricFocusRequest(
            kind: route.kind,
            generation: UUID()
        )
    }

    private func closeFollowPageForAccountChange() {
        guard
            let route = appRouter.followPageRoute,
            appRouter.popFollowPage()
        else {
            return
        }
        followMetricFocusRequest = TVFollowMetricFocusRequest(
            kind: route.kind,
            generation: UUID()
        )
    }

    private func openFollowAuthorPlaybackPage(
        _ user: FeedRelationUser,
        returnState: FeedRelationListReturnState
    ) {
        guard let routeToken = appRouter.pushAuthorPlaybackPage(
            authorID: user.id
        ) else {
            return
        }
        guard model.beginAuthorPlaybackFromFollowPage(
            user,
            returnState: returnState,
            externalRouteToken: routeToken
        ) != nil else {
            _ = appRouter.popAuthorPlaybackPage()
            return
        }
    }

    private func openLibraryPlayback(
        _ item: FeedItem,
        kind: DouyinLibraryKind
    ) {
        guard let routeToken = appRouter.pushRootPage(
            routeID: "route.library.playback.page.\(kind.rawValue)",
            focusScopeID: "library.playback.page.focus",
            initialFocusControlID: "video"
        ) else {
            return
        }
        guard model.beginLibraryPlayback(
            item,
            kind: kind,
            externalRouteToken: routeToken
        ) else {
            _ = appRouter.popRootPage(
                matching: routeToken.instanceID
            )
            return
        }
    }

    private var navigationOverlay: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.06)
                .ignoresSafeArea()

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    profileNavigationButton

                    Color.clear.frame(height: 24)

                    VStack(spacing: 10) {
                        ForEach(navigationItems) { item in
                            sidebarNavigationButton(item)
                        }
                    }

                    Color.clear.frame(height: 24)

                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 1)
                        .accessibilityHidden(true)

                    Color.clear.frame(height: 18)

                    Text("工具")
                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                        .foregroundStyle(TVDesign.secondaryText)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("doutv.sidebar.tools")

                    Color.clear.frame(height: 8)

                    settingsNavigationButton

                    Color.clear.frame(height: 10)

                    aboutNavigationButton

                    Spacer(minLength: 44)
                }
                .padding(
                    .horizontal,
                    18 + TVDesign.focusClearance
                )
                .padding(.top, 28)
                .padding(.bottom, 24)
                .frame(width: TVDesign.sidebarWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
                .overlay {
                    TVDesign.floatingPageShape
                        .stroke(Color.clear, lineWidth: 0)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("主导航")
                        .accessibilityIdentifier("doutv.sidebar.panel")
                }
                .focusSection()
                .defaultFocus($navigationFocus, navigationFocusTarget(for: selection))
                .onChange(of: navigationFocus) { _, target in
                    if let target {
                        lastNavigationFocus = target
                    }
                }
                .onExitCommand(perform: closeNavigation)
                .padding(TVDesign.sidebarScreenInset)

                Spacer()
            }
            .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.sidebar")
    }

    private func sidebarNavigationButton(_ item: TVRootPageNavigationItem) -> some View {
        Button {
            select(item.section)
        } label: {
            HStack(spacing: 16) {
                sidebarIcon(item.symbol)
                Text(item.title)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                Spacer(minLength: 0)
            }
            .frame(
                maxWidth: .infinity,
                minHeight: TVDesign.sidebarRowHeight,
                alignment: .leading
            )
        }
        .buttonStyle(TVSidebarButtonStyle(isSelected: selection == item.section))
        .focusEffectDisabled()
        .focused($navigationFocus, equals: .section(item.section))
        .accessibilityIdentifier("doutv.navigation.\(item.title)")
    }

    private var profileNavigationButton: some View {
        Button {
            select(.profile)
        } label: {
            HStack(spacing: 14) {
                TVRemoteImage(
                    url: accountAvatarURL,
                    loadedAccessibilityIdentifier: "doutv.sidebar.profile.avatar.image"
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
                        Text(accountInitial)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.78))
                            .accessibilityIdentifier("doutv.sidebar.profile.avatar.initial")
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(Circle())

                Text(accountTitle)
                    .font(
                        .system(
                            size: TVDesign.secondarySize,
                            weight: .semibold
                        )
                    )
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("doutv.sidebar.profile.name")

                Spacer(minLength: 0)
            }
            .frame(alignment: .center)
            .frame(
                maxWidth: .infinity,
                minHeight: TVDesign.sidebarProfileHeight,
                alignment: .leading
            )
        }
        .buttonStyle(TVSidebarButtonStyle(isSelected: selection == .profile))
        .focusEffectDisabled()
        .focused($navigationFocus, equals: .profile)
        .accessibilityLabel(
            model.isLoggedIn ? "\(accountTitle)，已登录" : "登录抖音，未登录"
        )
        .accessibilityIdentifier("doutv.sidebar.profile")
    }

    private var accountTitle: String {
        if !model.isLoggedIn {
            return "登录抖音"
        }
        if let name = model.accountProfile?.name, !name.isEmpty {
            return name
        }
        return "我的抖音"
    }

    private var accountInitial: String {
        guard model.isLoggedIn else { return "人" }
        guard let first = model.accountProfile?.name.first else { return "我" }
        return String(first)
    }

    private var accountAvatarURL: URL? {
        guard
            let raw = model.accountProfile?.avatar,
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return url
    }

    private var settingsNavigationButton: some View {
        Button {
            select(.settings)
        } label: {
            HStack(spacing: 16) {
                sidebarIcon("gearshape.fill")
                Text("设置")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                Spacer(minLength: 0)
            }
            .frame(
                maxWidth: .infinity,
                minHeight: TVDesign.sidebarRowHeight,
                alignment: .leading
            )
        }
        .buttonStyle(
            TVSidebarButtonStyle(isSelected: selection == .settings)
        )
        .focusEffectDisabled()
        .focused($navigationFocus, equals: .settings)
        .accessibilityHint("打开播放与观看设置")
        .accessibilityIdentifier("doutv.sidebar.settings")
    }

    private var aboutNavigationButton: some View {
        Button {
            select(.about)
        } label: {
            HStack(spacing: 16) {
                sidebarIcon("info.circle.fill")
                Text("关于")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                Spacer(minLength: 0)
            }
            .frame(
                maxWidth: .infinity,
                minHeight: TVDesign.sidebarRowHeight,
                alignment: .leading
            )
        }
        .buttonStyle(
            TVSidebarButtonStyle(isSelected: selection == .about)
        )
        .focusEffectDisabled()
        .focused($navigationFocus, equals: .about)
        .accessibilityHint("查看版本与项目说明")
        .accessibilityIdentifier("doutv.sidebar.about")
    }

    private func sidebarIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(
                width: TVDesign.sidebarIconSize,
                height: TVDesign.sidebarIconSize
            )
            .background(Color.black.opacity(0.58), in: Circle())
            .overlay {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
    }

    private func showNavigation() {
        guard
            !isCovered,
            !navigationVisible,
            !appRouter.hasPageRoutes,
            !appRouter.isMenuInteractionGuarded,
            !suppressNavigationReopen
        else {
            return
        }
        // The sidebar is a higher presentation layer. Playback chrome must
        // disappear before focus moves instead of remaining behind the panel.
        model.dismissControls()
        withAnimation(.easeOut(duration: 0.24)) {
            navigationVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(110))
            navigationFocus = lastNavigationFocus ?? navigationFocusTarget(for: selection)
            resetFocus(in: rootFocusScope)
        }
    }

    private func navigationFocusTarget(for section: TVRootPageSection) -> TVRootPageNavigationFocus {
        switch section {
        case .profile:
            .profile
        case .settings:
            .settings
        case .about:
            .about
        default:
            .section(section)
        }
    }

    private func closeNavigation() {
        suppressNavigationReopen = true
        navigationFocus = nil
        withAnimation(.easeInOut(duration: 0.18)) {
            navigationVisible = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            guard !navigationVisible else { return }
            resetFocus(in: rootFocusScope)
            try? await Task.sleep(for: .milliseconds(270))
            suppressNavigationReopen = false
        }
    }

    private func select(_ section: TVRootPageSection) {
        let shouldRefreshRecommendation =
            selection == .recommended && section == .recommended
        if section == .live {
            // Update the playback owner before SwiftUI swaps the root branch.
            // This makes the leaving feed hide danmaku in the same transaction
            // instead of retaining the previous overlay for one frame.
            model.setFeedPresentationActive(false)
            model.selectChannel(.live)
        }
        selection = section
        closeNavigation()
        if shouldRefreshRecommendation {
            Task { await model.refresh() }
        }
    }
}

private struct TVRootPageNavigationItem: Identifiable {
    let section: TVRootPageSection
    let title: String
    let symbol: String

    var id: TVRootPageSection { section }
}

private struct TVSidebarButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVSidebarButtonBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct TVSidebarButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white.opacity(isSelected ? 0.95 : 0.72))
            .padding(.horizontal, 16)
            .frame(minHeight: TVDesign.sidebarRowHeight, alignment: .leading)
            .background(
                isFocused
                    ? Color.white.opacity(0.94)
                    : Color.white.opacity(isSelected ? 0.11 : 0.001),
                in: Capsule()
            )
            .scaleEffect(isFocused ? 1.02 : 1)
            .shadow(color: isFocused ? .white.opacity(0.22) : .clear, radius: 14)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}
