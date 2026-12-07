import DouTVCore
import SwiftUI

struct TVRelationsPanel: View {
    @ObservedObject var model: FeedViewModel
    let profile: FeedUserProfile
    let kind: FeedRelationKind
    let isCovered: Bool
    let onClose: () -> Void
    let onOpenUser: (FeedRelationUser) -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: RelationFocus?
    @Namespace private var panelFocusScope
    @State private var selectedKind: FeedRelationKind
    @State private var pager = FeedRelationsPager()
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var lastFocused: RelationFocus?

    private enum RelationFocus: Hashable {
        case tab(FeedRelationKind)
        case user(String)
        case retry
    }

    init(
        model: FeedViewModel,
        profile: FeedUserProfile,
        kind: FeedRelationKind,
        isCovered: Bool = false,
        onClose: @escaping () -> Void,
        onOpenUser: @escaping (FeedRelationUser) -> Void
    ) {
        self.model = model
        self.profile = profile
        self.kind = kind
        self.isCovered = isCovered
        self.onClose = onClose
        self.onOpenUser = onOpenUser
        _selectedKind = State(initialValue: kind)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            tabSelector
            Divider().overlay(Color.white.opacity(0.1))
            content
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape)
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .tab(selectedKind))
        .disabled(isCovered)
        .accessibilityHidden(isCovered)
        .onExitCommand(perform: onClose)
        .onAppear {
            guard !isCovered else { return }
            focused = .tab(selectedKind)
            lastFocused = focused
            resetFocus(in: panelFocusScope)
        }
        .onChange(of: focused) { _, target in
            if let target {
                lastFocused = target
            }
        }
        .onChange(of: isCovered) { wasCovered, covered in
            guard wasCovered, !covered else { return }
            let target = lastFocused ?? .tab(selectedKind)
            focused = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                focused = target
                resetFocus(in: panelFocusScope)
            }
        }
        .task {
            await load(reset: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(profile.name)的关注关系")
        .accessibilityIdentifier("doutv.relations.panel")
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(selectedKind.title)
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                    .accessibilityIdentifier("doutv.relations.title")
                Text(countLabel)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
        .padding(.horizontal, TVDesign.panelHeaderInset)
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var countLabel: String {
        if pager.total > pager.items.count {
            return "\(pager.items.count)/\(pager.total)"
        }
        if !pager.items.isEmpty {
            return "\(pager.items.count) 位"
        }
        return loading ? "正在从网络加载" : "抖音账号"
    }

    private var tabSelector: some View {
        HStack(spacing: 12) {
            ForEach(FeedRelationKind.allCases) { relation in
                Button {
                    select(relation)
                } label: {
                    Text(relation.title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 58)
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .tab(relation))
                .accessibilityIdentifier("doutv.relations.tab.\(relation.rawValue)")
            }
        }
        .padding(.horizontal, TVDesign.panelContentInset)
        .padding(.vertical, TVDesign.panelSectionSpacing)
    }

    @ViewBuilder
    private var content: some View {
        if loading, pager.items.isEmpty {
            ProgressView("正在加载\(selectedKind.title)")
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
                    selectedKind == .following ? "还没有关注任何人" : "还没有粉丝",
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
                LazyVStack(spacing: 10) {
                    ForEach(pager.items) { user in
                        Button {
                            onOpenUser(user)
                        } label: {
                            relationRow(user)
                        }
                        .buttonStyle(TVRelationRowButtonStyle())
                        .focused($focused, equals: .user(user.id))
                        .accessibilityLabel(
                            "\(user.name)\(user.signature.isEmpty ? "" : "，\(user.signature)")"
                        )
                        .accessibilityHint("打开作者主页")
                        .accessibilityIdentifier("doutv.relations.user")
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
                    }
                }
                .padding(.horizontal, TVDesign.panelContentInset)
                .padding(.vertical, TVDesign.panelSectionSpacing)
            }
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    private func relationRow(_ user: FeedRelationUser) -> some View {
        HStack(spacing: 17) {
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
                Text(user.signature.isEmpty ? "抖音用户" : user.signature)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(TVDesign.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && pager.hasMore) else { return }
        if reset {
            guard !loading else { return }
            pager.reset()
            errorMessage = nil
        }
        loading = true
        defer { loading = false }
        do {
            let page = try await model.fetchRelationUsers(
                selectedKind,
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
            focused = .user(first.id)
        } else {
            focused = .retry
        }
        resetFocus(in: panelFocusScope)
    }

    private func focusError() async {
        try? await Task.sleep(for: .milliseconds(120))
        focused = .retry
        resetFocus(in: panelFocusScope)
    }

    private func select(_ relation: FeedRelationKind) {
        guard relation != selectedKind, !loading else { return }
        selectedKind = relation
        Task { await load(reset: true) }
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
                    .fill(isFocused ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        isFocused ? Color.white : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.015 : 1)
            .shadow(color: isFocused ? .white.opacity(0.18) : .clear, radius: 12)
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
