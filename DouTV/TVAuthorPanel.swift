import DouTVCore
import SwiftUI

@MainActor
final class TVAuthorPanelCache: ObservableObject {
    let authorKey: String
    let accountScope: String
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
    var initialPlaybackLoading = false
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
}

struct TVAuthorPanel: View {
    @ObservedObject var model: FeedViewModel
    let item: FeedItem
    let onClose: () -> Void
    let activationToken: Int
    let isPresented: Bool
    let routeIsActiveOverride: Bool?
    let onRouteFocusChanged: ((String) -> Void)?
    @ObservedObject private var cache: TVAuthorPanelCache

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
    @State private var recentWorkID: String?
    @State private var pendingReturnedWorkID: String?
    @State private var returningFromAuthorPlayback = false
    @State private var handledActivationToken = Int.min
    @State private var activationFocusTask: Task<Void, Never>?
    @State private var selectActivationTask: Task<Void, Never>?
    @State private var acceptsSelect = false
    @State private var worksLoadCount = 0
    @State private var profileLoadCount = 0
    @State private var initialPlaybackLoading = false

    private enum AuthorPanelFocus: Hashable {
        case follow
        case loading
        case work(String)
        case retry
    }

    private enum AuthorScrollAnchor: Hashable {
        case header
        case tail
    }

    private let columns = [
        GridItem(.flexible(), spacing: 20),
        GridItem(.flexible(), spacing: 20)
    ]

    init(
        model: FeedViewModel,
        item: FeedItem,
        onClose: @escaping () -> Void,
        cache: TVAuthorPanelCache? = nil,
        activationToken: Int = 0,
        isPresented: Bool = true,
        routeIsActiveOverride: Bool? = nil,
        onRouteFocusChanged: ((String) -> Void)? = nil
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
        self.activationToken = activationToken
        self.isPresented = isPresented
        self.routeIsActiveOverride = routeIsActiveOverride
        self.onRouteFocusChanged = onRouteFocusChanged
        _cache = ObservedObject(wrappedValue: resolvedCache)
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
                .accessibilityIdentifier("doutv.author.page.frame")
        }
        .focusSection()
        .focusScope(panelFocusScope)
        .onChange(of: focused) { _, target in
            updateActivePanelRouteFocus(target)
        }
        .onExitCommand(perform: onClose)
        .task {
            if let snapshot = model.authorPlaybackExitSnapshot {
                finishAuthorPlayback(snapshot)
            }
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
            if isPresented, !returningFromAuthorPlayback {
                await focusCurrentPlaybackWork(reset: true)
            }
            persistCache()
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            Task {
                await model.reloadAfterLoginIfNeeded()
                await loadProfile()
                if model.isLoggedIn {
                    await load(reset: true)
                }
            }
        }) {
            TVLoginView(model: model, login: model.login)
        }
        .onChange(of: model.authorPlaybackExitSnapshot) { _, snapshot in
            guard let snapshot else { return }
            finishAuthorPlayback(snapshot)
        }
        .onChange(of: isPresented) { _, presented in
            if presented {
                persistCache()
                scheduleSelectActivation()
                Task {
                    await focusCurrentPlaybackWork(reset: true)
                }
            } else {
                activationFocusTask?.cancel()
                activationFocusTask = nil
                selectActivationTask?.cancel()
                selectActivationTask = nil
                acceptsSelect = false
                pendingReturnedWorkID = nil
                returningFromAuthorPlayback = false
                focused = nil
            }
        }
        .onChange(of: cache.revision) { _, _ in
            synchronizeCache()
            guard isPresented else { return }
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
                .accessibilityIdentifier("doutv.author.load-counts")
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author panel focus")
                .accessibilityValue(authorFocusStateValue)
                .accessibilityIdentifier("doutv.author.focus.state")
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author playback return state")
                .accessibilityValue(
                    [
                        "recent:\(recentWorkID ?? "none")",
                        "pending:\(pendingReturnedWorkID ?? "none")",
                        "returning:\(returningFromAuthorPlayback)",
                        "snapshot:\(model.authorPlaybackExitSnapshot != nil)"
                    ].joined(separator: ",")
                )
                .accessibilityIdentifier("doutv.author.return.state")
        }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作者详情，\(profileName)")
        .accessibilityIdentifier("doutv.author.panel")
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
        .onChange(of: pendingReturnedWorkID, initial: true) { _, id in
            handlePendingReturnedWork(id, proxy: proxy)
        }
        .onAppear {
            guard isPresented else { return }
            scheduleSelectActivation()
            if !returningFromAuthorPlayback {
                resetFocus(in: panelFocusScope)
                focused = .loading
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
            isPresented,
            handledActivationToken != token,
            !returningFromAuthorPlayback
        else {
            return
        }
        handledActivationToken = token
        activationFocusTask?.cancel()
        activationFocusTask = Task { @MainActor in
            await focusCurrentPlaybackWork(
                reset: true,
                proxy: proxy,
                token: token
            )
        }
    }

    private func handlePendingReturnedWork(
        _ id: String?,
        proxy: ScrollViewProxy
    ) {
        guard
            let id,
            works.contains(where: { $0.id == id })
        else {
            return
        }
        Task { @MainActor in
            let targetIndex = works.firstIndex(where: { $0.id == id })
            for attempt in 0..<3 {
                if let targetIndex, targetIndex >= 4 {
                    scroll(
                        proxy,
                        to: AuthorScrollAnchor.tail,
                        anchor: .bottom
                    )
                    try? await Task.sleep(for: .milliseconds(260))
                }
                scroll(
                    proxy,
                    toPreferredWorkID: id,
                    workAnchor: .center
                )
                try? await Task.sleep(
                    for: attempt == 0
                        ? .milliseconds(360)
                        : .milliseconds(180)
                )
                guard
                    !Task.isCancelled,
                    isPresented,
                    routeAllowsAuthorPanelFocus
                else {
                    return
                }
                resetFocus(in: panelFocusScope)
                try? await Task.sleep(for: .milliseconds(80))
                guard routeAllowsAuthorPanelFocus else {
                    return
                }
                focused = .work(id)
                resetFocus(in: panelFocusScope)
                try? await Task.sleep(for: .milliseconds(220))
                guard routeAllowsAuthorPanelFocus else {
                    return
                }
                if focused == .work(id) {
                    break
                }
            }
            pendingReturnedWorkID = nil
        }
    }

    #if DEBUG
    private var authorFocusStateValue: String {
        switch focused {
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
    #endif

    private var profileSection: some View {
        HStack(alignment: .center, spacing: 16) {
            TVRemoteImage(
                url: profileAvatarURL,
                loadedAccessibilityIdentifier: "doutv.author.avatar.image"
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
            .accessibilityIdentifier("doutv.author.avatar.image")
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
                    .accessibilityIdentifier("doutv.author.name")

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
                            "doutv.author.douyin-id"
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
                    maxPixel: 1_600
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
                    .accessibilityIdentifier("doutv.author.cover")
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
                    .accessibilityIdentifier("doutv.author.ip")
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
                .accessibilityIdentifier("doutv.author.signature")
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
            guard direction == .down else { return }
            focused = focusFirstWorksControl
        }
        .disabled(followBusy)
        .accessibilityIdentifier("doutv.author.follow")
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
            .accessibilityIdentifier(identifier)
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
                        "正在定位当前作品",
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
                    focused == .loading,
                    in: panelFocusScope
                )
                .accessibilityLabel("正在定位当前播放作品")
                .accessibilityHint("加载完成后焦点会移动到当前作品")
                .accessibilityIdentifier("doutv.author.current.loading")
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
                .accessibilityIdentifier("doutv.author.retry")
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
                .accessibilityIdentifier("doutv.author.retry")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, TVDesign.pageSectionSpacing)
        } else {
            LazyVGrid(
                columns: columns,
                alignment: .leading,
                spacing: 20
            ) {
                ForEach(works) { work in
                    Button {
                        play(work)
                    } label: {
                        workCard(work)
                    }
                    .id(work.id)
                    .buttonStyle(TVAuthorWorkButtonStyle())
                    .focused($focused, equals: .work(work.id))
                    .prefersDefaultFocus(
                        work.id == (
                            returningFromAuthorPlayback
                                ? recentWorkID
                                : preferredWorkID
                        ),
                        in: panelFocusScope
                    )
                    .accessibilityLabel(
                        "\(work.desc.isEmpty ? "作者作品" : work.desc)，" +
                        "\(FeedFormatting.compactCount(work.stats.digg)) 个赞" +
                        (isCurrentWork(work)
                            ? "，正在播放"
                            : (recentWorkID == work.id
                                ? "，刚刚看过"
                                : ""))
                    )
                    .accessibilityValue(
                        isCurrentWork(work)
                            ? "正在播放"
                            : (recentWorkID == work.id
                                ? "刚刚看过"
                                : "")
                    )
                    .accessibilityIdentifier("doutv.author.work")
                    .onMoveCommand { direction in
                        guard
                            direction == .up,
                            work.id == works.first?.id
                        else {
                            return
                        }
                        focused = .follow
                    }
                    .onAppear {
                        if work.id == works.last?.id, hasMore, !loading {
                            Task { await load(reset: false) }
                        }
                    }
                }
            }
            .padding(.horizontal, TVDesign.focusClearance)
            .padding(.top, 7)
            .focusSection()

            if loading {
                ProgressView()
                    .controlSize(.large)
                    .padding(.bottom, TVDesign.panelBottomInset)
            }
            Color.clear
                .frame(height: 1)
                .id(AuthorScrollAnchor.tail)
        }
    }

    private func workCard(_ work: FeedItem) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                TVRemoteImage(
                    url: work.coverURL,
                    loadedAccessibilityIdentifier: "doutv.author.work.cover"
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

                VStack {
                    HStack {
                        if recentWorkID == work.id, !isCurrentWork(work) {
                            Label(
                                "刚刚看过",
                                systemImage: "clock.arrow.circlepath"
                            )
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
                            .accessibilityHidden(true)
                        }
                        Spacer(minLength: 0)
                        if isCurrentWork(work) {
                            Label("播放中", systemImage: "play.fill")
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
                                .accessibilityHidden(true)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
            .clipShape(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .contentShape(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
        }
        // Keep both rows inside the shared 1000 pt panel for short
        // profiles while preserving a portrait media ratio.
        .aspectRatio(0.90, contentMode: .fit)
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        if reset,
           model.isRelationAuthorPlaybackLaunch(for: item) {
            guard !loading else { return }
            loading = true
            await model.retryRelationAuthorPlaybackInitialPage()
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
            } else {
                errorMessage = nil
            }
            await focusInitialWork(reset: reset)
        } catch {
            pager.showFallback(item)
            cache.worksLoaded = true
            errorMessage = works.isEmpty ? error.localizedDescription : nil
            await focusInitialWork(reset: true)
        }
    }

    private func loadProfile() async {
        await cache.profilePrefetchTask?.value
        cache.profilePrefetchTask = nil
        profile = cache.profile ?? profile
        if cache.profileLoaded {
            return
        }
        guard !profileLoading else { return }
        profileLoading = true
        profileLoadCount += 1
        profileError = nil
        defer {
            profileLoading = false
            cache.profileLoaded = true
            persistCache()
        }
        do {
            let loaded = try await model.fetchAuthorProfile(for: item)
            profile = loaded.mergingFallback(item.author)
        } catch {
            if item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            profileError = error.localizedDescription
        }
    }

    private func toggleFollow() async {
        guard !followBusy else { return }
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
            profile = current.updatingFollowStatus(wanted ? 1 : 0)
            followMessage = wanted ? "已关注" : "已取消关注"
        } catch {
            followMessage = error.localizedDescription
        }
    }

    private var preferredWorkID: String? {
        model.current?.id
    }

    private func focusInitialWork(reset: Bool) async {
        guard
            routeAllowsAuthorPanelFocus,
            !returningFromAuthorPlayback
        else {
            return
        }
        guard isAtInitialFocusAnchor else { return }
        if reset {
            resetFocus(in: panelFocusScope)
        }
        try? await Task.sleep(for: .milliseconds(220))
        guard routeAllowsAuthorPanelFocus else { return }
        guard isAtInitialFocusAnchor else { return }
        if focused != nil, !reset {
            resetFocus(in: panelFocusScope)
            return
        }
        if let preferredWorkID {
            focused = .work(preferredWorkID)
        } else {
            focused = .retry
            resetFocus(in: panelFocusScope)
        }
    }

    private var isAtInitialFocusAnchor: Bool {
        focused == nil || focused == .loading
    }

    private func synchronizeCache() {
        pager = cache.pager
        profile = cache.profile ?? profile
        profileError = cache.profileError
        errorMessage = cache.errorMessage
        initialPlaybackLoading = cache.initialPlaybackLoading
    }

    private func focusAfterPublishedLaunchStateUpdate() async {
        guard
            routeAllowsAuthorPanelFocus,
            !returningFromAuthorPlayback
        else {
            return
        }
        if initialPlaybackLoading {
            if focused == nil {
                focused = .loading
            }
            return
        }
        resetFocus(in: panelFocusScope)
        try? await Task.sleep(for: .milliseconds(120))
        guard
            !Task.isCancelled,
            routeAllowsAuthorPanelFocus,
            (
                preferredWorkID != nil
                    ? isAtInitialFocusAnchor
                    : true
            )
        else {
            return
        }
        if let preferredWorkID {
            focused = .work(preferredWorkID)
        } else {
            focused = .retry
        }
    }

    private func refreshFromCacheForActivation(_ token: Int) {
        guard handledActivationToken != token else { return }
        handledActivationToken = token
        synchronizeCache()
        Task { @MainActor in
            await focusAfterPublishedLaunchStateUpdate()
        }
    }

    private var routeAllowsAuthorPanelFocus: Bool {
        if let routeIsActiveOverride {
            return routeIsActiveOverride
        }
        if let context = model.authorPlaybackContext {
            if !context.ownsModelRoute {
                return model.isProfileOwnedAuthorPlayback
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
                || token.routeID == "route.author.playback"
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

    private func focusCurrentPlaybackWork(
        reset: Bool,
        proxy: ScrollViewProxy? = nil,
        token: Int? = nil
    ) async {
        guard !returningFromAuthorPlayback else { return }
        if reset {
            focused = .loading
            resetFocus(in: panelFocusScope)
        }
        for _ in 0..<50 {
            guard
                !Task.isCancelled,
                isPresented,
                routeAllowsAuthorPanelFocus,
                token == nil || token == activationToken
            else {
                return
            }
            if let currentID = model.current?.id,
               works.contains(where: { $0.id == currentID }) {
                if let proxy {
                    if let index = works.firstIndex(
                        where: { $0.id == currentID }
                    ), index >= 4 {
                        scroll(
                            proxy,
                            to: AuthorScrollAnchor.tail,
                            anchor: .bottom
                        )
                        try? await Task.sleep(for: .milliseconds(260))
                    }
                    scroll(
                        proxy,
                        toPreferredWorkID: currentID,
                        workAnchor: .center
                    )
                    try? await Task.sleep(for: .milliseconds(320))
                }
                guard
                    !Task.isCancelled,
                    isPresented,
                    routeAllowsAuthorPanelFocus,
                    token == nil || token == activationToken
                else {
                    return
                }
                resetFocus(in: panelFocusScope)
                try? await Task.sleep(for: .milliseconds(80))
                guard routeAllowsAuthorPanelFocus else { return }
                focused = .work(currentID)
                resetFocus(in: panelFocusScope)
                return
            }
            try? await Task.sleep(for: .milliseconds(100))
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
            scroll(proxy, to: targetID, anchor: workAnchor)
        case nil:
            scroll(proxy, to: workID, anchor: workAnchor)
        }
    }

    private func scroll<ID: Hashable>(
        _ proxy: ScrollViewProxy,
        to id: ID,
        anchor: UnitPoint
    ) {
        if reduceMotion {
            proxy.scrollTo(id, anchor: anchor)
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                proxy.scrollTo(id, anchor: anchor)
            }
        }
    }

    private func finishAuthorPlayback(
        _ snapshot: AuthorPlaybackExitSnapshot
    ) {
        let lastWatchedID = snapshot.currentID
        pager.merge(
            snapshot.items,
            cursor: snapshot.cursor,
            hasMore: snapshot.hasMore
        )
        model.consumeAuthorPlaybackExitSnapshot()
        guard
            let lastWatchedID,
            works.contains(where: { $0.id == lastWatchedID })
        else {
            recentWorkID = nil
            return
        }
        returningFromAuthorPlayback = true
        pendingReturnedWorkID = lastWatchedID
        recentWorkID = nil
        recentWorkID = lastWatchedID
        persistCache()
    }

    private func isCurrentWork(_ work: FeedItem) -> Bool {
        model.current?.id == work.id
    }

    private func scheduleSelectActivation() {
        selectActivationTask?.cancel()
        acceptsSelect = false
        selectActivationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, isPresented else { return }
            acceptsSelect = true
            selectActivationTask = nil
        }
    }

    private func play(_ work: FeedItem) {
        guard acceptsSelect, work.isPlayable else { return }
        model.beginAuthorPlayback(
            works: works,
            startID: work.id,
            authorName: profileName,
            sourceItem: item,
            cursor: pager.cursor,
            hasMore: pager.hasMore
        )
        guard model.authorPlaybackContext != nil else { return }
    }

    private var works: [FeedItem] { pager.items }
    private var hasMore: Bool { pager.hasMore }

    private func persistCache() {
        cache.pager = pager
        cache.profile = profile
        cache.profileError = profileError
        cache.followMessage = followMessage
        cache.errorMessage = errorMessage
        cache.recentWorkID = recentWorkID
        cache.worksLoadCount = worksLoadCount
        cache.profileLoadCount = profileLoadCount
        cache.initialPlaybackLoading = initialPlaybackLoading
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
