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
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var worksNeedsLogin = false
    @State private var profile: FeedUserProfile?
    @State private var profileLoading = false
    @State private var profileError: String?
    @State private var followBusy = false
    @State private var followMessage: String?
    @State private var showLogin = false

    private enum AuthorPanelFocus: Hashable {
        case follow
        case loginWorks
        case work(String)
        case retry
    }

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ZStack(alignment: .top) {
            authorBackdrop

            VStack(spacing: 0) {
                profileSection
                stats
                worksHeader
                worksContent
            }
        }
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.72))
        .clipShape(TVDesign.sidePanelShape)
        .overlay {
            TVDesign.sidePanelShape
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        }
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .follow)
        .onExitCommand(perform: onClose)
        .task {
            if item.author.hasExtendedProfile {
                profile = item.author.profile()
            }
            async let profileLoad: Void = loadProfile()
            async let worksLoad: Void = load(reset: true)
            await focusInitialControl()
            _ = await (profileLoad, worksLoad)
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            Task {
                await model.reloadAfterLoginIfNeeded()
                await loadProfile()
                if model.isLoggedIn {
                    await load(reset: true)
                }
            }
        }) {
            TVLoginView(login: model.login)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作者详情，\(profileName)")
        .accessibilityIdentifier("doutv.author.panel")
    }

    private var profileSection: some View {
        HStack(alignment: .top, spacing: 18) {
            AsyncImage(url: profileAvatarURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Circle()
                        .fill(.white.opacity(0.16))
                        .overlay {
                            Text(String(profileName.prefix(1)))
                                .font(.system(size: 42, weight: .bold, design: .rounded))
                        }
                }
            }
            .frame(width: 112, height: 112)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(Color.white.opacity(0.88), lineWidth: 3)
            }
            .shadow(color: .black.opacity(0.68), radius: 18, y: 7)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(profileName)
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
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

                profileBio

                if let followMessage, !followMessage.isEmpty {
                    Text(followMessage)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(TVDesign.accent)
                        .lineLimit(2)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 54)
        .padding(.bottom, 22)
    }

    @ViewBuilder
    private var profileBio: some View {
        if let signature = profile?.signature, !signature.isEmpty {
            Text(signature)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(4)
                .lineSpacing(4)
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
        HStack(alignment: .top, spacing: 8) {
            profileStat(
                profile.map { FeedFormatting.compactCount($0.likes) }
                    ?? FeedFormatting.compactCount(item.stats.digg),
                "获赞",
                identifier: "doutv.author.stat.likes"
            )
            profileStat(
                profile.map { FeedFormatting.compactCount($0.following) } ?? "—",
                "关注",
                identifier: "doutv.author.stat.following"
            )
            profileStat(
                profile.map { FeedFormatting.compactCount($0.followers) } ?? "—",
                "粉丝",
                identifier: "doutv.author.stat.followers"
            )
            profileStat(
                profile.map { FeedFormatting.compactCount($0.works) }
                    ?? FeedFormatting.compactCount(works.count),
                "作品",
                identifier: "doutv.author.stat.works"
            )
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .background(.black.opacity(0.26))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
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
            .font(.system(size: TVDesign.secondarySize, weight: .semibold))
            .padding(.horizontal, 22)
            .frame(height: 54)
            .background(
                profile?.isFollowing == true
                    ? Color.white.opacity(0.1)
                    : TVDesign.accent,
                in: Capsule()
            )
        }
        .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
        .focused($focused, equals: .follow)
        .disabled(followBusy)
        .accessibilityIdentifier("doutv.author.follow")
    }

    private var authorBackdrop: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.08, blue: 0.1),
                        .black
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let profileAvatarURL {
                    AsyncImage(url: profileAvatarURL) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(
                                    width: geometry.size.width,
                                    height: 380
                                )
                                .scaleEffect(1.28)
                                .blur(radius: 24)
                                .opacity(0.5)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: geometry.size.width, height: 380)
                    .clipped()
                }

                if let profileCoverURL {
                    AsyncImage(url: profileCoverURL) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(
                                    width: geometry.size.width,
                                    height: 380
                                )
                                .clipped()
                                .overlay(Color.black.opacity(0.16))
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: geometry.size.width, height: 380)
                    .clipped()
                }

                LinearGradient(
                    colors: [
                        .black.opacity(0.08),
                        .black.opacity(0.22),
                        .black.opacity(0.76),
                        .black
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 500)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var profileName: String {
        profile?.name.isEmpty == false ? profile!.name : item.author.name
    }

    private var profileAvatarURL: URL? {
        validatedURL(profile?.avatar ?? item.author.avatar)
    }

    private var profileCoverURL: URL? {
        validatedURL(profile?.cover)
    }

    private func validatedURL(_ raw: String?) -> URL? {
        guard
            let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty,
            let url = URL(string: raw),
            let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http"
        else {
            return nil
        }
        return url
    }

    private func profileStat(
        _ value: String,
        _ label: String,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value)
                .font(.system(size: 31, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private var worksHeader: some View {
        HStack {
            Text("作品")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            Spacer()
            if worksNeedsLogin, !model.isLoggedIn {
                Button("登录查看全部作品") {
                    showLogin = true
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .loginWorks)
                .accessibilityIdentifier("doutv.author.login")
            }
            if !works.isEmpty {
                Text("\(works.count)\(hasMore ? "+" : "")")
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                    .foregroundStyle(TVDesign.secondaryText)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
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
            ContentUnavailableView(
                "暂无公开作品",
                systemImage: "rectangle.stack"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(works) { work in
                        Button {
                            play(work)
                        } label: {
                            workCard(work)
                        }
                        .buttonStyle(TVAuthorWorkButtonStyle())
                        .focused($focused, equals: .work(work.id))
                        .prefersDefaultFocus(
                            work.id == (model.current?.id ?? item.id),
                            in: panelFocusScope
                        )
                        .accessibilityLabel(
                            "\(work.desc.isEmpty ? "作者作品" : work.desc)，" +
                            "\(FeedFormatting.compactCount(work.stats.digg)) 个赞" +
                            (isCurrentWork(work) ? "，正在播放" : "")
                        )
                        .accessibilityIdentifier("doutv.author.work")
                        .onAppear {
                            if work.id == works.last?.id, hasMore, !loading {
                                Task { await load(reset: false) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)

                if loading {
                    ProgressView()
                        .controlSize(.large)
                        .padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    private func workCard(_ work: FeedItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: work.coverURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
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
                            .font(.system(size: 42, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 118)

            VStack(alignment: .leading, spacing: 6) {
                Text(work.desc.isEmpty ? "作者作品" : work.desc)
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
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
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        if reset {
            guard !loading else { return }
            pager.reset()
            errorMessage = nil
            worksNeedsLogin = false
        }
        loading = true
        defer { loading = false }

        do {
            let requestedCursor = reset ? "0" : pager.cursor
            let page = try await model.fetchAuthorWorks(
                for: item,
                cursor: requestedCursor
            )
            pager.accept(page)
            errorMessage = nil
            worksNeedsLogin = false
            await focusInitialWork(reset: reset)
        } catch {
            pager.showFallback(item)
            worksNeedsLogin = !model.isLoggedIn && isAccessDenied(error)
            errorMessage = pager.items.isEmpty ? error.localizedDescription : nil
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

    private func focusInitialControl() async {
        try? await Task.sleep(for: .milliseconds(80))
        guard focused == nil else { return }
        focused = .follow
        resetFocus(in: panelFocusScope)
    }

    private func focusInitialWork(reset: Bool) async {
        if reset {
            resetFocus(in: panelFocusScope)
        }
        try? await Task.sleep(for: .milliseconds(220))
        guard reset || focused == nil else { return }
        let currentID = model.current?.id ?? item.id
        if let current = works.first(where: { $0.id == currentID }) {
            focused = .work(current.id)
        } else if let first = works.first {
            focused = .work(first.id)
        } else if errorMessage != nil {
            focused = .retry
        }
        try? await Task.sleep(for: .milliseconds(80))
        resetFocus(in: panelFocusScope)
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
        case .timeout, .emptyFeed, .malformedResponse, .network:
            return false
        }
    }

    private func play(_ work: FeedItem) {
        guard work.isPlayable else { return }
        model.beginAuthorPlayback(
            works: pager.items,
            startID: work.id,
            authorName: profileName
        )
    }

    private var works: [FeedItem] { pager.items }
    private var hasMore: Bool { pager.hasMore }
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
                    .stroke(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .shadow(
                color: isFocused ? .white.opacity(0.32) : .black.opacity(0.35),
                radius: isFocused ? 18 : 8,
                y: isFocused ? 0 : 4
            )
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}
