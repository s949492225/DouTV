import DouTVCore
import SwiftUI

struct TVRelationsPanel: View {
    @ObservedObject var model: FeedViewModel
    let profile: FeedUserProfile
    let kind: FeedRelationKind
    let isCovered: Bool
    let routeInstanceID: UUID
    let isRouteActive: (UUID) -> Bool
    let activeRouteToken: (UUID) -> TVRouteFocusToken?
    let updateRouteFocus: (TVRouteFocusToken, String?) -> Bool
    let canRemoveFollowers: Bool
    let onClose: () -> Void
    let onOpenUser: (FeedRelationUser, FeedRelationListReturnState) -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: RelationFocus?
    @Namespace private var panelFocusScope
    @State private var pager = FeedRelationsPager()
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var lastFocused: RelationFocus?
    @State private var pendingRemove: FeedRelationUser?
    @State private var removeBusy = false
    @State private var removeError: String?
    @State private var resetLoadCount = 0
    private let columns = [
        GridItem(.flexible(), spacing: TVDesign.controlSpacing),
        GridItem(.flexible(), spacing: TVDesign.controlSpacing)
    ]

    private enum RelationFocus: Hashable {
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
        isRouteActive: ((UUID) -> Bool)? = nil,
        activeRouteToken: ((UUID) -> TVRouteFocusToken?)? = nil,
        updateRouteFocus: ((TVRouteFocusToken, String?) -> Bool)? = nil,
        canRemoveFollowers: Bool = false,
        onClose: @escaping () -> Void,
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
        self.isRouteActive = isRouteActive ?? { [weak model] instanceID in
            model?.isFocusRouteInstanceActive(instanceID) ?? false
        }
        self.activeRouteToken = activeRouteToken ?? {
            [weak model] instanceID in
            model?.activeRouteToken(for: instanceID)
        }
        self.updateRouteFocus = updateRouteFocus ?? {
            [weak model] token, controlID in
            model?.updateActiveRouteFocus(
                for: token,
                controlID: controlID
            ) ?? false
        }
        self.canRemoveFollowers = canRemoveFollowers
        self.onClose = onClose
        self.onOpenUser = onOpenUser
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            content
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape)
        .focusSection()
        .focusScope(panelFocusScope)
        .disabled(isCovered)
        .accessibilityHidden(isCovered)
        .onExitCommand(perform: onClose)
        .onAppear {
            guard !isCovered, !pager.items.isEmpty else { return }
            focusCurrentControl()
        }
        .onChange(of: focused) { _, target in
            if let target {
                lastFocused = target
                updateRouteFocus(target)
            }
        }
        .onChange(of: isCovered) { wasCovered, covered in
            guard wasCovered, !covered else { return }
            let target = lastFocused
                ?? pager.items.first.map { .user($0.id) }
                ?? .retry
            focused = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                guard setFocusIfRouteIsActive(target) else { return }
                resetFocus(in: panelFocusScope)
            }
        }
        .task {
            await load(reset: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(profile.name)的关注关系")
        .accessibilityIdentifier("doutv.relations.panel")
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Relation pager state")
                .accessibilityValue(
                    "loads:\(resetLoadCount),items:\(pager.items.count)," +
                    "cursor:\(pager.cursor.offset),hasMore:\(pager.hasMore)"
                )
                .accessibilityIdentifier("doutv.relations.state")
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
        HStack(spacing: 16) {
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
                .accessibilityIdentifier("doutv.relations.back")
            Text(headerTitle)
                .font(.system(size: TVDesign.titleSize, weight: .bold))
                .accessibilityIdentifier("doutv.relations.title")
            Spacer()
        }
        .padding(.horizontal, TVDesign.pageContentInset)
        .padding(.top, TVDesign.pageContentInset)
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

    @ViewBuilder
    private var content: some View {
        if loading, pager.items.isEmpty {
            ProgressView("正在加载\(kind.title)")
                .controlSize(.large)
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
                .accessibilityIdentifier("doutv.relations.retry")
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
                .accessibilityIdentifier("doutv.relations.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(
                    columns: columns,
                    alignment: .leading,
                    spacing: TVDesign.controlSpacing
                ) {
                    ForEach(pager.items) { user in
                        HStack(spacing: 10) {
                            Button {
                                openUser(user)
                            } label: {
                                relationRow(user)
                            }
                            .buttonStyle(TVRelationRowButtonStyle())
                            .focused($focused, equals: .user(user.id))
                            .accessibilityLabel(
                                "\(user.name)\(user.signature.isEmpty ? "" : "，\(user.signature)")"
                            )
                            .accessibilityHint("打开该作者的全屏播放页")
                            .accessibilityIdentifier("doutv.relations.user")

                            if canRemoveFollowers, kind == .followers {
                                Button {
                                    pendingRemove = user
                                } label: {
                                    Label("移除", systemImage: "person.badge.minus")
                                        .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                                        .padding(.horizontal, 16)
                                        .frame(minWidth: 96, minHeight: 64)
                                        .background(
                                            Color.white.opacity(0.05),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(
                                    TVFocusedButtonStyle(
                                        shape: AnyShape(Capsule()),
                                        scaleAnchor: .trailing
                                    )
                                )
                                .focused($focused, equals: .remove(user.id))
                                .disabled(removeBusy)
                                .accessibilityLabel("移除粉丝 \(user.name)")
                                .accessibilityIdentifier("doutv.relations.remove")
                            }
                        }
                        .onAppear {
                            if user.id == pager.items.last?.id,
                               pager.hasMore,
                               !loading {
                                Task { await load(reset: false) }
                            }
                        }
                    }

                    if loading {
                        ProgressView()
                            .controlSize(.large)
                            .padding(.vertical, 20)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(.orange)
                            .padding(.vertical, 20)
                    } else if !pager.hasMore {
                        Text("到底了")
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                            .padding(.vertical, 18)
                    }
                }
                .padding(.horizontal, TVDesign.pageContentInset)
                .padding(.vertical, TVDesign.pageContentInset)
            }
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    private func relationRow(_ user: FeedRelationUser) -> some View {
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

    private func load(reset: Bool) async {
        guard reset || (!loading && pager.hasMore) else { return }
        if reset {
            guard !loading else { return }
            resetLoadCount += 1
            pager.reset()
            errorMessage = nil
        }
        loading = true
        defer { loading = false }
        do {
            let page = try await model.fetchRelationUsers(
                kind,
                for: profile,
                cursor: reset ? FeedRelationCursor() : pager.cursor
            )
            pager.accept(page)
            errorMessage = nil
            if reset {
                await focusFirstUser()
            }
        } catch {
            errorMessage = error.localizedDescription
            if reset {
                await focusError()
            }
        }
    }

    private func focusFirstUser() async {
        try? await Task.sleep(for: .milliseconds(180))
        if let first = pager.items.first {
            guard setFocusIfRouteIsActive(.user(first.id)) else { return }
        } else {
            guard setFocusIfRouteIsActive(.retry) else { return }
        }
        resetFocus(in: panelFocusScope)
    }

    private func focusError() async {
        try? await Task.sleep(for: .milliseconds(120))
        guard setFocusIfRouteIsActive(.retry) else { return }
        resetFocus(in: panelFocusScope)
    }

    private func removeFollower(_ user: FeedRelationUser) async {
        guard !removeBusy else { return }
        removeBusy = true
        defer { removeBusy = false }
        do {
            try await model.removeFollower(secUid: user.secUid)
            pager.remove(id: user.id)
            if let first = pager.items.first {
                guard setFocusIfRouteIsActive(.user(first.id)) else { return }
            } else {
                guard setFocusIfRouteIsActive(.retry) else { return }
            }
            lastFocused = focused
            resetFocus(in: panelFocusScope)
        } catch {
            removeError = error.localizedDescription
        }
    }

    private func focusCurrentControl() {
        if let lastFocused {
            guard setFocusIfRouteIsActive(lastFocused) else { return }
        } else if let first = pager.items.first {
            guard setFocusIfRouteIsActive(.user(first.id)) else { return }
        } else {
            guard setFocusIfRouteIsActive(.retry) else { return }
        }
        resetFocus(in: panelFocusScope)
    }

    @discardableResult
    private func setFocusIfRouteIsActive(
        _ target: RelationFocus
    ) -> Bool {
        guard
            !isCovered,
            isRouteActive(routeInstanceID),
            let token = activeRouteToken(routeInstanceID)
        else {
            return false
        }
        focused = target
        _ = updateRouteFocus(
            token,
            relationFocusIdentifier(target)
        )
        return true
    }

    private func updateRouteFocus(_ target: RelationFocus) {
        guard
            let token = activeRouteToken(routeInstanceID)
        else {
            return
        }
        _ = updateRouteFocus(
            token,
            relationFocusIdentifier(target)
        )
    }

    private func relationFocusIdentifier(
        _ target: RelationFocus
    ) -> String {
        switch target {
        case .user(let id): "user.\(id)"
        case .remove(let id): "remove.\(id)"
        case .retry: "retry"
        }
    }

    private func openUser(_ user: FeedRelationUser) {
        let focusedUserID: String?
        if case let .user(id)? = focused ?? lastFocused {
            focusedUserID = id
        } else {
            focusedUserID = nil
        }
        onOpenUser(
            user,
            FeedRelationListReturnState(
                kind: kind,
                pager: pager,
                focusedUserID: focusedUserID
            )
        )
    }
}

private struct TVRelationRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVRelationRowButtonBody(configuration: configuration)
    }
}

private struct TVRelationRowButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isFocused ? Color.white.opacity(0.14) : Color.clear)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.clear,
                        lineWidth: isFocused ? 3 : 0
                    )
            }
            .scaleEffect(isFocused ? 1.015 : 1)
            .shadow(color: isFocused ? .white.opacity(0.18) : .clear, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
