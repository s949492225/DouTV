import DouTVCore
import SwiftUI

struct TVFollowListPage: View {
    @ObservedObject var model: FeedViewModel
    let profile: FeedUserProfile
    let kind: FeedRelationKind
    let isCovered: Bool
    let routeInstanceID: UUID
    let isRouteActive: (UUID) -> Bool
    let activeRouteToken: (UUID) -> TVRouteFocusToken?
    let updateRouteFocus: (TVRouteFocusToken, String?) -> Bool
    let canRemoveFollowers: Bool
    let onAccountScopeChanged: (() -> Void)?
    let onOpenUser: (FeedRelationUser, FeedRelationListReturnState) -> Void

    @FocusState private var focused: FollowPageFocus?
    @Namespace private var pageFocusScope
    @Environment(\.resetFocus) private var resetFocus
    @State private var activeAccountScope: String
    @State private var pager = FeedRelationsPager()
    @State private var loading = false
    @State private var hasCompletedInitialLoad = false
    @State private var errorMessage: String?
    @State private var lastFocused: FollowPageFocus?
    @State private var coverFocusRestorationTarget: FollowPageFocus?
    @State private var pendingRemove: FeedRelationUser?
    @State private var removeBusy = false
    @State private var removeError: String?
    @State private var resetLoadCount = 0
    @State private var focusGeneration = 0
    @State private var focusTask: Task<Void, Never>?
    @State private var focusRestorationSettleTask: Task<Void, Never>?
    @State private var loadGeneration = 0
    @State private var accountInvalidated = false
    private enum FollowPageFocus: Hashable {
        case page
        case loading
        case user(String)
        case remove(String)
        case retry
    }

    init(
        model: FeedViewModel,
        profile: FeedUserProfile,
        kind: FeedRelationKind,
        isCovered: Bool = false,
        routeInstanceID: UUID = UUID(),
        isRouteActive: @escaping (UUID) -> Bool,
        activeRouteToken: @escaping (UUID) -> TVRouteFocusToken?,
        updateRouteFocus: @escaping (
            TVRouteFocusToken,
            String?
        ) -> Bool,
        canRemoveFollowers: Bool = false,
        onAccountScopeChanged: (() -> Void)? = nil,
        onOpenUser: @escaping (
            FeedRelationUser,
            FeedRelationListReturnState
        ) -> Void
    ) {
        self.model = model
        self.profile = profile
        self.kind = kind
        self.isCovered = isCovered
        self.routeInstanceID = routeInstanceID
        self.isRouteActive = isRouteActive
        self.activeRouteToken = activeRouteToken
        self.updateRouteFocus = updateRouteFocus
        self.canRemoveFollowers = canRemoveFollowers
        self.onAccountScopeChanged = onAccountScopeChanged
        self.onOpenUser = onOpenUser
        _activeAccountScope = State(
            initialValue: model.currentAccountCacheScope
        )
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                TVAmbientBackdrop(item: model.current)

                // Keep Menu inside the route while list focus is handed off
                // between loading, asynchronous data, and restored rows.
                if focused == .page
                    || focused == .loading
                    || (focused == nil && !loading) {
                    TVFollowListPageFocusAnchor()
                        .focused($focused, equals: .page)
                }

                VStack(spacing: 0) {
                    header
                    Divider().overlay(Color.white.opacity(0.12))
                    content
                }
                .frame(
                    width: max(
                        0,
                        proxy.size.width - TVDesign.safeAreaInset * 2
                    ),
                    height: max(
                        0,
                        proxy.size.height - TVDesign.safeAreaInset * 2
                    )
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel(pageAccessibilityLabel)
                .overlay {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(pageAccessibilityLabel)
                        .accessibilityIdentifier("doutv.follow.page")
                }
            }
            .frame(
                width: proxy.size.width,
                height: proxy.size.height
            )
        }
        .ignoresSafeArea()
        .focusSection()
        .focusScope(pageFocusScope)
        .disabled(isCovered)
        .accessibilityHidden(isCovered)
        .onAppear {
            guard !isCovered else { return }
            if !hasCompletedInitialLoad, pager.items.isEmpty {
                loading = true
            }
            scheduleCurrentFocus()
        }
        .onChange(of: focused) { _, target in
            if let coverFocusRestorationTarget {
                guard target == coverFocusRestorationTarget else { return }
                guard !isCovered else { return }
            }
            if let target {
                lastFocused = target
                updateRouteFocus(target)
            } else if !isCovered, isRouteActive(routeInstanceID) {
                scheduleCurrentFocus(delay: .milliseconds(80))
            }
        }
        .onChange(of: isCovered) { wasCovered, covered in
            focusTask?.cancel()
            if covered {
                focusRestorationSettleTask?.cancel()
                focusRestorationSettleTask = nil
                coverFocusRestorationTarget =
                    restorationFocusTarget()
                focused = nil
                return
            }
            guard wasCovered else { return }
            if accountInvalidated {
                coverFocusRestorationTarget = nil
                onAccountScopeChanged?()
                return
            }
            restoreFocusAfterCover()
        }
        .onChange(of: model.currentAccountCacheScope) { _, scope in
            handleAccountScopeChange(scope)
        }
        .task {
            await load(
                reset: true,
                initialLoadAlreadyMarked: loading
            )
        }
        .onDisappear {
            focusTask?.cancel()
            focusTask = nil
            focusRestorationSettleTask?.cancel()
            focusRestorationSettleTask = nil
        }
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Follow list page state")
                .accessibilityValue(
                    "loads:\(resetLoadCount),items:\(pager.items.count)," +
                    "cursor:\(pager.cursor.offset),hasMore:\(pager.hasMore)," +
                    "focus:\(focused.map(followPageFocusIdentifier) ?? "none")," +
                    "last:\(lastFocused.map(followPageFocusIdentifier) ?? "none")," +
                    "restore:\(coverFocusRestorationTarget.map(followPageFocusIdentifier) ?? "none")," +
                    "instance:\(routeInstanceID.uuidString)"
                )
                .accessibilityIdentifier("doutv.follow.state")
        }
        #endif
        .alert(
            "移除这位粉丝？",
            isPresented: Binding(
                get: { pendingRemove != nil },
                set: { if !$0 { pendingRemove = nil } }
            )
        ) {
            Button("移除", role: .destructive) {
                guard let user = pendingRemove else { return }
                pendingRemove = nil
                Task { await removeFollower(user) }
            }
            Button("取消", role: .cancel) {
                pendingRemove = nil
            }
        } message: {
            Text("\(pendingRemove?.name ?? "对方") 将不再关注你。")
        }
        .alert(
            "没移除成",
            isPresented: Binding(
                get: { removeError != nil },
                set: { if !$0 { removeError = nil } }
            )
        ) {
            Button("好", role: .cancel) {
                removeError = nil
            }
        } message: {
            Text(removeError ?? "请稍后重试")
        }
    }

    private var header: some View {
        HStack(spacing: TVDesign.passiveMenuTitleSpacing) {
            Image(systemName: "chevron.backward")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background {
                    TVAdaptiveGlassFill(shape: Circle())
                }
                .overlay {
                    Circle().stroke(
                        Color.white.opacity(TVDesign.glassBorderOpacity),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)
                .accessibilityLabel("返回我的，使用菜单键")
                .accessibilityIdentifier("doutv.follow.back")
            Text(headerTitle)
                .font(
                    .system(
                        size: TVDesign.pageMenuTitleSize,
                        weight: .bold
                    )
                )
                .lineLimit(1)
                .accessibilityIdentifier("doutv.follow.title")
            Spacer()
        }
        .frame(height: TVDesign.passiveMenuIndicatorSize)
        .padding(.trailing, TVDesign.pageContentInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var headerTitle: String {
        if pager.total > 0 {
            return "\(kind.title)（\(pager.items.count)/\(pager.total)）"
        }
        if loading {
            return "\(kind.title)（加载中）"
        }
        return "\(kind.title)（\(pager.items.count)）"
    }

    private var pageAccessibilityLabel: String {
        "\(profile.name)的\(kind.title)列表"
    }

    @ViewBuilder
    private var content: some View {
        if loading, pager.items.isEmpty {
            TVFollowListLoadingTarget(kind: kind)
                .focused($focused, equals: .loading)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if pager.items.isEmpty, let errorMessage {
            VStack(spacing: 18) {
                Image(systemName: "person.2.slash")
                    .font(.system(size: 46, weight: .light))
                Text(errorMessage)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 470)
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.follow.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if pager.items.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    kind == .following ? "还没有关注任何人" : "还没有粉丝",
                    systemImage: "person.2"
                )
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.follow.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(pager.items) { user in
                            HStack(spacing: 10) {
                                Button {
                                    openUser(user)
                                } label: {
                                    followRow(user)
                                }
                                .buttonStyle(TVFollowListRowStyle())
                                .frame(
                                    maxWidth: .infinity,
                                    alignment: .leading
                                )
                                .focused($focused, equals: .user(user.id))
                                .prefersDefaultFocus(
                                    coverFocusRestorationTarget
                                        == .user(user.id),
                                    in: pageFocusScope
                                )
                                .accessibilityLabel(
                                    "\(user.name)\(user.signature.isEmpty ? "" : "，\(user.signature)")"
                                )
                                .accessibilityHint("打开该作者的全屏播放页")
                                .accessibilityIdentifier("doutv.follow.user")

                                if canRemoveFollowers, kind == .followers {
                                    Button {
                                        pendingRemove = user
                                    } label: {
                                        Label(
                                            "移除",
                                            systemImage: "person.badge.minus"
                                        )
                                        .font(
                                            .system(
                                                size: TVDesign.secondarySize,
                                                weight: .semibold
                                            )
                                        )
                                        .padding(.horizontal, 16)
                                        .frame(minWidth: 96, minHeight: 64)
                                    }
                                    .buttonStyle(TVFollowInlineActionStyle())
                                    .focused(
                                        $focused,
                                        equals: .remove(user.id)
                                    )
                                    .disabled(removeBusy)
                                    .accessibilityLabel(
                                        "移除粉丝 \(user.name)"
                                    )
                                    .accessibilityIdentifier(
                                        "doutv.follow.remove"
                                    )
                                }
                            }
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .overlay(alignment: .bottom) {
                                Rectangle()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(height: 1)
                                    .padding(.horizontal, 18)
                                    .accessibilityHidden(true)
                            }
                            .onAppear {
                                if user.id == pager.items.last?.id,
                                   pager.hasMore,
                                   !loading {
                                    Task { await load(reset: false) }
                                }
                            }
                        }
                    }

                    if loading {
                        HStack(spacing: 14) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在加载更多\(kind.title)")
                                .font(
                                    .system(
                                        size: TVDesign.secondarySize,
                                        weight: .medium
                                    )
                                )
                                .foregroundStyle(TVDesign.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    } else if let errorMessage {
                        HStack(spacing: 18) {
                            Text(errorMessage)
                                .font(
                                    .system(
                                        size: TVDesign.secondarySize,
                                        weight: .medium
                                    )
                                )
                                .foregroundStyle(.orange)
                                .lineLimit(2)
                            Button("重试") {
                                Task { await load(reset: false) }
                            }
                            .buttonStyle(
                                TVFocusedButtonStyle(
                                    shape: AnyShape(Capsule())
                                )
                            )
                            .accessibilityIdentifier(
                                "doutv.follow.load-more-retry"
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else if !pager.hasMore {
                        Text("到底了")
                            .font(
                                .system(
                                    size: TVDesign.secondarySize,
                                    weight: .medium
                                )
                            )
                            .foregroundStyle(TVDesign.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                    }
                }
                .padding(.horizontal, TVDesign.pageContentInset)
                .padding(.vertical, TVDesign.pageContentInset)
            }
            .scrollIndicators(.hidden)
            .focusSection()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("doutv.follow.list")
        }
    }

    private func followRow(_ user: FeedRelationUser) -> some View {
        HStack(spacing: 16) {
            TVRemoteImage(url: user.avatar.flatMap(URL.init(string:))) {
                Circle()
                    .fill(.white.opacity(0.12))
                    .overlay {
                        Text(String(user.name.prefix(1)))
                            .font(.system(size: 28, weight: .bold))
                    }
            }
            .frame(width: 68, height: 68)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.14), lineWidth: 1)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(user.name)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .lineLimit(1)
                if !user.signature.isEmpty {
                    Text(user.signature)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load(
        reset: Bool,
        initialLoadAlreadyMarked: Bool = false
    ) async {
        let requestedScope = model.currentAccountCacheScope
        let requestGeneration = loadGeneration
        if reset {
            guard initialLoadAlreadyMarked || !loading else { return }
            resetLoadCount += 1
            pager.reset()
            errorMessage = nil
            scheduleFocus(.loading)
        } else {
            guard !loading, pager.hasMore else { return }
        }
        loading = true
        defer {
            loading = false
            if reset {
                hasCompletedInitialLoad = true
            }
        }
        do {
            let page = try await model.fetchRelationUsers(
                kind,
                for: profile,
                cursor: reset ? FeedRelationCursor() : pager.cursor
            )
            guard
                !Task.isCancelled,
                requestGeneration == loadGeneration,
                requestedScope == model.currentAccountCacheScope,
                !accountInvalidated
            else {
                return
            }
            pager.accept(page)
            errorMessage = nil
            if reset {
                if pager.items.isEmpty {
                    scheduleFocus(.retry)
                } else {
                    scheduleCurrentFocus()
                }
            }
        } catch {
            guard
                requestGeneration == loadGeneration,
                requestedScope == model.currentAccountCacheScope,
                !accountInvalidated
            else {
                return
            }
            errorMessage = error.localizedDescription
            if reset {
                scheduleFocus(.retry)
            }
        }
    }

    private func handleAccountScopeChange(_ scope: String) {
        guard scope != activeAccountScope else { return }
        activeAccountScope = scope
        guard model.accountScopeChangeInvalidatesPresentation else {
            return
        }
        loadGeneration &+= 1
        accountInvalidated = true
        pager.reset()
        loading = false
        hasCompletedInitialLoad = false
        errorMessage = "账号已切换，请返回“我的”后重试"
        focused = nil
        lastFocused = nil
        coverFocusRestorationTarget = nil
        focusRestorationSettleTask?.cancel()
        focusRestorationSettleTask = nil
        pendingRemove = nil
        removeBusy = false
        removeError = nil
        if !isCovered, isRouteActive(routeInstanceID) {
            onAccountScopeChanged?()
        }
    }

    private func removeFollower(_ user: FeedRelationUser) async {
        guard !removeBusy else { return }
        let requestedScope = model.currentAccountCacheScope
        removeBusy = true
        defer { removeBusy = false }
        do {
            try await model.removeFollower(secUid: user.secUid)
            guard
                requestedScope == model.currentAccountCacheScope,
                !accountInvalidated
            else {
                return
            }
            let removedIndex = pager.items.firstIndex {
                $0.id == user.id
            }
            pager.remove(id: user.id)
            if let removedIndex, !pager.items.isEmpty {
                let nextIndex = min(
                    removedIndex,
                    pager.items.count - 1
                )
                scheduleFocus(
                    .user(pager.items[nextIndex].id)
                )
            } else {
                scheduleFocus(.retry)
            }
        } catch {
            guard
                requestedScope == model.currentAccountCacheScope,
                !accountInvalidated
            else {
                return
            }
            removeError = error.localizedDescription
        }
    }

    private func scheduleCurrentFocus(
        delay: Duration = .zero
    ) {
        scheduleFocus(availableFocusTarget(), delay: delay)
    }

    private func restorationFocusTarget() -> FollowPageFocus {
        if let coverFocusRestorationTarget,
           isAvailable(coverFocusRestorationTarget) {
            return coverFocusRestorationTarget
        }
        if let lastFocused, isAvailable(lastFocused) {
            return lastFocused
        }
        return availableFocusTarget()
    }

    private func restoreFocusAfterCover() {
        let target = coverFocusRestorationTarget.flatMap {
            isAvailable($0) ? $0 : nil
        } ?? availableFocusTarget()
        coverFocusRestorationTarget = target
        scheduleFocus(target, delay: .milliseconds(260))
        settleFocusRestoration(on: target)
    }

    private func settleFocusRestoration(
        on target: FollowPageFocus
    ) {
        focusRestorationSettleTask?.cancel()
        focusRestorationSettleTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(320))
            for _ in 0..<6 {
                guard
                    !Task.isCancelled,
                    !isCovered,
                    isRouteActive(routeInstanceID),
                    isAvailable(target)
                else {
                    return
                }
                resetFocus(in: pageFocusScope)
                await Task.yield()
                guard
                    !Task.isCancelled,
                    !isCovered,
                    isRouteActive(routeInstanceID),
                    isAvailable(target)
                else {
                    return
                }
                focused = target
                updateRouteFocus(target)
                try? await Task.sleep(for: .milliseconds(120))
                if focused == target {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard
                        !Task.isCancelled,
                        !isCovered,
                        isRouteActive(routeInstanceID),
                        focused == target,
                        coverFocusRestorationTarget == target
                    else {
                        return
                    }
                    coverFocusRestorationTarget = nil
                    focusRestorationSettleTask = nil
                    return
                }
            }
        }
    }

    private func availableFocusTarget() -> FollowPageFocus {
        if let lastFocused, isAvailable(lastFocused) {
            return lastFocused
        }
        if let first = pager.items.first {
            return .user(first.id)
        }
        if loading {
            return .loading
        }
        return .retry
    }

    private func isAvailable(_ target: FollowPageFocus) -> Bool {
        switch target {
        case .page: return false
        case .loading:
            return loading && pager.items.isEmpty
        case .user(let id), .remove(let id):
            return pager.items.contains { $0.id == id }
        case .retry:
            return pager.items.isEmpty
        }
    }

    private func scheduleFocus(
        _ target: FollowPageFocus,
        delay: Duration = .zero
    ) {
        focusGeneration &+= 1
        let generation = focusGeneration
        focusTask?.cancel()
        focusTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            await Task.yield()
            guard
                !Task.isCancelled,
                generation == focusGeneration,
                setFocusIfRouteIsActive(target)
            else {
                return
            }
            try? await Task.sleep(for: .milliseconds(80))
            guard
                !Task.isCancelled,
                generation == focusGeneration,
                !isCovered,
                isRouteActive(routeInstanceID),
                focused == target,
                isAvailable(target)
            else {
                return
            }
            focused = nil
            await Task.yield()
            guard
                !Task.isCancelled,
                generation == focusGeneration,
                !isCovered,
                isRouteActive(routeInstanceID),
                isAvailable(target)
            else {
                return
            }
            focused = target
        }
    }

    @discardableResult
    private func setFocusIfRouteIsActive(
        _ target: FollowPageFocus
    ) -> Bool {
        guard
            !isCovered,
            isRouteActive(routeInstanceID),
            let token = activeRouteToken(routeInstanceID)
        else {
            return false
        }
        focused = target
        resetFocus(in: pageFocusScope)
        _ = updateRouteFocus(
            token,
            followPageFocusIdentifier(target)
        )
        return true
    }

    private func updateRouteFocus(_ target: FollowPageFocus) {
        guard
            let token = activeRouteToken(routeInstanceID)
        else {
            return
        }
        _ = updateRouteFocus(
            token,
            followPageFocusIdentifier(target)
        )
    }

    private func followPageFocusIdentifier(
        _ target: FollowPageFocus
    ) -> String {
        switch target {
        case .page: "page"
        case .loading: "loading"
        case .user(let id): "user.\(id)"
        case .remove(let id): "remove.\(id)"
        case .retry: "retry"
        }
    }

    private func openUser(_ user: FeedRelationUser) {
        let selectedFocus = FollowPageFocus.user(user.id)
        lastFocused = selectedFocus
        coverFocusRestorationTarget = selectedFocus
        onOpenUser(
            user,
            FeedRelationListReturnState(
                kind: kind,
                pager: pager,
                focusedUserID: user.id
            )
        )
    }
}

private struct TVFollowListPageFocusAnchor: View {
    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .accessibilityHidden(true)
    }
}

private struct TVFollowListLoadingTarget: View {
    let kind: FeedRelationKind
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        HStack(spacing: 18) {
            ProgressView()
                .controlSize(.large)
            Text("正在加载\(kind.title)")
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .foregroundStyle(
                    isFocused ? Color.white : TVDesign.secondaryText
                )
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: 560, minHeight: 96, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .leading) {
            Capsule()
                .fill(
                    isFocused
                        ? Color.white
                        : Color.white.opacity(0.16)
                )
                .frame(width: 4, height: 56)
        }
        .brightness(isFocused ? 0.08 : 0)
        .shadow(
            color: isFocused ? .white.opacity(0.14) : .clear,
            radius: 12
        )
        .focusable(interactions: .activate)
        .focusEffectDisabled()
        .animation(.easeOut(duration: 0.14), value: isFocused)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("正在加载\(kind.title)列表")
        .accessibilityIdentifier("doutv.follow.loading")
    }
}

private struct TVFollowListRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVFollowListRowBody(configuration: configuration)
    }
}

private struct TVFollowInlineActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVFollowInlineActionBody(configuration: configuration)
    }
}

private struct TVFollowInlineActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(
                .system(
                    size: TVDesign.secondarySize,
                    weight: .semibold
                )
            )
            .foregroundStyle(
                isFocused ? Color.white : TVDesign.secondaryText
            )
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(
                        isFocused
                            ? Color.white
                            : Color.white.opacity(0.18)
                    )
                    .frame(height: isFocused ? 2 : 1)
                    .padding(.horizontal, 10)
            }
            .shadow(
                color: isFocused ? .white.opacity(0.16) : .clear,
                radius: 10
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

private struct TVFollowListRowBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(
                        isFocused
                            ? Color.white
                            : Color.clear
                    )
                    .frame(width: 4, height: 58)
            }
            .shadow(
                color: isFocused ? .white.opacity(0.14) : .clear,
                radius: 10
            )
            .brightness(isFocused ? 0.08 : 0)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
