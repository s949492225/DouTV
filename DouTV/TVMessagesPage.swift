import DouTVCore
import SwiftUI

struct TVMessagesPage: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    let onOpenCurrentVideo: () -> Void
    @State private var friendAuthor: FeedRelationUser?

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            TVPageScaffold(
                accessibilityIdentifier: "doutv.messages.page.surface"
            ) {
                TVMessagesPageContent(
                    model: model,
                    isCovered: friendAuthor != nil,
                    onClose: onShowNavigation,
                    onPlay: onOpenCurrentVideo,
                    onOpenFriend: { friendAuthor = $0 }
                )
                .disabled(friendAuthor != nil)
                .accessibilityHidden(friendAuthor != nil)
                .opacity(friendAuthor == nil ? 1 : 0)
            }

            if let friendAuthor {
                GeometryReader { proxy in
                    TVAuthorPanel(
                        model: model,
                        item: friendAuthorItem(friendAuthor),
                        onClose: { self.friendAuthor = nil }
                    )
                    .frame(
                        width: min(
                            TVDesign.trailingPanelWidth,
                            max(0, proxy.size.width - TVDesign.floatingPageInset * 2)
                        ),
                        height: min(
                            TVDesign.authorPageHeight,
                            max(0, proxy.size.height - TVDesign.floatingPageInset * 2)
                        )
                    )
                    .padding(.trailing, TVDesign.floatingPageInset)
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity,
                        alignment: .trailing
                    )
                }
                .tvTrailingPanelEntrance()
                .transition(.identity)
                .zIndex(2)
            }
        }
        .preferredColorScheme(.dark)
        .overlay {
            Color.clear
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("消息页面")
                .accessibilityIdentifier("doutv.messages.page")
        }
    }

    private func friendAuthorItem(_ friend: FeedRelationUser) -> FeedItem {
        FeedItem(
            id: "messages-friend-\(friend.id)",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            cover: friend.avatar,
            author: friend.author,
            stats: FeedStats()
        )
    }
}

struct TVMessagesPageContent: View {
    @ObservedObject var model: FeedViewModel
    var isCovered = false
    let onClose: () -> Void
    let onPlay: () -> Void
    var onOpenFriend: ((FeedRelationUser) -> Void)?

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: NoticeFocus?
    @Namespace private var pageFocusScope
    @State private var items: [DouyinNoticeItem] = []
    @State private var friends: [FeedRelationUser] = []
    @State private var maxTime: Double = 0
    @State private var hasMore = false
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var openingNoticeID: String?
    @State private var markingRead = false
    @State private var selectedGroup = DouyinNoticeGroup.all
    @State private var lastFocused: NoticeFocus?
    @State private var ignoreFocusChangesUntil: TimeInterval = 0
    @State private var menuGuardUntil: TimeInterval = 0
    @State private var focusTreeGeneration = 0
    @State private var preferredFriendRestoreID: String?
    @State private var usedPrefetchedCache = false
    @State private var activeAccountScope = ""
    private let columns = [
        GridItem(.flexible(), spacing: TVDesign.controlSpacing),
        GridItem(.flexible(), spacing: TVDesign.controlSpacing)
    ]

    private enum NoticeFocus: Hashable {
        case group(DouyinNoticeGroup)
        case friend(String)
        case notice(String)
        case markRead
        case retry
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            if !friends.isEmpty {
                friendStrip
                Divider().overlay(Color.white.opacity(0.1))
            }
            groupSelector
                .disabled(retryOnlyState)
                .accessibilityHidden(retryOnlyState)
            Divider().overlay(Color.white.opacity(0.1))
            content
        }
        .focusSection()
        .focusScope(pageFocusScope)
        .defaultFocus($focused, .group(.all))
        .disabled(isCovered)
        .accessibilityHidden(isCovered)
        .onExitCommand(perform: handleMenuExit)
        .onAppear {
            guard !isCovered else { return }
            focusCurrentControl()
        }
        .onChange(of: focused) { _, target in
            if let target,
               ProcessInfo.processInfo.systemUptime
                >= ignoreFocusChangesUntil {
                lastFocused = target
            }
        }
        .onChange(of: isCovered) { wasCovered, covered in
            if covered {
                ignoreFocusChangesUntil =
                    ProcessInfo.processInfo.systemUptime + 5
                focused = nil
                return
            }
            guard wasCovered else { return }
            ignoreFocusChangesUntil =
                ProcessInfo.processInfo.systemUptime + 0.8
            menuGuardUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            if case .friend(let friendID) = lastFocused {
                preferredFriendRestoreID = friendID
            }
            focusTreeGeneration &+= 1
            focused = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(180))
                focusCurrentControl()
            }
        }
        .task(id: model.currentAccountCacheScope) {
            let scope = model.currentAccountCacheScope
            if !activeAccountScope.isEmpty,
               activeAccountScope != scope,
               !model.accountScopeChangeInvalidatesPresentation {
                activeAccountScope = scope
                return
            }
            activeAccountScope = scope
            items = []
            friends = []
            maxTime = 0
            hasMore = false
            loading = false
            usedPrefetchedCache = false
            errorMessage = nil
            focused = nil
            lastFocused = nil
            preferredFriendRestoreID = nil
            focusTreeGeneration &+= 1
            await load(reset: true)
            await loadFriends()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("消息与互动")
        .accessibilityIdentifier("doutv.messages.page.content")
        .overlay {
            Color.clear
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("消息预加载状态")
                .accessibilityValue(
                    usedPrefetchedCache ? "已预热" : "现场加载"
                )
                .accessibilityIdentifier("doutv.messages.prewarm.status")
        }
    }

    private func handleMenuExit() {
        guard ProcessInfo.processInfo.systemUptime >= menuGuardUntil else {
            return
        }
        onClose()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            TVPageMenuTitleRow(
                title: "消息与互动",
                accessibilityIdentifier: "doutv.messages.title"
            ) {
                if hasUnread {
                    Button {
                        Task { await markAllRead() }
                    } label: {
                        Label(
                            markingRead ? "正在标记" : "全部标为已读",
                            systemImage: markingRead
                                ? "clock.arrow.circlepath"
                                : "checkmark.circle"
                        )
                        .font(
                            .system(
                                size: TVDesign.secondarySize,
                                weight: .semibold
                            )
                        )
                        .padding(.horizontal, 18)
                        .frame(minHeight: 54)
                    }
                    .buttonStyle(
                        TVFocusedButtonStyle(shape: AnyShape(Capsule()))
                    )
                    .focused($focused, equals: .markRead)
                    .disabled(markingRead || loading)
                    .accessibilityIdentifier("doutv.messages.mark-read")
                }
            }
        }
        .padding(
            .trailing,
            TVDesign.panelHeaderInset + TVDesign.focusClearance
        )
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var friendStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: TVDesign.controlSpacing) {
                ForEach(friends) { friend in
                    Button {
                        onOpenFriend?(friend)
                    } label: {
                        VStack(spacing: 10) {
                            TVRemoteImage(
                                url: friend.avatar.flatMap(
                                    validatedHTTPURL
                                )
                            ) {
                                Circle()
                                    .fill(.white.opacity(0.12))
                                    .overlay {
                                        Text(String(friend.name.prefix(1)))
                                            .font(
                                                .system(
                                                    size: 30,
                                                    weight: .bold
                                                )
                                            )
                                    }
                            }
                            .frame(width: 88, height: 88)
                            .clipShape(Circle())
                            .overlay {
                                Circle().stroke(
                                    Color.white.opacity(0.16),
                                    lineWidth: 1
                                )
                            }

                            Text(friend.name)
                                .font(
                                    .system(
                                        size: TVDesign.secondarySize,
                                        weight: .semibold
                                    )
                                )
                                .lineLimit(1)
                                .frame(width: 124)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 12)
                        .frame(minWidth: 144, minHeight: 150)
                    }
                    .buttonStyle(TVMessageFriendButtonStyle())
                    .id("\(friend.id).\(focusTreeGeneration)")
                    .focused($focused, equals: .friend(friend.id))
                    .prefersDefaultFocus(
                        preferredFriendRestoreID == friend.id,
                        in: pageFocusScope
                    )
                    .accessibilityLabel("好友 \(friend.name)")
                    .accessibilityHint("打开作者主页")
                    .accessibilityIdentifier("doutv.messages.friend")
                }
            }
            .padding(
                .horizontal,
                TVDesign.panelContentInset + TVDesign.focusClearance
            )
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .focusSection()
        .onMoveCommand { direction in
            if direction == .up {
                focused = .group(selectedGroup)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("好友")
        .accessibilityIdentifier("doutv.messages.friends")
    }

    private var hasUnread: Bool {
        !items.isEmpty && items.contains { $0.hasRead != true }
    }

    private var retryOnlyState: Bool {
        items.isEmpty && errorMessage != nil && !loading
    }

    private var groupSelector: some View {
        HStack(spacing: TVDesign.controlSpacing) {
            ForEach(DouyinNoticeGroup.allCases) { group in
                Button {
                    select(group)
                } label: {
                    Text(group.title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(
                            selectedGroup == group
                                ? Color.white.opacity(0.16)
                                : Color.white.opacity(0.04),
                            in: Capsule()
                        )
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .group(group))
                .accessibilityIdentifier("doutv.messages.group.\(group.id)")
                .onMoveCommand { direction in
                    guard direction == .left || direction == .right else {
                        return
                    }
                    let groups = DouyinNoticeGroup.allCases
                    guard
                        let index = groups.firstIndex(of: group)
                    else {
                        return
                    }
                    let offset = direction == .left ? -1 : 1
                    let requested = index + offset
                    guard groups.indices.contains(requested) else {
                        return
                    }
                    focused = .group(groups[requested])
                }
            }
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, TVDesign.panelSectionSpacing)
        .focusSection()
    }

    @ViewBuilder
    private var content: some View {
        if loading, items.isEmpty {
            ProgressView("正在加载消息")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty, let errorMessage {
            VStack(spacing: 18) {
                Image(systemName: "bell.slash")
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
                .accessibilityIdentifier("doutv.messages.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if items.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    selectedGroup == .all
                        ? "还没有新消息"
                        : "暂无\(selectedGroup.title)消息",
                    systemImage: "bell"
                )
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.messages.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(
                    columns: columns,
                    alignment: .leading,
                    spacing: TVDesign.controlSpacing
                ) {
                    ForEach(items) { notice in
                        noticeEntry(notice)
                            .onAppear {
                                if notice.id == items.last?.id, hasMore, !loading {
                                    Task { await load(reset: false) }
                                }
                            }
                    }

                    if loading || openingNoticeID != nil {
                        ProgressView()
                            .controlSize(.large)
                            .padding(.vertical, 20)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(.orange)
                            .padding(.vertical, 20)
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.vertical, TVDesign.panelSectionSpacing)
            }
            .scrollIndicators(.hidden)
            .focusSection()
            .onMoveCommand { direction in
                if direction == .up {
                    focused = .group(selectedGroup)
                }
            }
        }
    }

    @ViewBuilder
    private func noticeEntry(_ notice: DouyinNoticeItem) -> some View {
        if let awemeID = notice.awemeID, !awemeID.isEmpty {
            Button {
                Task { await open(notice) }
            } label: {
                noticeRow(notice)
            }
            .buttonStyle(TVMessageRowButtonStyle())
            .focused($focused, equals: .notice(notice.id))
            .disabled(openingNoticeID != nil)
            .accessibilityLabel(noticeAccessibilityLabel(notice))
            .accessibilityHint("打开相关作品")
            .accessibilityIdentifier("doutv.messages.item")
        } else {
            noticeRow(notice)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.white.opacity(0.035))
                )
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("doutv.messages.item")
        }
    }

    private func noticeRow(_ notice: DouyinNoticeItem) -> some View {
        HStack(alignment: .top, spacing: 15) {
            TVRemoteImage(url: notice.avatar.flatMap(validatedHTTPURL)) {
                Circle()
                    .fill(.white.opacity(0.12))
                    .overlay {
                        Image(systemName: noticeIcon(notice.type))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 9) {
                    if notice.hasRead == false {
                        Circle()
                            .fill(TVDesign.accent)
                            .frame(width: 8, height: 8)
                            .accessibilityLabel("未读")
                    }
                    if !notice.name.isEmpty {
                        Text(notice.name)
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .lineLimit(1)
                    }
                    Text(notice.action)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .lineLimit(1)
                }
                if !notice.detail.isEmpty {
                    Text(notice.detail)
                        .font(.system(size: TVDesign.bodySize, weight: .regular))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let cover = notice.cover ?? notice.images?.first {
                TVRemoteImage(url: validatedHTTPURL(cover)) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.white.opacity(0.08))
                }
                .frame(width: 122, height: 86)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }

    private func open(_ notice: DouyinNoticeItem) async {
        guard openingNoticeID == nil else { return }
        let requestedScope = model.currentAccountCacheScope
        openingNoticeID = notice.id
        defer { openingNoticeID = nil }
        do {
            let item = try await model.fetchNoticeVideo(notice)
            guard requestedScope == model.currentAccountCacheScope else {
                return
            }
            model.playSingleNoticeVideo(item)
            onPlay()
        } catch {
            guard requestedScope == model.currentAccountCacheScope else {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        let requestedGroup = selectedGroup
        let cacheScope = model.isLoggedIn
            ? model.currentAccountCacheScope
            : "guest"
        if reset {
            guard !loading else { return }
            loading = true
            errorMessage = nil
            await TVMessagePrewarm.shared.prefetch(model: model)
            guard
                !Task.isCancelled,
                cacheScope == (
                    model.isLoggedIn
                        ? model.currentAccountCacheScope
                        : "guest"
                )
            else {
                return
            }
            if let cached = TVMessagesMemory.shared.entry(
                scope: cacheScope,
                group: requestedGroup
            ) {
                usedPrefetchedCache = true
                items = cached.items
                maxTime = cached.maxTime
                hasMore = cached.hasMore
            } else {
                usedPrefetchedCache = false
                items = []
                maxTime = 0
                hasMore = false
            }
        } else {
            loading = true
        }
        defer {
            loading = false
            if items.isEmpty {
                Task { @MainActor in
                    await focusRetry()
                }
            }
        }
        do {
            let page = try await model.fetchNotices(
                group: requestedGroup,
                maxTime: reset ? 0 : maxTime
            )
            guard !Task.isCancelled else { return }
            let activeScope = model.isLoggedIn
                ? model.currentAccountCacheScope
                : "guest"
            guard
                requestedGroup == selectedGroup,
                cacheScope == activeScope
            else {
                return
            }
            var seen = Set(items.map(\.id))
            items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            maxTime = page.maxTime
            hasMore = page.hasMore
            errorMessage = nil
            if items.isEmpty {
                TVMessagesMemory.shared.remove(
                    scope: cacheScope,
                    group: requestedGroup
                )
            } else {
                TVMessagesMemory.shared.store(
                    scope: cacheScope,
                    group: requestedGroup,
                    items: items,
                    maxTime: maxTime,
                    hasMore: hasMore
                )
            }
        } catch {
            let activeScope = model.isLoggedIn
                ? model.currentAccountCacheScope
                : "guest"
            guard cacheScope == activeScope else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func loadFriends() async {
        guard model.isLoggedIn, friends.isEmpty else {
            if !model.isLoggedIn {
                friends = []
            }
            return
        }
        let scope = model.currentAccountCacheScope
        if let cached = TVMessagePrewarm.shared.friends(scope: scope) {
            friends = cached
            return
        }
        if model.accountProfile == nil {
            await model.loadAccountProfile()
        }
        guard
            !Task.isCancelled,
            model.isLoggedIn,
            model.currentAccountCacheScope == scope
        else {
            return
        }
        guard let profile = model.accountProfile else { return }
        do {
            let page = try await model.fetchRelationUsers(
                .following,
                for: profile
            )
            guard
                !Task.isCancelled,
                model.isLoggedIn,
                model.currentAccountCacheScope == scope
            else {
                return
            }
            friends = Array(page.items.prefix(20))
            TVMessagePrewarm.shared.storeFriends(
                friends,
                scope: scope
            )
        } catch {
            guard model.currentAccountCacheScope == scope else {
                return
            }
            friends = []
        }
    }

    private func focusCurrentControl() {
        let target = lastFocused ?? .group(selectedGroup)
        Task { @MainActor in
            for _ in 0..<4 {
                guard !isCovered else { return }
                resetFocus(in: pageFocusScope)
                await Task.yield()
                guard !isCovered else { return }
                focused = target
                try? await Task.sleep(for: .milliseconds(100))
                if focused == target {
                    preferredFriendRestoreID = nil
                    return
                }
            }
        }
    }

    private func focusRetry() async {
        try? await Task.sleep(for: .milliseconds(220))
        guard !Task.isCancelled, !isCovered, items.isEmpty else {
            return
        }
        focused = .retry
        resetFocus(in: pageFocusScope)
    }

    private func select(_ group: DouyinNoticeGroup) {
        guard group != selectedGroup, !loading else { return }
        selectedGroup = group
        items = []
        maxTime = 0
        hasMore = false
        errorMessage = nil
        Task { await load(reset: true) }
    }

    private func markAllRead() async {
        guard !markingRead else { return }
        let requestedScope = model.currentAccountCacheScope
        markingRead = true
        defer { markingRead = false }
        do {
            let page = try await model.fetchNotices(
                group: selectedGroup,
                markRead: true
            )
            guard requestedScope == model.currentAccountCacheScope else {
                return
            }
            var seen = Set<String>()
            items = page.items.filter {
                seen.insert($0.id).inserted
            }
            maxTime = page.maxTime
            hasMore = page.hasMore
            errorMessage = nil
            model.showToast("当前消息已标为已读")
        } catch {
            guard requestedScope == model.currentAccountCacheScope else {
                return
            }
            errorMessage = error.localizedDescription
        }
    }

    private func noticeAccessibilityLabel(_ notice: DouyinNoticeItem) -> String {
        [notice.name, notice.action, notice.detail]
            .filter { !$0.isEmpty }
            .joined(separator: "，")
    }

    private func noticeIcon(_ type: Int) -> String {
        switch type {
        case 31, 45: "text.bubble.fill"
        case 41: "heart.fill"
        case 33, 98: "person.badge.plus"
        default: "bell.fill"
        }
    }

    private func validatedHTTPURL(_ raw: String) -> URL? {
        guard
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return url
    }
}

@MainActor
final class TVMessagesMemory {
    struct Entry {
        let items: [DouyinNoticeItem]
        let maxTime: Double
        let hasMore: Bool
    }

    static let shared = TVMessagesMemory()

    private var entries: [String: Entry] = [:]
    private var order: [String] = []
    private let limit = 12

    func entry(
        scope: String,
        group: DouyinNoticeGroup
    ) -> Entry? {
        entries[key(scope: scope, group: group)]
    }

    func store(
        scope: String,
        group: DouyinNoticeGroup,
        items: [DouyinNoticeItem],
        maxTime: Double,
        hasMore: Bool
    ) {
        let key = key(scope: scope, group: group)
        entries[key] = Entry(
            items: items,
            maxTime: maxTime,
            hasMore: hasMore
        )
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > limit {
            entries[order.removeFirst()] = nil
        }
    }

    func remove(
        scope: String,
        group: DouyinNoticeGroup
    ) {
        let key = key(scope: scope, group: group)
        entries[key] = nil
        order.removeAll { $0 == key }
    }

    func removeAll(scope: String) {
        let prefix = "\(scope)|"
        let keys = entries.keys.filter { $0.hasPrefix(prefix) }
        for key in keys {
            entries[key] = nil
        }
        order.removeAll { $0.hasPrefix(prefix) }
    }

    private func key(
        scope: String,
        group: DouyinNoticeGroup
    ) -> String {
        "\(scope)|\(group.rawValue)"
    }
}

/// Starts the read-only Messages work while the feed is already visible.
/// DouDuo keeps its private-message web session warm at the same point; the
/// tvOS product surface is Messages plus friends, so those are the data and
/// artwork resources preloaded here.
@MainActor
final class TVMessagePrewarm {
    static let shared = TVMessagePrewarm()

    private struct FriendEntry {
        let items: [FeedRelationUser]
        let storedAt: Date
    }

    private var friendsByScope: [String: FriendEntry] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]

    func friends(scope: String) -> [FeedRelationUser]? {
        guard
            let entry = friendsByScope[scope],
            Date().timeIntervalSince(entry.storedAt) < 300
        else {
            return nil
        }
        return entry.items
    }

    func storeFriends(
        _ friends: [FeedRelationUser],
        scope: String
    ) {
        friendsByScope[scope] = FriendEntry(
            items: friends,
            storedAt: Date()
        )
        if friendsByScope.count > 8 {
            friendsByScope = friendsByScope.filter {
                Date().timeIntervalSince($0.value.storedAt) < 300
            }
        }
    }

    func invalidate(scope: String) {
        tasks[scope]?.cancel()
        tasks[scope] = nil
        friendsByScope[scope] = nil
    }

    func prefetch(model: FeedViewModel) async {
        let scope = model.currentAccountCacheScope
        if let running = tasks[scope] {
            await running.value
            return
        }
        let task = Task { @MainActor [weak self, weak model] in
            guard let self, let model else { return }
            await self.read(model: model, scope: scope)
        }
        tasks[scope] = task
        await task.value
        tasks[scope] = nil
    }

    private func read(model: FeedViewModel, scope: String) async {
        do {
            let page = try await model.fetchNotices(group: .all)
            guard !Task.isCancelled else { return }
            guard
                model.currentAccountCacheScope == scope
                    || (scope == "guest" && !model.isLoggedIn)
            else {
                return
            }
            TVMessagesMemory.shared.store(
                scope: scope,
                group: .all,
                items: page.items,
                maxTime: page.maxTime,
                hasMore: page.hasMore
            )
            await preloadArtwork(
                page.items.prefix(8).flatMap {
                    [$0.avatar, $0.cover]
                }
            )
        } catch {
            // Friends can still be useful when the notice feed is unavailable.
        }

        guard
            model.isLoggedIn,
            !Task.isCancelled,
            model.currentAccountCacheScope == scope
        else {
            return
        }
        if model.accountProfile == nil {
            await model.loadAccountProfile()
        }
        guard
            !Task.isCancelled,
            model.currentAccountCacheScope == scope,
            let profile = model.accountProfile
        else {
            return
        }
        do {
            let page = try await model.fetchRelationUsers(
                .following,
                for: profile
            )
            guard
                !Task.isCancelled,
                model.currentAccountCacheScope == scope
            else {
                return
            }
            let friends = Array(page.items.prefix(20))
            storeFriends(friends, scope: scope)
            await preloadArtwork(friends.map(\.avatar))
        } catch {
            return
        }
    }

    private func preloadArtwork<S: Sequence>(
        _ values: S
    ) async where S.Element == String? {
        var seen = Set<URL>()
        for raw in values {
            guard !Task.isCancelled else { return }
            guard
                let raw,
                let url = URL(string: raw),
                ["http", "https"].contains(
                    url.scheme?.lowercased() ?? ""
                ),
                seen.insert(url).inserted
            else {
                continue
            }
            _ = await TVImageCache.shared.load(url, maxPixel: 480)
        }
    }
}

private struct TVMessageRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVMessageRowButtonBody(configuration: configuration)
    }
}

private struct TVMessageFriendButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVMessageFriendButtonBody(configuration: configuration)
    }
}

private struct TVMessageFriendButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                isFocused
                    ? Color.white.opacity(0.14)
                    : Color.white.opacity(0.035),
                in: RoundedRectangle(
                    cornerRadius: 24,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .tvStrokeInside(
                        isFocused
                            ? Color.white
                            : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.025 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.18) : .clear,
                radius: 12
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct TVMessageRowButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isFocused ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.012 : 1)
            .shadow(color: isFocused ? .white.opacity(0.18) : .clear, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
