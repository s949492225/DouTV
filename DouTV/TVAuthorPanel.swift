import DouTVCore
import SwiftUI

fileprivate enum TVAuthorPanelRetainedFocus: Equatable {
    case follow
    case work(String)
    case retry
}

private func authorWorkAnchorID(_ workID: String) -> String {
    "author.work.\(workID)"
}

@MainActor
final class TVAuthorPanelCache: ObservableObject {
    private(set) var authorKey: String
    private(set) var accountScope: String
    private let authorIdentity: String
    var pager: AuthorWorksPager
    var profile: FeedUserProfile?
    var profileError: String?
    var followMessage: String?
    var errorMessage: String?
    var recentWorkID: String?
    var worksLoaded: Bool
    var profileLoaded = false
    var worksLoadCount = 0
    var profileLoadCount = 0
    var worksPrefetchTask: Task<Void, Never>?
    var profilePrefetchTask: Task<Void, Never>?
    var worksPrefetchGeneration = 0
    var profilePrefetchGeneration = 0
    var imagePrefetchTask: Task<Void, Never>?
    var imagePrefetchGeneration = 0
    var worksRetryAfter: Date?
    var profileRetryAfter: Date?
    var initialPlaybackLoading = false
    fileprivate var retainedFocus: TVAuthorPanelRetainedFocus?
    var retainedFocusCurrentWorkID: String?
    fileprivate var pendingAuthorPlaybackReturnFocus:
        TVAuthorPanelRetainedFocus?
    fileprivate var isPresented = false
    @Published private(set) var revision = 0

    init(
        item: FeedItem,
        initialWorks: [FeedItem] = [],
        initialCursor: String = "0",
        initialHasMore: Bool = false,
        profile: FeedUserProfile? = nil,
        accountScope: String = "default",
        initialWorksComplete: Bool? = nil
    ) {
        self.accountScope = accountScope
        let authorIdentity = item.author.secUid
            ?? item.author.uid
            ?? item.author.name
        self.authorIdentity = authorIdentity
        authorKey = "\(accountScope)\u{0}\(authorIdentity)"
        var seededPager = AuthorWorksPager()
        seededPager.merge(
            initialWorks,
            cursor: initialCursor,
            hasMore: initialHasMore
        )
        pager = seededPager
        self.profile = profile
        worksLoaded = initialWorksComplete ?? !initialWorks.isEmpty
    }

    func matches(
        _ item: FeedItem,
        accountScope requestedAccountScope: String? = nil
    ) -> Bool {
        if let requestedAccountScope,
           requestedAccountScope != accountScope {
            return false
        }
        let authorIdentity = item.author.secUid
            ?? item.author.uid
            ?? item.author.name
        return "\(accountScope)\u{0}\(authorIdentity)" == authorKey
    }

    func notifyChanged() {
        revision &+= 1
    }

    func rebindAccountScope(_ scope: String) {
        guard scope != accountScope else { return }
        accountScope = scope
        authorKey = "\(scope)\u{0}\(authorIdentity)"
    }
}

struct TVAuthorPanel: View {
    @ObservedObject var model: FeedViewModel
    let item: FeedItem
    let onClose: () -> Void
    let onDismissed: (() -> Void)?
    let handlesMenuCommands: Bool
    let activationToken: Int
    let isPresented: Bool
    let isVisible: Bool
    let isAuthorPlaybackPanel: Bool
    let positionsCurrentWorkOnOpen: Bool
    let routeIsActiveOverride: Bool?
    let onRouteFocusChanged: ((String) -> Void)?
    let onPositioningFinished: (() -> Void)?
    let isPrewarming: Bool
    let onPrewarmPositioned: (() -> Void)?
    @ObservedObject private var cache: TVAuthorPanelCache

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: AuthorPanelFocus?
    @Namespace private var panelFocusScope
    @State private var pager = AuthorWorksPager()
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var profile: FeedUserProfile?
    @State private var profileLoading = false
    @State private var profileError: String?
    @State private var followBusy = false
    @State private var followMessage: String?
    @State private var showLogin = false
    @State private var menuGuardUntil: TimeInterval = 0
    @State private var recentWorkID: String?
    @State private var handledActivationToken = Int.min
    @State private var activationFocusTask: Task<Void, Never>?
    @State private var selectActivationTask: Task<Void, Never>?
    @State private var secondaryWorkFocusLockID: String?
    @State private var isRestoringPanelFocus = false
    @State private var isRestorationAnchorVisible = false
    @State private var preferredRestorationWorkID: String?
    @State private var acceptsSelect = false
    @State private var worksLoadCount = 0
    @State private var profileLoadCount = 0
    @State private var initialPlaybackLoading = false
    @State private var appearedWorkIDs = Set<String>()
    #if DEBUG
    @State private var debugPanelInstanceID = UUID()
    @State private var debugPlayAttempts = 0
    @State private var debugLastPlayedID = "none"
    @State private var debugLastPlayGuard = "none"
    #endif

    fileprivate enum AuthorPanelFocus: Hashable {
        case restorationAnchor
        case follow
        case loading
        case work(String)
        case retry
    }

    private enum AuthorScrollAnchor: Hashable {
        case header
        case tail
    }

    init(
        model: FeedViewModel,
        item: FeedItem,
        onClose: @escaping () -> Void,
        onDismissed: (() -> Void)? = nil,
        handlesMenuCommands: Bool = true,
        cache: TVAuthorPanelCache? = nil,
        activationToken: Int = 0,
        isPresented: Bool = true,
        isVisible: Bool = true,
        isAuthorPlaybackPanel: Bool = false,
        positionsCurrentWorkOnOpen: Bool = true,
        routeIsActiveOverride: Bool? = nil,
        onRouteFocusChanged: ((String) -> Void)? = nil,
        onPositioningFinished: (() -> Void)? = nil,
        isPrewarming: Bool = false,
        onPrewarmPositioned: (() -> Void)? = nil
    ) {
        let resolvedCache = cache ?? TVAuthorPanelCache(
            item: item,
            profile: item.author.hasExtendedProfile
                ? item.author.profile()
                : nil,
            accountScope: model.currentAccountCacheScope
        )
        _model = ObservedObject(wrappedValue: model)
        self.item = item
        self.onClose = onClose
        self.onDismissed = onDismissed
        self.handlesMenuCommands = handlesMenuCommands
        self.activationToken = activationToken
        self.isPresented = isPresented
        self.isVisible = isVisible
        self.isAuthorPlaybackPanel = isAuthorPlaybackPanel
        self.positionsCurrentWorkOnOpen = positionsCurrentWorkOnOpen
        self.routeIsActiveOverride = routeIsActiveOverride
        self.onRouteFocusChanged = onRouteFocusChanged
        self.onPositioningFinished = onPositioningFinished
        self.isPrewarming = isPrewarming
        self.onPrewarmPositioned = onPrewarmPositioned
        _cache = ObservedObject(wrappedValue: resolvedCache)
        resolvedCache.isPresented = isPresented
        _pager = State(initialValue: resolvedCache.pager)
        _errorMessage = State(initialValue: resolvedCache.errorMessage)
        _profile = State(initialValue: resolvedCache.profile)
        _profileError = State(initialValue: resolvedCache.profileError)
        _followMessage = State(initialValue: resolvedCache.followMessage)
        _recentWorkID = State(initialValue: resolvedCache.recentWorkID)
        _worksLoadCount = State(initialValue: resolvedCache.worksLoadCount)
        _profileLoadCount = State(
            initialValue: resolvedCache.profileLoadCount
        )
        _initialPlaybackLoading = State(
            initialValue: resolvedCache.initialPlaybackLoading
        )
    }

    var body: some View {
        Group {
            if handlesMenuCommands {
                panelLifecycle
                    .onExitCommand(perform: handleMenuExit)
            } else {
                panelLifecycle
            }
        }
    }

    private var panelLifecycle: some View {
        ZStack(alignment: .top) {
            authorPanelScroll
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .top
            )
            .tvFrostedPanel(
                shape: TVDesign.floatingPageShape,
                elevated: true
            )
            .clipShape(TVDesign.floatingPageShape)
        }
        .overlay {
            TVDesign.floatingPageShape
                .stroke(Color.clear, lineWidth: 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("作者页边界")
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.page.frame")
                )
        }
        .overlay(alignment: .topLeading) {
            if isRestorationAnchorVisible {
                Color.clear
                    .frame(width: 1, height: 1)
                    .focusable()
                    .focused($focused, equals: .restorationAnchor)
                    .focusEffectDisabled()
                    .accessibilityHidden(true)
            }
        }
        .disabled(!isVisible || !isPresented)
        .focusSection()
        .focusScope(panelFocusScope)
        .onChange(of: focused) { previous, target in
            rememberPanelFocus(target)
            if target == nil, cache.isPresented {
                rememberPanelFocus(previous)
            }
            updateActivePanelRouteFocus(target)
        }
        .task {
            await cache.worksPrefetchTask?.value
            synchronizeCache()
            if profile == nil, item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            if !cache.profileLoaded {
                await loadProfile()
            }
            if !cache.worksLoaded {
                await load(reset: true)
            }
            persistCache()
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime
                + TVDesign.menuCloseGuardDuration
            onDismissed?()
            model.endCover()
            Task {
                await model.reloadAfterLoginIfNeeded()
                await loadProfile()
                if model.isLoggedIn {
                    await load(reset: true)
                }
            }
        }) {
            TVLoginDialog(model: model, login: model.login)
        }
        .onChange(of: showLogin) { _, shown in
            if shown {
                model.beginCover()
            }
        }
        .onChange(of: isPresented) { _, presented in
            cache.isPresented = presented
            if presented {
                isRestoringPanelFocus = true
                isRestorationAnchorVisible = false
                persistCache()
                scheduleSelectActivation()
                if handledActivationToken != activationToken {
                    schedulePanelFocusRestoration(token: activationToken)
                }
            } else {
                rememberPanelFocus(focused)
                isRestoringPanelFocus = true
                isRestorationAnchorVisible = false
                activationFocusTask?.cancel()
                activationFocusTask = nil
                selectActivationTask?.cancel()
                selectActivationTask = nil
                secondaryWorkFocusLockID = nil
                acceptsSelect = false
                handledActivationToken = Int.min
                focused = nil
            }
        }
        .onChange(of: cache.revision) { _, _ in
            synchronizeCache()
            guard cache.isPresented else { return }
            Task { @MainActor in
                await focusAfterPublishedLaunchStateUpdate()
            }
        }
        .onChange(of: activationToken) { _, token in
            refreshFromCacheForActivation(token)
        }
        .onDisappear {
            activationFocusTask?.cancel()
            selectActivationTask?.cancel()
            persistCache()
        }
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author panel load counts")
                .accessibilityValue(
                    "works:\(worksLoadCount),profile:\(profileLoadCount)"
                )
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.load-counts")
                )
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author panel focus")
                .accessibilityValue(authorFocusStateValue)
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.focus.state")
                )
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author playback return state")
                .accessibilityValue(
                    [
                        "recent:\(recentWorkID ?? "none")",
                        "cacheRecent:\(cache.recentWorkID ?? "none")",
                        "owner:\(isAuthorPlaybackPanel ? "author" : "home")",
                        "retained:\(retainedFocusDebugValue)",
                        "retainedCurrent:\(cache.retainedFocusCurrentWorkID ?? "none")",
                        "pending:\(pendingFocusDebugValue)",
                        "accepts:\(acceptsSelect)",
                        "lock:\(secondaryWorkFocusLockID ?? "none")",
                        "plays:\(debugPlayAttempts)",
                        "lastPlay:\(debugLastPlayedID)",
                        "playGuard:\(debugLastPlayGuard)"
                    ].joined(separator: ",")
                )
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.return.state")
                )
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author panel instance")
                .accessibilityValue(debugPanelInstanceID.uuidString)
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.panel.instance")
                )
        }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作者详情，\(profileName)")
        .accessibilityHidden(!isVisible || !isPresented)
        .accessibilityIdentifier(
            isVisible && isPresented ? "doutv.author.panel" : ""
        )
    }

    private var hasAccessibleSurface: Bool {
        isVisible && isPresented
    }

    private func panelIdentifier(_ identifier: String) -> String {
        hasAccessibleSurface ? identifier : ""
    }

    private var authorPanelScroll: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: TVDesign.panelContentInset)
                .allowsHitTesting(false)
            ScrollViewReader { proxy in
                authorPanelScrollView(proxy: proxy)
            }
            Color.clear
                .frame(height: TVDesign.panelContentInset)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func authorPanelScrollView(
        proxy: ScrollViewProxy
    ) -> some View {
        ScrollView {
            authorPanelContent
        }
        .contentMargins(
            .horizontal,
            TVDesign.authorPanelContentInset,
            for: .scrollContent
        )
        .contentMargins(
            .vertical,
            TVDesign.focusClearance,
            for: .scrollContent
        )
        .scrollIndicators(.hidden)
        .onChange(of: focused) { _, target in
            guard
                case .work(let workID)? = target,
                workID == works.first?.id
            else {
                return
            }
            scroll(proxy, to: AuthorScrollAnchor.header, anchor: .top)
        }
        .onChange(of: activationToken, initial: true) { _, token in
            handleActivationToken(token, proxy: proxy)
        }
        .task(id: prewarmRequestID) {
            await positionAuthorPanelForPrewarm(proxy: proxy)
        }
        .onChange(of: model.authorPlaybackContext) { previous, current in
            guard
                !isAuthorPlaybackPanel,
                previous != nil,
                current == nil,
                cache.isPresented
            else {
                return
            }
            scheduleHomePanelReturnRestoration(proxy: proxy)
        }
        .onChange(
            of: model.detachedAuthorPlaybackPresentationID
        ) { previous, current in
            guard
                previous != nil,
                current == nil,
                cache.isPresented
            else {
                return
            }
            scheduleHomePanelReturnRestoration(proxy: proxy)
        }
        .onChange(of: routeIsActiveOverride) { wasActive, isActive in
            guard
                wasActive == false,
                isActive == true,
                cache.isPresented
            else {
                return
            }
            scheduleHomePanelReturnRestoration(proxy: proxy)
        }
        .onAppear {
            cache.isPresented = isPresented
            guard cache.isPresented else { return }
            scheduleSelectActivation()
            withTransaction(panelPositioningTransaction) {
                resetFocus(in: panelFocusScope)
                focused = .loading
            }
        }
        .task(id: isPresented) {
            guard isPresented else { return }
            if !isAuthorPlaybackPanel,
               cache.pendingAuthorPlaybackReturnFocus != nil {
                scheduleHomePanelReturnRestoration(proxy: proxy)
                return
            }
            // The route can become active one frame after the panel appears.
            for attempt in 0..<3 {
                try? await Task.sleep(
                    for: .milliseconds(attempt == 0 ? 40 : 100)
                )
                guard
                    !Task.isCancelled,
                    cache.isPresented,
                    routeAllowsAuthorPanelFocus,
                    focused == nil || focused == .loading
                else {
                    return
                }
                focused = nil
                await Task.yield()
                guard
                    !Task.isCancelled,
                    cache.isPresented,
                    routeAllowsAuthorPanelFocus
                else {
                    return
                }
                withTransaction(panelPositioningTransaction) {
                    focused = .loading
                    resetFocus(in: panelFocusScope)
                }
            }
        }
    }

    private var authorPanelContent: some View {
        VStack(spacing: 12) {
            profileSection
            stats
            profileBioSection
            worksContent
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .id(AuthorScrollAnchor.header)
    }

    private func handleActivationToken(
        _ token: Int,
        proxy: ScrollViewProxy
    ) {
        guard
            cache.isPresented,
            handledActivationToken != token
        else {
            return
        }
        schedulePanelFocusRestoration(token: token, proxy: proxy)
    }

    private var prewarmTargetWorkID: String? {
        if let pending = pendingHomePlaybackReturnFocus,
           case .work(let workID) = pending {
            return workID
        }
        if let retained = retainedPanelFocusForCurrentPlayback,
           case .work(let workID) = retained {
            return workID
        }
        if positionsCurrentWorkOnOpen,
           let currentID = model.current?.id,
           works.contains(where: { $0.id == currentID }) {
            return currentID
        }
        if positionsCurrentWorkOnOpen,
           cache.worksLoaded,
           let firstID = works.first?.id {
            return firstID
        }
        return nil
    }

    private var prewarmHasResolvedTarget: Bool {
        if pendingHomePlaybackReturnFocus != nil {
            return true
        }
        if retainedPanelFocusForCurrentPlayback != nil {
            return true
        }
        return prewarmTargetWorkID != nil || cache.worksLoaded
    }

    private var prewarmRequestID: String {
        [
            isPrewarming ? "warm" : "inactive",
            cache.authorKey,
            model.current?.id ?? "no-current",
            works.first?.id ?? "no-first",
            works.last?.id ?? "no-last",
            "\(works.count)",
            prewarmTargetWorkID ?? "header",
            cache.worksLoaded ? "loaded" : "loading",
            cache.pendingAuthorPlaybackReturnFocus == nil
                ? "no-pending"
                : "pending",
            cache.retainedFocus == nil ? "no-retained" : "retained"
        ].joined(separator: "|")
    }

    private func positionAuthorPanelForPrewarm(
        proxy: ScrollViewProxy
    ) async {
        guard
            isPrewarming,
            !isPresented,
            !cache.isPresented
        else {
            return
        }
        isRestoringPanelFocus = true
        isRestorationAnchorVisible = false
        let targetID = prewarmTargetWorkID
        preferredRestorationWorkID = targetID
        await Task.yield()
        guard !Task.isCancelled, isPrewarming else { return }
        if let targetID {
            await waitForWorkAnchor(targetID)
            guard !Task.isCancelled, isPrewarming else { return }
            scroll(
                proxy,
                toPreferredWorkID: targetID,
                workAnchor: .center
            )
        } else {
            scroll(
                proxy,
                to: AuthorScrollAnchor.header,
                anchor: .top
            )
        }
        await Task.yield()
        guard
            !Task.isCancelled,
            isPrewarming,
            prewarmHasResolvedTarget
        else {
            return
        }
        isRestoringPanelFocus = false
        isRestorationAnchorVisible = false
        preferredRestorationWorkID = nil
        onPrewarmPositioned?()
    }

    private func schedulePanelFocusRestoration(
        token: Int,
        proxy: ScrollViewProxy? = nil
    ) {
        guard handledActivationToken != token else { return }
        handledActivationToken = token
        isRestoringPanelFocus = true
        isRestorationAnchorVisible = false
        activationFocusTask?.cancel()
        activationFocusTask = Task { @MainActor in
            await restorePresentedPanelFocus(
                proxy: proxy,
                token: token,
                preserveMountedPosition: false
            )
            guard
                !Task.isCancelled,
                cache.isPresented,
                routeAllowsAuthorPanelFocus
            else {
                return
            }
            onPositioningFinished?()
        }
    }

    #if DEBUG
    private var authorFocusStateValue: String {
        switch focused {
        case .restorationAnchor:
            "restoring"
        case .follow:
            "follow"
        case .loading:
            "loading"
        case .work(let id):
            "work.\(id)"
        case .retry:
            "retry"
        case nil:
            "none"
        }
    }

    private var retainedFocusDebugValue: String {
        switch cache.retainedFocus {
        case .follow:
            "follow"
        case .work(let id):
            "work.\(id)"
        case .retry:
            "retry"
        case nil:
            "none"
        }
    }

    private var pendingFocusDebugValue: String {
        switch cache.pendingAuthorPlaybackReturnFocus {
        case .follow:
            "follow"
        case .work(let id):
            "work.\(id)"
        case .retry:
            "retry"
        case nil:
            "none"
        }
    }
    #endif

    private var profileSection: some View {
        HStack(alignment: .center, spacing: 16) {
            TVRemoteImage(
                url: profileAvatarURL,
                maxPixel: TVDesign.authorAvatarImageMaxPixel,
                loadedAccessibilityIdentifier:
                    panelIdentifier("doutv.author.avatar.image")
            ) {
                Circle()
                    .fill(.white.opacity(0.16))
                    .overlay {
                        Text(String(profileName.prefix(1)))
                            .font(.system(size: 44, weight: .bold))
                    }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("作者头像")
            .accessibilityIdentifier(
                panelIdentifier("doutv.author.avatar.image")
            )
            .frame(
                width: TVDesign.authorProfileAvatarSize,
                height: TVDesign.authorProfileAvatarSize
            )
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.8), lineWidth: 2)
            }
            .shadow(color: .black.opacity(0.55), radius: 16, y: 6)

            VStack(alignment: .leading, spacing: 5) {
                Text(profileName)
                    .font(.system(size: TVDesign.itemTitleSize, weight: .bold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: 68, alignment: .topLeading)
                    .accessibilityIdentifier(
                        panelIdentifier("doutv.author.name")
                    )

                if let douyinIdentifier {
                    Text("抖音号 \(douyinIdentifier)")
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .medium
                            )
                        )
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                        .accessibilityIdentifier(
                            panelIdentifier("doutv.author.douyin-id")
                        )
                }

            }

            Spacer(minLength: 0)
            followButton
        }
        .padding(.leading, 12)
        .padding(.vertical, 4)
        .padding(.trailing, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: TVDesign.authorProfileCoverHeight)
        .background {
            ZStack {
                TVRemoteImage(
                    url: profileCoverURL,
                    maxPixel: TVDesign.authorCoverImageMaxPixel
                ) {
                    LinearGradient(
                        colors: [
                            Color(red: 0.20, green: 0.24, blue: 0.30),
                            Color(red: 0.06, green: 0.07, blue: 0.09)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                LinearGradient(
                    colors: [
                        .clear,
                        .black.opacity(0.20),
                        .black.opacity(0.88)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .clipShape(
            profileCoverShape
        )
        .overlay {
            ZStack {
                profileCoverShape
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
                Color.clear
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("作者主页背景")
                    .accessibilityIdentifier(
                        panelIdentifier("doutv.author.cover")
                    )
            }
        }
    }

    private var profileCoverShape: AnyShape {
        AnyShape(
            RoundedRectangle(
                cornerRadius: 24,
                style: .continuous
            )
        )
    }

    private var profileBioSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            profileBio
            if let ip = profile?.ip, !ip.isEmpty {
                Text("IP 属地：\(ip)")
                    .font(
                        .system(
                            size: TVDesign.secondarySize,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier(
                        panelIdentifier("doutv.author.ip")
                    )
            }
            if let followMessage, !followMessage.isEmpty {
                Text(followMessage)
                    .font(
                        .system(
                            size: TVDesign.secondarySize,
                            weight: .medium
                        )
                    )
                    .foregroundStyle(TVDesign.accent)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var profileBio: some View {
        if let signature = profile?.signature, !signature.isEmpty {
            Text(signature)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(2)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.signature")
                )
        } else if profileLoading {
            VStack(alignment: .leading, spacing: 9) {
                Capsule()
                    .fill(Color.white.opacity(0.11))
                    .frame(width: 360, height: 14)
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 250, height: 14)
            }
            .accessibilityHidden(true)
        } else if let profileError {
            Text(profileError)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(2)
        }
    }

    private var stats: some View {
        HStack(alignment: .center, spacing: 32) {
            profileStat(
                profile.map { FeedFormatting.compactCount($0.likes) }
                    ?? FeedFormatting.compactCount(item.stats.digg),
                "获赞",
                identifier: "doutv.author.stat.likes"
            )
            profileStat(
                FeedFormatting.compactCount(profile?.following ?? 0),
                "关注",
                identifier: "doutv.author.stat.following"
            )
            profileStat(
                FeedFormatting.compactCount(profile?.followers ?? 0),
                "粉丝",
                identifier: "doutv.author.stat.followers"
            )
            Spacer(minLength: 0)
        }
    }

    private var followButton: some View {
        Button {
            Task { await toggleFollow() }
        } label: {
            Text(
                followBusy
                    ? "处理中"
                    : (profile?.isFollowing == true ? "已关注" : "关注")
            )
            .font(.system(size: TVDesign.bodySize, weight: .semibold))
            .foregroundStyle(
                profile?.isFollowing == true ? Color.white : Color.black
            )
            .padding(.horizontal, 18)
            .frame(height: 56)
            .background(
                profile?.isFollowing == true
                    ? Color.white.opacity(0.1)
                    : Color.white.opacity(0.92),
                in: Capsule()
            )
        }
        .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
        .focused($focused, equals: .follow)
        .onMoveCommand { direction in
            activationFocusTask?.cancel()
            guard direction == .down else { return }
            focused = focusFirstWorksControl
        }
        .disabled(followBusy)
        .accessibilityIdentifier(panelIdentifier("doutv.author.follow"))
    }

    private var profileName: String {
        profile?.name.isEmpty == false ? profile!.name : item.author.name
    }

    private var profileAvatarURL: URL? {
        validatedURL(profile?.avatar ?? item.author.avatar)
    }

    private var profileCoverURL: URL? {
        validatedURL(profile?.cover ?? item.author.cover)
    }

    private var douyinIdentifier: String? {
        let value = profile?.douyinID ?? item.author.douyinID
        let trimmed = value?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    private func validatedURL(_ raw: String?) -> URL? {
        guard
            let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty,
            let url = URL(string: raw)
        else {
            return nil
        }
        guard let scheme = url.scheme?.lowercased() else { return nil }
        return scheme == "https" || scheme == "http" ? url : nil
    }

    private func profileStat(
        _ value: String,
        _ label: String,
        identifier: String
    ) -> some View {
        profileStatContent(value, label)
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(panelIdentifier(identifier))
    }

    private func profileStatContent(
        _ value: String,
        _ label: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value)
                .font(.system(size: TVDesign.metricSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var focusFirstWorksControl: AuthorPanelFocus {
        if let first = works.first {
            return .work(first.id)
        }
        if loading || initialPlaybackLoading || !cache.worksLoaded {
            return .loading
        }
        return .retry
    }

    @ViewBuilder
    private var worksContent: some View {
        if loading
            || initialPlaybackLoading
            || !cache.worksLoaded,
           works.isEmpty {
            VStack(spacing: 18) {
                ProgressView().controlSize(.large)
                Button(action: {}) {
                    Label(
                        positionsCurrentWorkOnOpen
                            ? "正在定位当前作品"
                            : "正在加载作品",
                        systemImage: "scope"
                    )
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .padding(.horizontal, 24)
                    .frame(minHeight: 64)
                    .background(
                        Color.white.opacity(0.1),
                        in: Capsule()
                    )
                }
                .buttonStyle(
                    TVFocusedButtonStyle(shape: AnyShape(Capsule()))
                )
                .focused($focused, equals: .loading)
                .prefersDefaultFocus(
                    true,
                    in: panelFocusScope
                )
                .accessibilityLabel(
                    positionsCurrentWorkOnOpen
                        ? "正在定位当前播放作品"
                        : "正在加载作者作品"
                )
                .accessibilityHint(
                    positionsCurrentWorkOnOpen
                        ? "加载完成后焦点会移动到当前作品"
                        : "加载完成后焦点会移动到第一件作品"
                )
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.current.loading")
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TVDesign.pageSectionSpacing)
        } else if let errorMessage, works.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 46, weight: .light))
                Text(errorMessage)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 500)
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .prefersDefaultFocus(
                    focused == .retry,
                    in: panelFocusScope
                )
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.retry")
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TVDesign.pageSectionSpacing)
        } else if works.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    "暂无公开作品",
                    systemImage: "rectangle.stack"
                )
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .prefersDefaultFocus(
                    focused == .retry,
                    in: panelFocusScope
                )
                .accessibilityIdentifier(
                    panelIdentifier("doutv.author.retry")
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TVDesign.pageSectionSpacing)
        } else {
            TVAuthorWorksGrid(
                works: works,
                focusLockedWorkID: secondaryWorkFocusLockID,
                currentWorkID: model.current?.id,
                recentWorkID: cache.recentWorkID ?? recentWorkID,
                preferredWorkID: preferredRestorationWorkID,
                accessibilityIdentifiersEnabled: hasAccessibleSurface,
                focusScope: panelFocusScope,
                focused: $focused,
                onSelect: play,
                onMoveUp: {
                    activationFocusTask?.cancel()
                    focused = .follow
                },
                onLastAppear: {
                    if hasMore, !loading {
                        Task { await load(reset: false) }
                    }
                },
                onWorkAppear: {
                    appearedWorkIDs.insert($0)
                }
            )

            if loading {
                ProgressView()
                    .controlSize(.large)
                    .padding(.bottom, TVDesign.panelBottomInset)
            }
            Color.clear
                .frame(
                    height: isRestoringPanelFocus
                        ? TVDesign.authorPanelRestorationTailInset
                        : 1
                )
                .id(AuthorScrollAnchor.tail)
        }
    }

    private func load(reset: Bool) async {
        guard cache.accountScope == model.currentAccountCacheScope else {
            return
        }
        guard reset || (!loading && hasMore) else { return }
        if reset,
           model.isFollowAuthorPlaybackLaunch(for: item) {
            guard !loading else { return }
            loading = true
            await model.retryFollowAuthorPlaybackInitialPage()
            loading = false
            synchronizeCache()
            await focusAfterPublishedLaunchStateUpdate()
            return
        }
        if reset {
            guard !loading else { return }
            worksLoadCount += 1
            let seed = model.authorPanelSeed(for: item)?.items ?? []
            pager.reset()
            if !seed.isEmpty {
                pager.merge(seed)
            }
            errorMessage = nil
        }
        loading = true
        defer {
            loading = false
            persistCache()
        }

        do {
            var requestedCursor = reset ? "0" : pager.cursor
            var pagesFetched = 0
            var freshPlayableCount = 0
            var lastNextCursor = requestedCursor
            var lastPageHasMore = false

            while true {
                let page = try await model.fetchAuthorWorks(
                    for: item,
                    cursor: requestedCursor
                )
                guard cache.accountScope == model.currentAccountCacheScope else {
                    return
                }
                pagesFetched += 1
                let acceptedPage = FeedPage(
                    status: page.status,
                    items: page.items.filter {
                        item.author.matchesAuthor(of: $0)
                    },
                    hasMore: page.hasMore,
                    message: page.message,
                    cursor: page.cursor
                )
                let accepted = pager.accept(acceptedPage)
                cache.worksLoaded = true
                freshPlayableCount += accepted
                let nextCursor = acceptedPage.cursor ?? requestedCursor
                lastNextCursor = nextCursor
                lastPageHasMore = acceptedPage.hasMore
                guard PlayablePageFillPolicy.shouldContinue(
                    pagesFetched: pagesFetched,
                    freshPlayableCount: accepted,
                    pageHasMore: acceptedPage.hasMore,
                    requestedCursor: requestedCursor,
                    nextCursor: nextCursor
                ) else {
                    break
                }
                requestedCursor = nextCursor
            }
            if PlayablePageFillPolicy
                .reachedBudgetWithoutPlayableContent(
                    pagesFetched: pagesFetched,
                    freshPlayableCount: freshPlayableCount,
                    pageHasMore: lastPageHasMore,
                    requestedCursor: requestedCursor,
                    nextCursor: lastNextCursor
                ) {
                errorMessage =
                    "连续 \(pagesFetched) 页未找到可播放作品，可重新加载"
            } else if pager.items.isEmpty, !pager.hasMore {
                errorMessage = "该作者暂时没有可播放作品"
            } else {
                errorMessage = nil
            }
            await focusInitialWork(reset: reset)
        } catch {
            if Task.isCancelled {
                return
            }
            guard cache.accountScope == model.currentAccountCacheScope else {
                return
            }
            if pager.items.isEmpty {
                pager.showFallback(item)
            } else {
                pager.merge([], hasMore: false)
            }
            cache.worksLoaded = true
            errorMessage = works.isEmpty ? error.localizedDescription : nil
            await focusInitialWork(reset: true)
        }
    }

    private func loadProfile() async {
        await cache.profilePrefetchTask?.value
        cache.profilePrefetchTask = nil
        guard cache.accountScope == model.currentAccountCacheScope else {
            return
        }
        profile = cache.profile ?? profile
        if cache.profileLoaded {
            return
        }
        guard !profileLoading else { return }
        profileLoading = true
        profileLoadCount += 1
        profileError = nil
        do {
            let loaded = try await model.fetchAuthorProfile(for: item)
            guard cache.accountScope == model.currentAccountCacheScope else {
                profileLoading = false
                return
            }
            profile = loaded.mergingFallback(item.author)
        } catch {
            if Task.isCancelled {
                profileLoading = false
                return
            }
            guard cache.accountScope == model.currentAccountCacheScope else {
                profileLoading = false
                return
            }
            if item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            profileError = error.localizedDescription
        }
        cache.profileLoaded = true
        profileLoading = false
        persistCache()
    }

    private func handleMenuExit() {
        guard handlesMenuCommands else { return }
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        onDismissed?()
        onClose()
    }

    private func toggleFollow() async {
        guard !followBusy else { return }
        guard cache.accountScope == model.currentAccountCacheScope else {
            followMessage = "账号已切换，请重新打开作者主页"
            return
        }
        guard let current = profile else {
            followMessage = profileError ?? "作者资料正在加载"
            return
        }
        guard model.isLoggedIn else {
            showLogin = true
            return
        }
        followBusy = true
        followMessage = nil
        defer { followBusy = false }
        let wanted = !current.isFollowing
        do {
            try await model.setAuthorFollowed(current, followed: wanted)
            guard cache.accountScope == model.currentAccountCacheScope else {
                return
            }
            profile = current.updatingFollowStatus(wanted ? 1 : 0)
            followMessage = wanted ? "已关注" : "已取消关注"
        } catch {
            guard cache.accountScope == model.currentAccountCacheScope else {
                return
            }
            followMessage = error.localizedDescription
        }
    }

    private var preferredWorkID: String? {
        positionsCurrentWorkOnOpen
            ? model.current?.id
            : works.first?.id
    }

    private func focusInitialWork(reset: Bool) async {
        guard routeAllowsAuthorPanelFocus else {
            return
        }
        guard !hasBlockingHomePlaybackReturnFocus else {
            return
        }
        guard isAtInitialFocusAnchor else { return }
        if reset {
            withTransaction(panelPositioningTransaction) {
                resetFocus(in: panelFocusScope)
            }
        }
        try? await Task.sleep(for: .milliseconds(40))
        guard
            routeAllowsAuthorPanelFocus,
            !hasBlockingHomePlaybackReturnFocus
        else {
            return
        }
        guard isAtInitialFocusAnchor else { return }
        if focused != nil, !reset {
            withTransaction(panelPositioningTransaction) {
                resetFocus(in: panelFocusScope)
            }
            return
        }
        withTransaction(panelPositioningTransaction) {
            if let preferredWorkID {
                focused = .work(preferredWorkID)
            } else {
                focused = .retry
                resetFocus(in: panelFocusScope)
            }
        }
    }

    private var isAtInitialFocusAnchor: Bool {
        focused == nil || focused == .loading
    }

    private var retainedPanelFocusForCurrentPlayback:
        AuthorPanelFocus? {
        guard let retained = cache.retainedFocus else { return nil }
        let currentWorkID = model.current?.id
        switch retained {
        case .follow:
            guard cache.retainedFocusCurrentWorkID == currentWorkID else {
                return nil
            }
            return .follow
        case .work(let workID):
            guard works.contains(where: { $0.id == workID }) else {
                return nil
            }
            guard
                workID == currentWorkID
                    || cache.retainedFocusCurrentWorkID == currentWorkID
            else {
                return nil
            }
            return .work(workID)
        case .retry:
            guard cache.retainedFocusCurrentWorkID == currentWorkID else {
                return nil
            }
            return .retry
        }
    }

    private var pendingHomePlaybackReturnFocus: AuthorPanelFocus? {
        guard
            let pending = cache.pendingAuthorPlaybackReturnFocus
        else {
            return nil
        }
        switch pending {
        case .follow:
            return .follow
        case .work(let workID):
            guard works.contains(where: { $0.id == workID }) else {
                return nil
            }
            return .work(workID)
        case .retry:
            return .retry
        }
    }

    private var hasBlockingHomePlaybackReturnFocus: Bool {
        !isAuthorPlaybackPanel
            && cache.pendingAuthorPlaybackReturnFocus != nil
    }

    private func rememberPanelFocus(
        _ target: AuthorPanelFocus?,
        force: Bool = false
    ) {
        guard let target else { return }
        guard
            force
                || !isRestoringPanelFocus
        else {
            return
        }
        guard
            force
                || cache.pendingAuthorPlaybackReturnFocus == nil
        else {
            return
        }
        guard
            force
                || isAuthorPlaybackPanel
                || (
                    model.authorPlaybackContext == nil
                        && model.detachedAuthorPlaybackPresentationID == nil
                )
        else {
            return
        }
        let retained: TVAuthorPanelRetainedFocus
        switch target {
        case .restorationAnchor:
            return
        case .follow:
            retained = .follow
        case .work(let workID):
            retained = .work(workID)
        case .retry:
            retained = .retry
        case .loading:
            return
        }
        guard cache.retainedFocus != retained else {
            cache.retainedFocusCurrentWorkID = model.current?.id
            return
        }
        cache.retainedFocus = retained
        cache.retainedFocusCurrentWorkID = model.current?.id
    }

    private func synchronizeCache() {
        pager = cache.pager
        profile = cache.profile ?? profile
        profileError = cache.profileError
        errorMessage = cache.errorMessage
        initialPlaybackLoading = cache.initialPlaybackLoading
    }

    private func focusAfterPublishedLaunchStateUpdate() async {
        guard routeAllowsAuthorPanelFocus else {
            return
        }
        guard !hasBlockingHomePlaybackReturnFocus else {
            return
        }
        guard retainedPanelFocusForCurrentPlayback == nil else {
            return
        }
        if initialPlaybackLoading {
            if focused == nil {
                focused = .loading
            }
            return
        }
        guard isAtInitialFocusAnchor else { return }
        withTransaction(panelPositioningTransaction) {
            resetFocus(in: panelFocusScope)
        }
        await Task.yield()
        guard
            !Task.isCancelled,
            routeAllowsAuthorPanelFocus,
            isAtInitialFocusAnchor,
            !hasBlockingHomePlaybackReturnFocus
        else {
            return
        }
        withTransaction(panelPositioningTransaction) {
            if let preferredWorkID {
                focused = .work(preferredWorkID)
            } else {
                focused = .retry
            }
        }
    }

    private func refreshFromCacheForActivation(_ token: Int) {
        guard handledActivationToken != token else { return }
        synchronizeCache()
    }

    private var routeAllowsAuthorPanelFocus: Bool {
        if let routeIsActiveOverride {
            return routeIsActiveOverride
        }
        if !isAuthorPlaybackPanel,
           model.detachedAuthorPlaybackPresentationID != nil {
            return false
        }
        if let context = model.authorPlaybackContext {
            if !context.ownsModelRoute {
                return model.isFollowPageAuthorPlayback
            }
            return model.isFocusRouteInstanceActive(
                context.routeToken.instanceID
            )
        }
        return model.activeRouteID?.hasPrefix("route.root.") == true
    }

    private func updateActivePanelRouteFocus(
        _ target: AuthorPanelFocus?
    ) {
        let controlID = target.map(authorPanelFocusIdentifier)
        if let onRouteFocusChanged {
            onRouteFocusChanged(controlID ?? "none")
            return
        }
        guard
            let token = model.activeRouteToken,
            token.routeID.hasPrefix("route.root.")
                || token.routeID == "route.author.playback.page"
        else {
            return
        }
        model.updateActiveRouteFocus(
            for: token,
            controlID: controlID
        )
    }

    private func authorPanelFocusIdentifier(
        _ target: AuthorPanelFocus
    ) -> String {
        switch target {
        case .restorationAnchor:
            "restoring"
        case .follow:
            "follow"
        case .loading:
            "loading"
        case .work(let id):
            "work.\(id)"
        case .retry:
            "retry"
        }
    }

    private func restorePresentedPanelFocus(
        proxy: ScrollViewProxy? = nil,
        token: Int? = nil,
        preserveMountedPosition: Bool = false
    ) async {
        guard
            !Task.isCancelled,
            cache.isPresented,
            routeAllowsAuthorPanelFocus,
            token == nil || token == activationToken
        else {
            return
        }
        if !isAuthorPlaybackPanel,
           let pendingFocus = pendingHomePlaybackReturnFocus {
            if let proxy, case .work(let workID) = pendingFocus {
                await prepareWorkForFocus(workID, proxy: proxy)
            }
            let restored = await focusRetainedPanelTarget(
                pendingFocus,
                token: token
            )
            if restored {
                cache.pendingAuthorPlaybackReturnFocus = nil
                return
            }
            endPanelFocusRestoration()
            await focusCurrentPlaybackWork(
                reset: false,
                proxy: proxy,
                token: token
            )
            return
        }
        if let retainedFocus = retainedPanelFocusForCurrentPlayback {
            if !preserveMountedPosition,
               let proxy,
               case .work(let workID) = retainedFocus {
                await prepareWorkForFocus(
                    workID,
                    proxy: proxy
                )
            }
            if await focusRetainedPanelTarget(
                retainedFocus,
                token: token
            ) {
                return
            }
            if let proxy, case .work(let workID) = retainedFocus {
                await prepareWorkForFocus(
                    workID,
                    proxy: proxy
                )
                if await focusRetainedPanelTarget(
                    retainedFocus,
                    token: token
                ) {
                    return
                }
            }
            endPanelFocusRestoration()
            await focusCurrentPlaybackWork(
                reset: false,
                proxy: proxy,
                token: token
            )
            return
        }
        await focusCurrentPlaybackWork(
            reset: true,
            proxy: proxy,
            token: token
        )
    }

    private func focusRetainedPanelTarget(
        _ target: AuthorPanelFocus,
        token: Int?
    ) async -> Bool {
        await Task.yield()
        guard
            !Task.isCancelled,
            cache.isPresented,
            routeAllowsAuthorPanelFocus,
            token == nil || token == activationToken
        else {
            return false
        }
        isRestorationAnchorVisible = false
        await Task.yield()
        for _ in 0..<3 {
            if case .work(let workID) = target {
                preferredRestorationWorkID = workID
                await waitForWorkAnchor(workID)
            }
            withTransaction(panelPositioningTransaction) {
                resetFocus(in: panelFocusScope)
            }
            await Task.yield()
            withTransaction(panelPositioningTransaction) {
                focused = target
            }
            try? await Task.sleep(for: .milliseconds(48))
            guard
                !Task.isCancelled,
                cache.isPresented,
                routeAllowsAuthorPanelFocus,
                focused == target
            else {
                return false
            }
        }
        endPanelFocusRestoration()
        return true
    }

    private func focusCurrentPlaybackWork(
        reset: Bool,
        proxy: ScrollViewProxy? = nil,
        token: Int? = nil
    ) async {
        guard !hasBlockingHomePlaybackReturnFocus else { return }
        guard positionsCurrentWorkOnOpen else {
            await focusInitialWork(reset: reset)
            return
        }
        if reset {
            withTransaction(panelPositioningTransaction) {
                focused = .loading
                resetFocus(in: panelFocusScope)
            }
            await Task.yield()
        }
        for _ in 0..<30 {
            guard
                !Task.isCancelled,
                cache.isPresented,
                routeAllowsAuthorPanelFocus,
                token == nil || token == activationToken
            else {
                return
            }
            if let currentID = model.current?.id,
               works.contains(where: { $0.id == currentID }) {
                preferredRestorationWorkID = currentID
                await waitForWorkAnchor(currentID)
                if let proxy {
                    scroll(
                        proxy,
                        toPreferredWorkID: currentID,
                        workAnchor: .center
                    )
                    await Task.yield()
                }
                guard
                    !Task.isCancelled,
                    cache.isPresented,
                    routeAllowsAuthorPanelFocus,
                    model.current?.id == currentID,
                    !hasBlockingHomePlaybackReturnFocus,
                    token == nil || token == activationToken
                else {
                    return
                }
                withTransaction(panelPositioningTransaction) {
                    resetFocus(in: panelFocusScope)
                }
                await Task.yield()
                guard
                    !Task.isCancelled,
                    routeAllowsAuthorPanelFocus,
                    model.current?.id == currentID,
                    !hasBlockingHomePlaybackReturnFocus
                else {
                    return
                }
                isRestorationAnchorVisible = false
                preferredRestorationWorkID = currentID
                withTransaction(panelPositioningTransaction) {
                    focused = .work(currentID)
                }
                try? await Task.sleep(for: .milliseconds(48))
                if focused == .work(currentID) {
                    endPanelFocusRestoration()
                    return
                }
            }
            try? await Task.sleep(for: .milliseconds(24))
        }
        await focusInitialWork(reset: false)
    }

    private func scroll(
        _ proxy: ScrollViewProxy,
        toPreferredWorkID workID: String,
        workAnchor: UnitPoint
    ) {
        switch TVAuthorPanelScrollPolicy.destination(
            currentWorkID: workID,
            workIDs: works.map(\.id)
        ) {
        case .header:
            scroll(proxy, to: AuthorScrollAnchor.header, anchor: .top)
        case .work(let targetID):
            scroll(
                proxy,
                to: authorWorkAnchorID(targetID),
                anchor: workAnchor
            )
        case nil:
            scroll(
                proxy,
                to: authorWorkAnchorID(workID),
                anchor: workAnchor
            )
        }
    }

    private func prepareWorkForFocus(
        _ workID: String,
        proxy: ScrollViewProxy
    ) async {
        isRestoringPanelFocus = true
        isRestorationAnchorVisible = true
        withTransaction(panelPositioningTransaction) {
            focused = .restorationAnchor
            resetFocus(in: panelFocusScope)
        }
        await waitForWorkAnchor(workID)
        withTransaction(panelPositioningTransaction) {
            scroll(
                proxy,
                toPreferredWorkID: workID,
                workAnchor: .center
            )
        }
        await Task.yield()
    }

    private func waitForWorkAnchor(_ workID: String) async {
        guard !appearedWorkIDs.contains(workID) else { return }
        for _ in 0..<20 {
            await Task.yield()
            if appearedWorkIDs.contains(workID) {
                return
            }
            try? await Task.sleep(for: .milliseconds(8))
        }
    }

    private func endPanelFocusRestoration() {
        isRestoringPanelFocus = false
        isRestorationAnchorVisible = false
        preferredRestorationWorkID = nil
    }

    private func scroll<ID: Hashable>(
        _ proxy: ScrollViewProxy,
        to id: ID,
        anchor: UnitPoint
    ) {
        // Opening/restoration positions are navigation state. Resolve the
        // retained work before the panel becomes interactive instead of
        // animating the viewport through intermediate works.
        withTransaction(panelPositioningTransaction) {
            proxy.scrollTo(id, anchor: anchor)
        }
    }

    private var panelPositioningTransaction: Transaction {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        return transaction
    }

    private func isCurrentWork(_ work: FeedItem) -> Bool {
        model.current?.id == work.id
    }

    private func scheduleSelectActivation() {
        selectActivationTask?.cancel()
        acceptsSelect = false
        selectActivationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, cache.isPresented else { return }
            acceptsSelect = true
            selectActivationTask = nil
        }
    }

    private func scheduleHomePanelReturnRestoration(
        proxy: ScrollViewProxy
    ) {
        isRestoringPanelFocus = true
        isRestorationAnchorVisible = false
        activationFocusTask?.cancel()
        activationFocusTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard
                !Task.isCancelled,
                cache.isPresented,
                model.detachedAuthorPlaybackPresentationID == nil
            else {
                return
            }
            if let pendingFocus = pendingHomePlaybackReturnFocus {
                for attempt in 0..<2 {
                    if attempt > 0 {
                        try? await Task.sleep(
                            for: .milliseconds(180)
                        )
                    }
                    let restored = await focusRetainedPanelTarget(
                        pendingFocus,
                        token: nil
                    )
                    if restored {
                        cache.pendingAuthorPlaybackReturnFocus = nil
                        return
                    }
                }
                endPanelFocusRestoration()
                await focusCurrentPlaybackWork(
                    reset: false,
                    proxy: proxy,
                    token: nil
                )
            } else {
                await restorePresentedPanelFocus(
                    proxy: proxy,
                    preserveMountedPosition: true
                )
            }
        }
    }

    private func play(_ work: FeedItem) {
        guard work.isPlayable else { return }
        guard cache.accountScope == model.currentAccountCacheScope else {
            return
        }
        guard model.detachedAuthorPlaybackSession == nil else {
            return
        }
        guard acceptsSelect || focused == .work(work.id) else { return }
        #if DEBUG
        debugPlayAttempts += 1
        debugLastPlayedID = work.id
        #endif
        rememberPanelFocus(.work(work.id), force: true)
        if isAuthorPlaybackPanel,
           let previousCurrentID = model.current?.id,
           previousCurrentID != work.id {
            cache.recentWorkID = previousCurrentID
            cache.notifyChanged()
        }
        if isAuthorPlaybackPanel {
            guard model.sequence.items.contains(where: { $0.id == work.id })
            else {
                return
            }
            cache.retainedFocus = .work(work.id)
            cache.retainedFocusCurrentWorkID = work.id
            cache.pendingAuthorPlaybackReturnFocus = nil
            model.select(id: work.id)
            onClose()
            return
        }
        cache.pendingAuthorPlaybackReturnFocus = .work(work.id)
        activationFocusTask?.cancel()
        activationFocusTask = nil
        let presented = model.presentDetachedAuthorPlayback(
            works: works,
            startID: work.id,
            authorName: profileName,
            sourceItem: item,
            profile: profile,
            cursor: pager.cursor,
            hasMore: pager.hasMore
        )
        if !presented {
            cache.pendingAuthorPlaybackReturnFocus = nil
        }
    }

    private var works: [FeedItem] { pager.items }
    private var hasMore: Bool { pager.hasMore }

    private func persistCache() {
        cache.pager = pager
        cache.profile = profile
        cache.profileError = profileError
        cache.followMessage = followMessage
        cache.errorMessage = errorMessage
        cache.recentWorkID = isAuthorPlaybackPanel
            ? (recentWorkID ?? cache.recentWorkID)
            : recentWorkID
        cache.worksLoadCount = worksLoadCount
        cache.profileLoadCount = profileLoadCount
        cache.initialPlaybackLoading = initialPlaybackLoading
    }
}

private enum TVAuthorGridLayout {
    static let columnSpacing: CGFloat = 20
    static let rowSpacing: CGFloat = 24

    static let columns = [
        GridItem(.flexible(), spacing: columnSpacing),
        GridItem(.flexible(), spacing: columnSpacing)
    ]

    static let horizontalFocusGutter: CGFloat = TVDesign.focusClearance
    static let topFocusGutter: CGFloat = 7
}

private struct TVAuthorWorksGrid: View {
    let works: [FeedItem]
    let focusLockedWorkID: String?
    let currentWorkID: String?
    let recentWorkID: String?
    let preferredWorkID: String?
    let accessibilityIdentifiersEnabled: Bool
    let focusScope: Namespace.ID
    @FocusState.Binding var focused:
        TVAuthorPanel.AuthorPanelFocus?
    let onSelect: (FeedItem) -> Void
    let onMoveUp: () -> Void
    let onLastAppear: () -> Void
    let onWorkAppear: (String) -> Void

    var body: some View {
        HStack(
            alignment: .top,
            spacing: TVAuthorGridLayout.columnSpacing
        ) {
            VStack(
                spacing: TVAuthorGridLayout.rowSpacing
            ) {
                ForEach(leftColumnWorks) { work in
                    authorWorkButton(work)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(
                spacing: TVAuthorGridLayout.rowSpacing
            ) {
                ForEach(rightColumnWorks) { work in
                    authorWorkButton(work)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .onChange(of: focused) { _, target in
            guard
                case .work(let workID)? = target,
                works.suffix(4).contains(where: { $0.id == workID })
            else {
                return
            }
            onLastAppear()
        }
        .padding(
            .horizontal,
            TVAuthorGridLayout.horizontalFocusGutter
        )
        .padding(.top, TVAuthorGridLayout.topFocusGutter)
        .focusSection()
    }

    private var leftColumnWorks: [FeedItem] {
        works.enumerated().compactMap { index, work in
            index.isMultiple(of: 2) ? work : nil
        }
    }

    private var rightColumnWorks: [FeedItem] {
        works.enumerated().compactMap { index, work in
            index.isMultiple(of: 2) ? nil : work
        }
    }

    private func authorWorkButton(_ work: FeedItem) -> some View {
        TVAuthorWorkButton(
            work: work,
            isFirst: work.id == works.first?.id,
            isCurrent: currentWorkID == work.id,
            isRecent:
                recentWorkID == work.id
                && currentWorkID != work.id,
            isFocusLockedOut:
                focusLockedWorkID != nil
                && focusLockedWorkID != work.id,
            accessibilityIdentifiersEnabled:
                accessibilityIdentifiersEnabled,
            action: { onSelect(work) },
            onMoveUp: onMoveUp
        )
        .onAppear {
            onWorkAppear(work.id)
        }
        .disabled(
            preferredWorkID != nil
                && preferredWorkID != work.id
        )
        .buttonStyle(TVAuthorWorkButtonStyle())
        .id(authorWorkAnchorID(work.id))
        .focused($focused, equals: .work(work.id))
        .prefersDefaultFocus(
            preferredWorkID == work.id,
            in: focusScope
        )
        .frame(maxWidth: .infinity)
        .accessibilityLabel(
            "\(work.desc.isEmpty ? "作者作品" : work.desc)，" +
            "\(FeedFormatting.compactCount(work.stats.digg)) 个赞"
        )
        .accessibilityValue(
            currentWorkID == work.id
                ? "正在播放"
                : (recentWorkID == work.id
                    ? "刚刚看过"
                    : "")
        )
        .accessibilityIdentifier(
            accessibilityIdentifiersEnabled
                ? "doutv.author.work"
                : ""
        )
    }
}

private extension TVAuthorGridLayout {
    static var columnCount: Int {
        columns.count
    }
}

private struct TVAuthorWorkButton: View {
    let work: FeedItem
    let isFirst: Bool
    let isCurrent: Bool
    let isRecent: Bool
    let isFocusLockedOut: Bool
    let accessibilityIdentifiersEnabled: Bool
    let action: () -> Void
    let onMoveUp: () -> Void
    @ViewBuilder
    var body: some View {
        if isFocusLockedOut {
            TVAuthorWorkCard(
                work: work,
                isCurrent: isCurrent,
                isRecent: isRecent,
                accessibilityIdentifiersEnabled:
                    accessibilityIdentifiersEnabled
            )
        } else {
            Button(action: action) {
                TVAuthorWorkCard(
                    work: work,
                    isCurrent: isCurrent,
                    isRecent: isRecent,
                    accessibilityIdentifiersEnabled:
                        accessibilityIdentifiersEnabled
                )
            }
            .onMoveCommand { direction in
                guard direction == .up, isFirst else { return }
                onMoveUp()
            }
        }
    }
}

private struct TVAuthorWorkCard: View {
    let work: FeedItem
    let isCurrent: Bool
    let isRecent: Bool
    let accessibilityIdentifiersEnabled: Bool

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                TVRemoteImage(
                    url: work.coverURL,
                    maxPixel: TVDesign.authorWorkCoverImageMaxPixel,
                    loadedAccessibilityIdentifier:
                        accessibilityIdentifiersEnabled
                            ? "doutv.author.work.cover"
                            : ""
                ) {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.14),
                            Color.black.opacity(0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "play.rectangle.fill")
                            .font(.system(size: 36, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(
                    width: geometry.size.width,
                    height: geometry.size.height
                )
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(
                    width: geometry.size.width,
                    height: min(118, geometry.size.height)
                )
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .bottom
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(work.desc.isEmpty ? "作者作品" : work.desc)
                        .font(
                            .system(
                                size: TVDesign.bodySize,
                                weight: .semibold
                            )
                        )
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(
                        "\(FeedFormatting.compactCount(work.stats.digg)) 赞"
                    )
                    .font(
                        .system(
                            size: TVDesign.secondarySize,
                            weight: .semibold
                        )
                    )
                    .foregroundStyle(TVDesign.secondaryText)
                }
                .padding(12)
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
            .overlay(alignment: .top) {
                TVAuthorWorkStatusBadges(
                    isCurrent: isCurrent,
                    isRecent: isRecent
                )
                .padding(12)
            }
            .clipShape(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .contentShape(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
        }
        .aspectRatio(0.90, contentMode: .fit)
    }
}

private struct TVAuthorWorkStatusBadges: View {
    let isCurrent: Bool
    let isRecent: Bool

    var body: some View {
        HStack {
            if isRecent {
                statusBadge(
                    "刚刚看过",
                    systemImage: "clock.arrow.circlepath"
                )
            }
            Spacer(minLength: 0)
            if isCurrent {
                statusBadge("播放中", systemImage: "play.fill")
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func statusBadge(
        _ title: String,
        systemImage: String
    ) -> some View {
        Label(title, systemImage: systemImage)
            .font(
                .system(
                    size: TVDesign.secondarySize,
                    weight: .semibold
                )
            )
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(
                .black.opacity(0.72),
                in: Capsule()
            )
    }
}

private struct TVAuthorWorkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVAuthorWorkButtonBody(configuration: configuration)
    }
}

private struct TVAuthorWorkButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            // Scale the content and its border in one geometry pass. Applying
            // scale before the overlay left the enlarged cover outside an
            // unscaled focus outline.
            .scaleEffect(isFocused ? 1.025 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.32) : .black.opacity(0.35),
                radius: 8,
                y: isFocused ? 0 : 4
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}
