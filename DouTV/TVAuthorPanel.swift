import DouTVCore
import SwiftUI

struct TVAuthorPanel: View {
    @ObservedObject var model: FeedViewModel
    let item: FeedItem
    let onClose: () -> Void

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
    @State private var relationTarget: RelationTarget?
    @State private var relationAuthorItem: FeedItem?

    private enum AuthorPanelFocus: Hashable {
        case follow
        case relation(FeedRelationKind)
        case contentModePicker
        case loginWorks
        case work(String)
        case retry
    }

    private enum AuthorContentMode: String, CaseIterable, Hashable, Identifiable {
        case works = "作品"
        case related = "相关"

        var id: Self { self }
    }

    private struct RelationTarget: Identifiable {
        let id = UUID()
        let kind: FeedRelationKind
        let profile: FeedUserProfile
    }

    private let columns = [
        GridItem(.flexible(), spacing: TVDesign.controlSpacing),
        GridItem(.flexible(), spacing: TVDesign.controlSpacing)
    ]

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: TVDesign.controlSpacing) {
                profileSection
                stats
                profileBioSection
                worksHeader
                worksContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .tvFrostedPanel(
                shape: TVDesign.floatingPageShape,
                elevated: true
            )
            .disabled(relationTarget != nil || relationAuthorItem != nil)
            .accessibilityHidden(relationTarget != nil || relationAuthorItem != nil)
            .opacity(relationTarget == nil && relationAuthorItem == nil ? 1 : 0)

            relationOverlayLayer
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
        .onExitCommand(perform: onClose)
        .onAppear {
            if let recentWorkID,
               works.contains(where: { $0.id == recentWorkID }) {
                focused = .work(recentWorkID)
            } else {
                focused = .relation(.following)
            }
            resetFocus(in: panelFocusScope)
        }
        .task {
            if item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            async let profileLoad: Void = loadProfile()
            async let worksLoad: Void = load(reset: true)
            _ = await (profileLoad, worksLoad)
            await focusInitialControl()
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
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作者详情，\(profileName)")
        .accessibilityIdentifier("doutv.author.panel")
    }

    @ViewBuilder
    private var relationOverlayLayer: some View {
        if let target = relationTarget {
            TVRelationsPanel(
                model: model,
                profile: target.profile,
                kind: target.kind,
                isCovered: relationAuthorItem != nil,
                onClose: closeRelations,
                onOpenUser: openRelationUser
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            .opacity(relationAuthorItem == nil ? 1 : 0)
            .zIndex(3)
        }

        if let authorItem = relationAuthorItem {
            TVAuthorPanel(
                model: model,
                item: authorItem,
                onClose: closeRelationAuthor
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            .zIndex(4)
            .accessibilityIdentifier("doutv.author.relation.nested.panel")
        }
    }

    private var profileSection: some View {
        HStack(alignment: .top, spacing: 16) {
            TVRemoteImage(
                url: profileAvatarURL,
                loadedAccessibilityIdentifier: "doutv.author.avatar.image"
            ) {
                Circle()
                    .fill(.white.opacity(0.16))
                    .overlay {
                        Text(String(profileName.prefix(1)))
                            .font(.system(size: 36, weight: .bold))
                    }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("作者头像")
            .accessibilityIdentifier("doutv.author.avatar.image")
            .frame(width: 76, height: 76)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.8), lineWidth: 2)
            }
            .shadow(color: .black.opacity(0.55), radius: 16, y: 6)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profileName)
                            .font(.system(size: TVDesign.itemTitleSize, weight: .bold))
                            .lineLimit(1)
                            .accessibilityIdentifier("doutv.author.name")

                        if let ip = profile?.ip, !ip.isEmpty {
                            Text(ip)
                                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                                .foregroundStyle(TVDesign.secondaryText)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)
                    followButton
                }

                if let followMessage, !followMessage.isEmpty {
                    Text(followMessage)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.accent)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, 16)
    }

    private var profileBioSection: some View {
        profileBio
            .padding(.horizontal, TVDesign.panelContentInset)
            .padding(.vertical, 4)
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
        HStack(alignment: .center, spacing: 12) {
            profileStat(
                profile.map { FeedFormatting.compactCount($0.likes) }
                    ?? FeedFormatting.compactCount(item.stats.digg),
                "获赞",
                identifier: "doutv.author.stat.likes"
            )
            relationStat(.following)
            relationStat(.followers)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            Color.black.opacity(0.18),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .padding(.horizontal, TVDesign.panelContentInset)
        .focusSection()
    }

    private func relationStat(_ kind: FeedRelationKind) -> some View {
        let value = kind == .following
            ? (profile?.following ?? 0)
            : (profile?.followers ?? 0)
        return Button {
            guard let profile else {
                followMessage = "作者资料正在加载"
                return
            }
            relationTarget = RelationTarget(kind: kind, profile: profile)
        } label: {
            profileStatContent(
                FeedFormatting.compactCount(value),
                kind.title
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(TVAuthorStatButtonStyle())
        .focused($focused, equals: .relation(kind))
        .accessibilityHint("查看\(kind.title)列表")
        .accessibilityIdentifier("doutv.author.stat.\(kind.rawValue)")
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
        .disabled(followBusy)
        .accessibilityIdentifier("doutv.author.follow")
    }

    private var profileName: String {
        profile?.name.isEmpty == false ? profile!.name : item.author.name
    }

    private var profileAvatarURL: URL? {
        validatedURL(profile?.avatar ?? item.author.avatar)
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
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        HStack {
            Button {
                selectContentMode(
                    contentMode == .works ? .related : .works
                )
            } label: {
                HStack(spacing: 0) {
                    ForEach(AuthorContentMode.allCases) { mode in
                        Text(mode.rawValue)
                            .font(
                                .system(
                                    size: TVDesign.bodySize,
                                    weight: .semibold
                                )
                            )
                            .foregroundStyle(
                                contentMode == mode
                                    ? Color.white
                                    : TVDesign.secondaryText
                            )
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(
                                contentMode == mode
                                    ? Color.white.opacity(0.16)
                                    : Color.clear,
                                in: Capsule()
                            )
                            .accessibilityIdentifier(
                                "doutv.author.mode.\(mode.rawValue)"
                            )
                    }
                }
                .padding(4)
                .background(
                    Color.white.opacity(0.045),
                    in: Capsule()
                )
                .frame(width: 260, height: 56)
            }
            .buttonStyle(
                TVFocusedButtonStyle(shape: AnyShape(Capsule()))
            )
            .focused($focused, equals: .contentModePicker)
            .accessibilityLabel(
                "内容模式，当前\(contentMode.rawValue)"
            )
            .accessibilityHint(
                "按下切换到\(contentMode == .works ? "相关" : "作品")"
            )
            .accessibilityValue(contentMode.rawValue)
            .accessibilityIdentifier("doutv.author.mode.toggle")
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
        .padding(.horizontal, TVDesign.panelContentInset)
    }

    @ViewBuilder
    private var worksContent: some View {
        if loading, works.isEmpty {
            VStack(spacing: 18) {
                ProgressView().controlSize(.large)
                Text("正在加载作者作品")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                .accessibilityIdentifier("doutv.author.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                .accessibilityIdentifier("doutv.author.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(
                        columns: columns,
                        alignment: .leading,
                        spacing: TVDesign.controlSpacing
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
                                    recentWorkID
                                        ?? model.current?.id
                                        ?? item.id
                                ),
                                in: panelFocusScope
                            )
                            .accessibilityLabel(
                                "\(work.desc.isEmpty ? "作者作品" : work.desc)，" +
                                "\(FeedFormatting.compactCount(work.stats.digg)) 个赞" +
                                (isCurrentWork(work)
                                    ? "，正在播放"
                                    : (recentWorkID == work.id ? "，刚刚看过" : ""))
                            )
                            .accessibilityIdentifier("doutv.author.work")
                            .onAppear {
                                if work.id == works.last?.id, hasMore, !loading {
                                    Task { await load(reset: false) }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, TVDesign.panelContentInset)
                    .padding(.top, TVDesign.panelContentInset)
                    .padding(.bottom, TVDesign.panelBottomInset)

                    if loading {
                        ProgressView()
                            .controlSize(.large)
                            .padding(.bottom, 24)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id("author-works-\(recentWorkID ?? "initial")")
                .scrollIndicators(.hidden)
                .focusSection()
                .onChange(of: recentWorkID) { _, id in
                    guard
                        let id,
                        works.contains(where: { $0.id == id })
                    else {
                        return
                    }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(360))
                        guard relationTarget == nil, relationAuthorItem == nil else {
                            return
                        }
                        resetFocus(in: panelFocusScope)
                        try? await Task.sleep(for: .milliseconds(80))
                        focused = .work(id)
                        resetFocus(in: panelFocusScope)
                    }
                }
            }
        }
    }

    private func workCard(_ work: FeedItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { geometry in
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
            }
            // Keep two complete rows inside the 1000 pt trailing panel,
            // including the 4% focus scale and its outline/shadow.
            .aspectRatio(0.86, contentMode: .fit)

            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 118)

            VStack(alignment: .leading, spacing: 6) {
                Text(work.desc.isEmpty ? "作者作品" : work.desc)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(FeedFormatting.compactCount(work.stats.digg)) 赞")
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .padding(12)
        }
        .overlay(alignment: .topTrailing) {
            if isCurrentWork(work) {
                Label("播放中", systemImage: "play.fill")
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(.black.opacity(0.72), in: Capsule())
                    .padding(12)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topLeading) {
            if recentWorkID == work.id, !isCurrentWork(work) {
                Label("刚刚看过", systemImage: "clock.arrow.circlepath")
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(.black.opacity(0.72), in: Capsule())
                    .padding(12)
                    .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        let requestedMode = contentMode
        if reset {
            guard !loading else { return }
            if requestedMode == .works {
                pager.reset()
            } else {
                relatedPager.reset()
            }
            errorMessage = nil
            worksNeedsLogin = false
        }
        loading = true
        defer { loading = false }

        do {
            let page: FeedPage
            if requestedMode == .works {
                let requestedCursor = reset ? "0" : pager.cursor
                page = try await model.fetchAuthorWorks(
                    for: item,
                    cursor: requestedCursor
                )
            } else {
                page = try await model.fetchRelatedVideos(for: item)
            }
            guard requestedMode == contentMode else { return }
            if requestedMode == .works {
                pager.accept(page)
            } else {
                relatedPager.accept(page)
            }
            errorMessage = nil
            worksNeedsLogin = false
            await focusInitialWork(reset: reset)
        } catch {
            guard requestedMode == contentMode else { return }
            if requestedMode == .works {
                pager.showFallback(item)
                worksNeedsLogin = !model.isLoggedIn && isAccessDenied(error)
            }
            errorMessage = activeItems.isEmpty ? error.localizedDescription : nil
            await focusInitialWork(reset: true)
        }
    }

    private func loadProfile() async {
        guard !profileLoading else { return }
        profileLoading = true
        profileError = nil
        defer { profileLoading = false }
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

    private func closeRelations() {
        guard let target = relationTarget else { return }
        focused = nil
        relationTarget = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(160))
            focused = .relation(target.kind)
            resetFocus(in: panelFocusScope)
        }
    }

    private func openRelationUser(_ user: FeedRelationUser) {
        relationAuthorItem = FeedItem(
            id: "relation-author-\(user.id)",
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
        relationAuthorItem = nil
    }

    private func focusInitialControl() async {
        try? await Task.sleep(for: .milliseconds(80))
        guard relationTarget == nil, relationAuthorItem == nil else { return }
        focused = .relation(.following)
        resetFocus(in: panelFocusScope)
    }

    private func focusInitialWork(reset: Bool) async {
        if reset {
            resetFocus(in: panelFocusScope)
        }
        try? await Task.sleep(for: .milliseconds(220))
        guard focused == nil else {
            resetFocus(in: panelFocusScope)
            return
        }
        let currentID = recentWorkID ?? model.current?.id ?? item.id
        if let current = works.first(where: { $0.id == currentID }) {
            focused = .work(current.id)
        } else if let first = works.first {
            focused = .work(first.id)
        } else {
            focused = .retry
        }
        try? await Task.sleep(for: .milliseconds(80))
        resetFocus(in: panelFocusScope)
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
                relationTarget == nil,
                relationAuthorItem == nil
            else {
                return
            }
            resetFocus(in: panelFocusScope)
            try? await Task.sleep(for: .milliseconds(100))
            focused = .work(lastWatchedID)
            resetFocus(in: panelFocusScope)
        }
    }

    private func isCurrentWork(_ work: FeedItem) -> Bool {
        model.authorPlaybackContext != nil && model.current?.id == work.id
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

    private func play(_ work: FeedItem) {
        guard work.isPlayable else { return }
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
        Task { await load(reset: true) }
    }

    private var works: [FeedItem] { activeItems }
    private var activeItems: [FeedItem] {
        contentMode == .works ? pager.items : relatedPager.items
    }
    private var hasMore: Bool {
        contentMode == .works ? pager.hasMore : relatedPager.hasMore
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
            .scaleEffect(isFocused ? 1.04 : 1)
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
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
