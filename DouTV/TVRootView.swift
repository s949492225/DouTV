import DouTVCore
import SwiftUI

enum TVRootSection: Hashable {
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

struct TVRootView: View {
    @ObservedObject var model: FeedViewModel
    let isCovered: Bool
    @StateObject private var feedUIState = TVFeedUIState()
    @Environment(\.resetFocus) private var resetFocus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var rootFocusScope
    @State private var selection: TVRootSection = .recommended
    @State private var navigationVisible = false
    @State private var suppressNavigationReopen = false
    @State private var lastNavigationFocus: TVNavigationFocus?
    @FocusState private var navigationFocus: TVNavigationFocus?

    private enum TVNavigationFocus: Hashable {
        case profile
        case section(TVRootSection)
        case settings
        case about
    }

    private let navigationItems = [
        TVNavigationItem(section: .following, title: "关注", symbol: "person.2.fill"),
        TVNavigationItem(section: .recommended, title: "推荐", symbol: "play.rectangle.on.rectangle"),
        TVNavigationItem(section: .live, title: "直播", symbol: "dot.radiowaves.left.and.right"),
        TVNavigationItem(section: .search, title: "搜索", symbol: "magnifyingglass"),
        TVNavigationItem(section: .messages, title: "消息", symbol: "bell.fill")
    ]

    init(
        model: FeedViewModel,
        isCovered: Bool = false
    ) {
        self.model = model
        self.isCovered = isCovered
        let environment = ProcessInfo.processInfo.environment
        _selection = State(
            initialValue: TVRootSection(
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
            model.setFeedPresentationActive(
                section == .following || section == .recommended
            )
            switch section {
            case .following, .recommended:
                if let channel = section.channel {
                    model.selectChannel(channel)
                }
            case .live:
                model.selectChannel(.live)
            case .search, .messages, .profile, .settings, .about:
                model.pauseForInactivity()
            }
        }
    }

    private func activateRootFocusRoute(_ section: TVRootSection) {
        model.resetFocusRoute(
            to: "route.root.\(section.routeKey)",
            focusScopeID: "root.\(section.routeKey).focus"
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

    @ViewBuilder
    private var rootContent: some View {
        switch selection {
        case .following:
            TVFeedScreen(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                navigationVisible: navigationVisible,
                onShowNavigation: showNavigation,
                onOpenRecommendations: { select(.recommended) },
                uiState: feedUIState
            )
        case .recommended:
            TVFeedScreen(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                navigationVisible: navigationVisible,
                onShowNavigation: showNavigation,
                onOpenRecommendations: { select(.recommended) },
                uiState: feedUIState
            )
        case .live:
            TVLiveBrowserScreen(model: model, onShowNavigation: showNavigation)
        case .search:
            TVSearchScreen(
                model: model,
                onDismiss: { select(.recommended) },
                onShowNavigation: showNavigation
            )
        case .messages:
            TVMessagesScreen(
                model: model,
                onShowNavigation: showNavigation,
                onOpenCurrentVideo: { select(.recommended) }
            )
        case .profile:
            TVProfileScreen(
                model: model,
                onShowNavigation: showNavigation,
                onOpenCurrentVideo: { select(.recommended) }
            )
        case .settings:
            TVSettingsScreen(
                model: model,
                onShowNavigation: showNavigation
            )
        case .about:
            TVAboutScreen(onShowNavigation: showNavigation)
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
                .transition(.move(edge: .leading).combined(with: .opacity))
                .padding(TVDesign.sidebarScreenInset)

                Spacer()
            }
            .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.sidebar")
    }

    private func sidebarNavigationButton(_ item: TVNavigationItem) -> some View {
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
            !suppressNavigationReopen
        else {
            return
        }
        // The sidebar is a higher presentation layer. Playback chrome must
        // disappear before focus moves instead of remaining behind the panel.
        model.dismissControls()
        withAnimation(.easeInOut(duration: 0.2)) {
            navigationVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            navigationFocus = lastNavigationFocus ?? navigationFocusTarget(for: selection)
            resetFocus(in: rootFocusScope)
        }
    }

    private func navigationFocusTarget(for section: TVRootSection) -> TVNavigationFocus {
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
        withAnimation(.easeInOut(duration: 0.2)) {
            navigationVisible = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            suppressNavigationReopen = false
            resetFocus(in: rootFocusScope)
        }
    }

    private func select(_ section: TVRootSection) {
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

private struct TVNavigationItem: Identifiable {
    let section: TVRootSection
    let title: String
    let symbol: String

    var id: TVRootSection { section }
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
