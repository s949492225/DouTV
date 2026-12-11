import DouTVCore
import SwiftUI

@MainActor
final class TVAuthorPanelCache: ObservableObject {
    let authorKey: String
    let accountScope: String
    var pager: AuthorWorksPager
    var relatedPager = AuthorWorksPager()
    var contentModeRawValue = "作品"
    var profile: FeedUserProfile?
    var profileError: String?
    var followMessage: String?
    var errorMessage: String?
    var worksNeedsLogin = false
    var recentWorkID: String?
    var worksLoaded: Bool
    var relatedLoaded = false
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
    @State private var relatedPager = AuthorWorksPager()
    @State private var contentMode = AuthorContentMode.works
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var worksNeedsLogin = false
    @State private var profile: FeedUserProfile?
    @State private var profileLoading = false
    @State private var profileError: String?
    @State private var followBusy = false
    @State private var followMessage: String?
    @State private var showLogin = false
    @State private var awaitingAuthorPlaybackExit = false
    @State private var recentWorkID: String?
    @State private var panelGeneration = 0
    @State private var handledActivationToken = Int.min
    @State private var activationFocusTask: Task<Void, Never>?
    @State private var selectActivationTask: Task<Void, Never>?
    @State private var acceptsSelect = false
    @State private var worksLoadCount = 0
    @State private var profileLoadCount = 0
    @State private var initialPlaybackLoading = false

    private enum AuthorPanelFocus: Hashable {
        case follow
        case contentMode(AuthorContentMode)
        case loading
        case loginWorks
        case work(String)
        case retry
    }

    private enum AuthorContentMode: String, CaseIterable, Hashable, Identifiable {
        case works = "作品"
        case related = "相关"

        var id: Self { self }

        var accessibilityKey: String {
            switch self {
            case .works:
                "works"
            case .related:
                "related"
            }
        }
    }

    private enum AuthorScrollAnchor: Hashable {
        case header
    }

    private let columns = [
        GridItem(.flexible(), spacing: TVDesign.controlSpacing),
        GridItem(.flexible(), spacing: TVDesign.controlSpacing)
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
        _relatedPager = State(initialValue: resolvedCache.relatedPager)
        _contentMode = State(initialValue: .works)
        _errorMessage = State(initialValue: resolvedCache.errorMessage)
        _worksNeedsLogin = State(
            initialValue: resolvedCache.worksNeedsLogin
        )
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
        .id(panelGeneration)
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
            await cache.worksPrefetchTask?.value
            synchronizeCache()
            if profile == nil, item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            if !cache.profileLoaded {
                await loadProfile()
            }
            let hasCachedContent = contentMode == .works
                ? cache.worksLoaded
                : cache.relatedLoaded
            if !hasCachedContent {
                await load(reset: true)
            }
            if isPresented {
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
            guard
                awaitingAuthorPlaybackExit,
                let snapshot
            else {
                return
            }
            awaitingAuthorPlaybackExit = false
            finishAuthorPlayback(snapshot)
        }
        .onChange(of: isPresented) { _, presented in
            if presented {
                contentMode = .works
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
        }
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作者详情，\(profileName)")
        .accessibilityIdentifier("doutv.author.panel")
    }

    private var authorPanelScroll: some View {
        ScrollViewReader { proxy in
            authorPanelScrollView(proxy: proxy)
        }
    }

    private func authorPanelScrollView(
        proxy: ScrollViewProxy
    ) -> some View {
        ScrollView {
            authorPanelContent
        }
        .scrollIndicators(.hidden)
        .id("author-scroll-\(recentWorkID ?? "initial")")
        .onChange(of: activationToken, initial: true) { _, token in
            handleActivationToken(token, proxy: proxy)
        }
        .onChange(of: recentWorkID) { _, id in
            handleRecentWorkChange(id, proxy: proxy)
        }
        .onAppear {
            guard isPresented else { return }
            scheduleSelectActivation()
            resetFocus(in: panelFocusScope)
            focused = .loading
        }
    }

    private var authorPanelContent: some View {
        VStack(spacing: TVDesign.controlSpacing) {
            profileSection
                .id(AuthorScrollAnchor.header)
            stats
            profileBioSection
            worksHeader
            worksContent
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.bottom, TVDesign.panelBottomInset)
    }

    private func handleActivationToken(
        _ token: Int,
        proxy: ScrollViewProxy
    ) {
        guard
            isPresented,
            handledActivationToken != token
        else {
            return
        }
        handledActivationToken = token
        contentMode = .works
        activationFocusTask?.cancel()
        activationFocusTask = Task { @MainActor in
            await focusCurrentPlaybackWork(
                reset: true,
                proxy: proxy,
                token: token
            )
        }
    }

    private func handleRecentWorkChange(
        _ id: String?,
        proxy: ScrollViewProxy
    ) {
        guard
            let id,
            works.contains(where: { $0.id == id })
        else {
            return
        }
        scroll(
            proxy,
            toPreferredWorkID: id,
            workAnchor: .center
        )
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(360))
            guard routeAllowsAuthorPanelFocus else {
                return
            }
            resetFocus(in: panelFocusScope)
            try? await Task.sleep(for: .milliseconds(80))
            focused = .work(id)
            resetFocus(in: panelFocusScope)
        }
    }

    #if DEBUG
    private var authorFocusStateValue: String {
        switch focused {
        case .follow:
            "follow"
        case .contentMode(let mode):
            "content.mode.\(mode.rawValue)"
        case .loading:
            "loading"
        case .loginWorks:
            "login.works"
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
        .padding(.vertical, 4)
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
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
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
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
            .padding(
                .horizontal,
                TVDesign.panelContentInset + TVDesign.focusClearance
            )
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
        .padding(.top, 12)
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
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
            focused = .contentMode(.works)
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

    private var worksHeader: some View {
        HStack(spacing: 26) {
            ForEach(AuthorContentMode.allCases) { mode in
                Button {
                    selectContentMode(mode)
                } label: {
                    VStack(spacing: 7) {
                        Text(mode.rawValue)
                            .font(
                                .system(
                                    size: TVDesign.bodySize,
                                    weight: .semibold
                                )
                            )
                        Capsule()
                            .fill(
                                contentMode == mode
                                    ? Color.white
                                    : Color.clear
                            )
                            .frame(width: 28, height: 4)
                    }
                    .frame(minWidth: 72, minHeight: 64, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(
                    TVAuthorContentModeButtonStyle(
                        isSelected: contentMode == mode
                    )
                )
                .focused($focused, equals: .contentMode(mode))
                .onMoveCommand { direction in
                    switch (mode, direction) {
                    case (.works, .right):
                        focused = .contentMode(.related)
                    case (.related, .left):
                        focused = .contentMode(.works)
                    case (_, .up):
                        focused = .follow
                    case (_, .down):
                        if let first = works.first {
                            focused = .work(first.id)
                        }
                    default:
                        return
                    }
                }
                .accessibilityLabel("内容模式 \(mode.rawValue)")
                .accessibilityValue(
                    contentMode == mode ? "已选择" : "未选择"
                )
                .accessibilityHint(
                    contentMode == mode ? "当前已选择" : "按下切换显示"
                )
                .accessibilityIdentifier(
                    "doutv.author.mode.\(mode.accessibilityKey)"
                )
            }
            Spacer()
            if contentMode == .works, worksNeedsLogin, !model.isLoggedIn {
                Button("登录查看全部作品") {
                    showLogin = true
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .loginWorks)
                .accessibilityIdentifier("doutv.author.login")
            }
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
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
                    contentMode == .works ? "暂无公开作品" : "暂无相关推荐",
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
                spacing: 18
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
                        work.id == preferredWorkID,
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
                    .onAppear {
                        if work.id == works.last?.id, hasMore, !loading {
                            Task { await load(reset: false) }
                        }
                    }
                }
            }
            .padding(
                .horizontal,
                TVDesign.panelContentInset
                    + TVDesign.focusClearance
            )
            .padding(.top, 7)
            .focusSection()

            if loading {
                ProgressView()
                    .controlSize(.large)
                    .padding(.bottom, TVDesign.panelBottomInset)
            }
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
        let requestedMode = contentMode
        if reset,
           requestedMode == .works,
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
            if requestedMode == .works {
                worksLoadCount += 1
                let seed = model.authorPanelSeed(for: item)?.items ?? []
                pager.reset()
                if !seed.isEmpty {
                    pager.merge(seed)
                }
            } else {
                relatedPager.reset()
            }
            errorMessage = nil
            worksNeedsLogin = false
        }
        loading = true
        defer {
            loading = false
            persistCache()
        }

        do {
            var requestedCursor = reset
                ? "0"
                : (requestedMode == .works ? pager.cursor : "0")
            var pagesFetched = 0
            var freshPlayableCount = 0
            var lastNextCursor = requestedCursor
            var lastPageHasMore = false

            while true {
                let page: FeedPage
                if requestedMode == .works {
                    page = try await model.fetchAuthorWorks(
                        for: item,
                        cursor: requestedCursor
                    )
                } else {
                    page = try await model.fetchRelatedVideos(for: item)
                }
                guard requestedMode == contentMode else { return }
                pagesFetched += 1
                let acceptedPage = requestedMode == .works
                    ? FeedPage(
                        status: page.status,
                        items: page.items.filter {
                            item.author.matchesAuthor(of: $0)
                        },
                        hasMore: page.hasMore,
                        message: page.message,
                        cursor: page.cursor
                    )
                    : page
                let accepted: Int
                if requestedMode == .works {
                    accepted = pager.accept(acceptedPage)
                    cache.worksLoaded = true
                } else {
                    accepted = relatedPager.accept(acceptedPage)
                    cache.relatedLoaded = true
                }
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
            worksNeedsLogin = false
            await focusInitialWork(reset: reset)
        } catch {
            guard requestedMode == contentMode else { return }
            if requestedMode == .works {
                pager.showFallback(item)
                worksNeedsLogin = !model.isLoggedIn && isAccessDenied(error)
                cache.worksLoaded = true
            } else {
                cache.relatedLoaded = true
            }
            errorMessage = activeItems.isEmpty ? error.localizedDescription : nil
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

    private func focusInitialControl() async {
        for _ in 0..<20 where works.isEmpty {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard routeAllowsAuthorPanelFocus else { return }
        guard isAtInitialFocusAnchor else { return }
        resetFocus(in: panelFocusScope)
        try? await Task.sleep(for: .milliseconds(120))
        guard routeAllowsAuthorPanelFocus else { return }
        if let preferredWorkID {
            guard isAtInitialFocusAnchor else { return }
            focused = .work(preferredWorkID)
        } else if initialPlaybackLoading {
            if isAtInitialFocusAnchor {
                focused = .loading
            }
        } else {
            focused = .retry
            resetFocus(in: panelFocusScope)
        }
    }

    private var preferredWorkID: String? {
        model.current?.id
    }

    private func focusInitialWork(reset: Bool) async {
        guard routeAllowsAuthorPanelFocus else { return }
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
        relatedPager = cache.relatedPager
        profile = cache.profile ?? profile
        profileError = cache.profileError
        worksNeedsLogin = cache.worksNeedsLogin
        errorMessage = cache.errorMessage
        initialPlaybackLoading = cache.initialPlaybackLoading
    }

    private func focusAfterPublishedLaunchStateUpdate() async {
        guard routeAllowsAuthorPanelFocus else { return }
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
        contentMode = .works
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
        case .contentMode(let mode):
            "content.mode.\(mode.rawValue)"
        case .loading:
            "loading"
        case .loginWorks:
            "login.works"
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
        if contentMode == .works, snapshot.isAuthorScoped {
            pager.merge(
                snapshot.items,
                cursor: snapshot.cursor,
                hasMore: snapshot.hasMore
            )
        } else {
            relatedPager.merge(snapshot.items)
        }
        model.consumeAuthorPlaybackExitSnapshot()
        recentWorkID = nil
        recentWorkID = lastWatchedID
        persistCache()
        panelGeneration &+= 1
        guard
            let lastWatchedID,
            activeItems.contains(where: { $0.id == lastWatchedID })
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard
                model.authorPlaybackContext == nil,
                routeAllowsAuthorPanelFocus
            else {
                return
            }
            resetFocus(in: panelFocusScope)
            try? await Task.sleep(for: .milliseconds(100))
            guard routeAllowsAuthorPanelFocus else { return }
            focused = .work(lastWatchedID)
            resetFocus(in: panelFocusScope)
        }
    }

    private func isCurrentWork(_ work: FeedItem) -> Bool {
        model.current?.id == work.id
    }

    private func isAccessDenied(_ error: Error) -> Bool {
        guard let error = error as? DouyinClientError else { return false }
        switch error {
        case .blocked(let status):
            return status == 200 || status == 403
        case .actionDenied(let reason):
            return reason.contains("登录")
        case .timeout, .emptyFeed, .malformedResponse,
             .searchVerificationRequired, .network:
            return false
        }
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
            works: activeItems,
            startID: work.id,
            authorName: profileName,
            sourceItem: contentMode == .works ? item : nil,
            cursor: contentMode == .works ? pager.cursor : "0",
            hasMore: contentMode == .works && pager.hasMore
        )
        guard model.authorPlaybackContext != nil else { return }
        awaitingAuthorPlaybackExit = true
    }

    private func selectContentMode(_ mode: AuthorContentMode) {
        guard mode != contentMode, !loading else { return }
        contentMode = mode
        errorMessage = nil
        worksNeedsLogin = false
        persistCache()
        Task { await load(reset: true) }
    }

    private var works: [FeedItem] { activeItems }
    private var activeItems: [FeedItem] {
        contentMode == .works ? pager.items : relatedPager.items
    }
    private var hasMore: Bool {
        contentMode == .works ? pager.hasMore : relatedPager.hasMore
    }

    private func persistCache() {
        cache.pager = pager
        cache.relatedPager = relatedPager
        cache.contentModeRawValue = contentMode.rawValue
        cache.profile = profile
        cache.profileError = profileError
        cache.followMessage = followMessage
        cache.errorMessage = errorMessage
        cache.worksNeedsLogin = worksNeedsLogin
        cache.recentWorkID = recentWorkID
        cache.worksLoadCount = worksLoadCount
        cache.profileLoadCount = profileLoadCount
        cache.initialPlaybackLoading = initialPlaybackLoading
    }
}

private struct TVAuthorContentModeButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVAuthorContentModeButtonBody(
            configuration: configuration,
            isSelected: isSelected
        )
    }
}

private struct TVAuthorContentModeButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(
                Color.white.opacity(
                    isFocused || isSelected ? 1 : 0.68
                )
            )
            .brightness(isFocused ? 0.08 : 0)
            .scaleEffect(isFocused ? 1.055 : 1, anchor: .leading)
            .shadow(
                color: isFocused
                    ? .black.opacity(0.58)
                    : .clear,
                radius: 14,
                y: 5
            )
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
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
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.32) : .black.opacity(0.35),
                radius: isFocused ? 18 : 8,
                y: isFocused ? 0 : 4
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVAuthorStatButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVAuthorStatButtonBody(configuration: configuration)
    }
}

private struct TVAuthorStatButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isFocused ? Color.white.opacity(0.14) : Color.clear)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white.opacity(0.9) : Color.clear,
                        lineWidth: 2
                    )
            }
            .scaleEffect(isFocused ? 1.03 : 1)
            .shadow(color: isFocused ? .white.opacity(0.16) : .clear, radius: 10)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
