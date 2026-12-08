import DouTVCore
import SwiftUI

struct TVProfileScreen: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    let onOpenCurrentVideo: () -> Void
    @State private var showLogin = false
    @State private var confirmLogout = false
    @State private var showCollections = false
    @State private var showNotices = false
    @State private var relationTarget: RelationTarget?
    @State private var relationAuthorItem: FeedItem?
    @State private var navigationReopenBlockedUntil: TimeInterval = 0
    @FocusState private var focused: ProfileFocus?

    private enum ProfileFocus: Hashable {
        case login
        case continueWatching
        case relation(FeedRelationKind)
        case collectionTopics
        case notices
        case libraryAction(DouyinLibraryKind)
        case libraryItem(DouyinLibraryKind, String)
        case libraryLoadMore(DouyinLibraryKind)
        case watchLaterToggle
        case logout
    }

    private struct RelationTarget: Identifiable {
        let id = UUID()
        let kind: FeedRelationKind
        let profile: FeedUserProfile
    }

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            TVPageGlassScaffold(
                accessibilityIdentifier: "doutv.profile.page.surface"
            ) {
                VStack(
                    alignment: .leading,
                    spacing: TVDesign.moduleSpacing
                ) {
                    profileHeader

                    ScrollView {
                        VStack(
                            alignment: .leading,
                            spacing: TVDesign.shelfSpacing
                        ) {
                            if model.isLoggedIn {
                                profileQuickActions
                            }
                            continueShelf
                            libraryShelves
                        }
                        .padding(.top, TVDesign.pageSectionSpacing)
                        .padding(.bottom, 24)
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                    }
                    .scrollIndicators(.hidden)
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topLeading
                )
            }
            .disabled(profileOverlayVisible)
            .accessibilityHidden(profileOverlayVisible)
            .opacity(
                relationTarget == nil && relationAuthorItem == nil ? 1 : 0
            )

            if showNotices {
                floatingPage(
                    width: TVDesign.noticesPageWidth,
                    height: TVDesign.noticesPageHeight
                ) {
                    TVNoticesPanel(
                        model: model,
                        onClose: closeNotices,
                        onPlay: openNoticePlayback
                    )
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(18)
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
        }
        .preferredColorScheme(.dark)
        .defaultFocus($focused, defaultFocus)
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            Task {
                await model.reloadAfterLoginIfNeeded()
                await model.loadProfileLibraries(force: true)
            }
        }) {
            TVLoginView(model: model, login: model.login)
        }
        .task(id: model.isLoggedIn) {
            if model.isLoggedIn {
                await model.loadAccountProfile()
                await model.loadProfileLibraries()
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
    }

    private var profileOverlayVisible: Bool {
        showNotices
            || showCollections
            || relationTarget != nil
            || relationAuthorItem != nil
    }

    private func handleMenuExit() {
        if relationAuthorItem != nil {
            closeRelationAuthor()
            return
        }
        if relationTarget != nil {
            closeRelations()
            return
        }
        if showCollections {
            closeCollections()
            return
        }
        if showNotices {
            closeNotices()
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
                    isCovered: relationAuthorItem != nil,
                    canRemoveFollowers: target.kind == .followers,
                    onClose: closeRelations,
                    onOpenUser: openRelationUser
                )
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
            .opacity(relationAuthorItem == nil ? 1 : 0)
            .zIndex(20)
        }

        if let authorItem = relationAuthorItem {
            floatingPage(
                width: TVDesign.authorPageWidth,
                height: TVDesign.authorPageHeight
            ) {
                TVAuthorPanel(
                    model: model,
                    item: authorItem,
                    onClose: closeRelationAuthor
                )
            }
            .transition(.opacity.combined(with: .scale(scale: 0.97)))
            .zIndex(21)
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
                .accessibilityLabel("尚未登录，登录抖音")
                .accessibilityHint("打开扫码登录")
                .accessibilityIdentifier("profile.login")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile.header")
    }

    private var profileHeaderContent: some View {
        HStack(alignment: .top, spacing: 24) {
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
                    Image(systemName: model.isLoggedIn ? "person.fill" : "person")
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
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                    .accessibilityIdentifier("profile.header.title")
                Text(profileSubtitle)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)

                if model.isLoggedIn, let profile = model.accountProfile {
                    HStack(spacing: TVDesign.controlSpacing) {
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
                        Spacer(minLength: 20)
                        logoutButton
                    }
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer()
            if !model.isLoggedIn {
                Image(systemName: "chevron.right")
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
                    .accessibilityHidden(true)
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
            relationTarget = RelationTarget(kind: kind, profile: profile)
        } label: {
            HStack(spacing: 8) {
                Text(FeedFormatting.compactCount(value))
                    .font(.system(size: TVDesign.secondarySize, weight: .bold))
                Text(kind.title)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .padding(.horizontal, 20)
            .frame(minWidth: 180, minHeight: 64)
        }
        .buttonStyle(TVProfileMetricStyle())
        .focused($focused, equals: .relation(kind))
        .onMoveCommand { direction in
            if direction == .up {
                focused = .logout
            }
        }
        .accessibilityLabel("\(kind.title) \(value)")
        .accessibilityHint("查看\(kind.title)列表")
        .accessibilityIdentifier("profile.relations.\(kind.rawValue)")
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
            if direction == .down || direction == .left {
                focused = .relation(.followers)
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

    private var continueShelf: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("继续观看")
                .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))
            if let item = model.current {
                Button {
                    onOpenCurrentVideo()
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        TVRemoteImage(
                            url: item.coverURL,
                            loadedAccessibilityIdentifier: "profile.continue.cover"
                        ) {
                            LinearGradient(
                                colors: [
                                    Color(red: 0.12, green: 0.19, blue: 0.28),
                                    Color(red: 0.30, green: 0.10, blue: 0.20),
                                    .black
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                        .frame(width: 880, height: 360)
                        .clipped()

                        LinearGradient(
                            colors: [.clear, .black.opacity(0.16), .black.opacity(0.86)],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        HStack(alignment: .bottom, spacing: 28) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(item.desc.isEmpty ? item.author.name : item.desc)
                                    .font(.system(size: TVDesign.itemTitleSize, weight: .bold))
                                    .lineLimit(2)
                                Text("@\(item.author.name)")
                                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                                    .foregroundStyle(TVDesign.secondaryText)
                            }
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.system(size: 28, weight: .bold))
                                .frame(width: 64, height: 64)
                                .background(.white, in: Circle())
                                .foregroundStyle(.black)
                        }
                        .padding(34)
                    }
                    .frame(width: 880, height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                }
                .buttonStyle(TVProfileCardStyle())
                .focused($focused, equals: .continueWatching)
                .accessibilityHint("返回播放器并继续播放")
                .accessibilityLabel("继续播放，\(item.desc.isEmpty ? item.author.name : item.desc)，作者 \(item.author.name)")
                .accessibilityIdentifier("profile.continue")
            } else {
                Text("还没有观看记录")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
        }
    }

    private var libraryShelves: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("内容库")
                .font(.system(size: TVDesign.sectionTitleSize, weight: .bold))
            ForEach(DouyinLibraryKind.allCases) { kind in
                libraryShelf(kind)
            }
        }
    }

    @ViewBuilder
    private func libraryShelf(_ kind: DouyinLibraryKind) -> some View {
        let items = model.libraryItems(for: kind)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text(kind.title)
                    .font(.system(size: TVDesign.itemTitleSize, weight: .bold))
                Spacer()
                Text(libraryStatusText(kind, items: items))
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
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
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 20) {
                        ForEach(items) { item in
                            Button {
                                model.playLibraryItem(item, kind: kind)
                                onOpenCurrentVideo()
                            } label: {
                                libraryItemCard(item, kind: kind)
                            }
                            .buttonStyle(TVProfileCardStyle())
                            .focused($focused, equals: .libraryItem(kind, item.id))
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
                                .frame(width: 220, height: 300)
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
                    .padding(.vertical, 4)
                    .focusSection()
                }
                .scrollIndicators(.hidden)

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
        .frame(width: 230, height: 300)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TVDesign.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private var profileQuickActions: some View {
        HStack(spacing: 14) {
            Button {
                showNotices = true
            } label: {
                Label("消息与互动", systemImage: "bell.fill")
            }
            .buttonStyle(TVProfileActionStyle())
            .focused($focused, equals: .notices)
            .accessibilityHint("查看评论、点赞和关注消息")
            .accessibilityIdentifier("profile.notices.open")

            Button {
                showCollections = true
            } label: {
                Label("音乐、合集与短剧", systemImage: "rectangle.stack.fill")
            }
            .buttonStyle(TVProfileActionStyle())
            .focused($focused, equals: .collectionTopics)
            .accessibilityHint("查看收藏的音乐、合集与短剧")
            .accessibilityIdentifier("profile.collections.open")

            Button {
                Task { await model.toggleCurrentWatchLater() }
            } label: {
                Label(
                    model.currentIsInWatchLater ? "移出稍后再看" : "加入稍后再看",
                    systemImage: model.currentIsInWatchLater
                        ? "clock.badge.xmark"
                        : "clock.badge.checkmark"
                )
            }
            .buttonStyle(TVProfileActionStyle())
            .focused($focused, equals: .watchLaterToggle)
            .disabled(
                model.current == nil
                    || model.watchLaterMutatingItemID != nil
            )
            .accessibilityIdentifier("profile.watchlater.toggle")
        }
        .focusSection()
    }

    private func closeRelations() {
        guard let target = relationTarget else { return }
        blockNavigationReopen()
        focused = nil
        relationTarget = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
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

    private func closeNotices() {
        blockNavigationReopen()
        withAnimation(.easeInOut(duration: 0.2)) {
            showNotices = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            focused = .notices
        }
    }

    private func openNoticePlayback() {
        showNotices = false
        onOpenCurrentVideo()
    }

    private func openCollectionPlayback() {
        showCollections = false
        onOpenCurrentVideo()
    }

    private func openRelationUser(_ user: FeedRelationUser) {
        relationAuthorItem = FeedItem(
            id: "profile-relation-author-\(user.id)",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            cover: user.avatar,
            author: user.author,
            stats: FeedStats()
        )
    }

    private func closeRelationAuthor() {
        blockNavigationReopen()
        relationAuthorItem = nil
    }

    private var defaultFocus: ProfileFocus {
        if !model.isLoggedIn {
            return .login
        }
        if model.current != nil {
            return .continueWatching
        }
        return .logout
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
                isFocused ? Color.white.opacity(0.18) : Color.white.opacity(0.06),
                in: Capsule()
            )
            .overlay {
                Capsule().tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.08),
                    lineWidth: isFocused ? 2 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .shadow(color: isFocused ? .white.opacity(0.16) : .clear, radius: 10)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
