import DouTVCore
import SwiftUI

struct TVNoticesPanel: View {
    @ObservedObject var model: FeedViewModel
    let onClose: () -> Void
    let onPlay: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: NoticeFocus?
    @Namespace private var panelFocusScope
    @State private var items: [DouyinNoticeItem] = []
    @State private var maxTime: Double = 0
    @State private var hasMore = false
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var openingNoticeID: String?
    @State private var selectedGroup = DouyinNoticeGroup.all

    private enum NoticeFocus: Hashable {
        case group(DouyinNoticeGroup)
        case notice(String)
        case retry
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            groupSelector
            Divider().overlay(Color.white.opacity(0.1))
            content
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape)
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .group(.all))
        .onExitCommand(perform: onClose)
        .onAppear {
            focused = .group(selectedGroup)
            resetFocus(in: panelFocusScope)
        }
        .task {
            await load(reset: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("消息与互动")
        .accessibilityIdentifier("doutv.notices.panel")
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("消息与互动")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text(headerSubtitle)
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
        .padding(.horizontal, TVDesign.panelHeaderInset)
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var headerSubtitle: String {
        if loading, items.isEmpty {
            return "\(selectedGroup.title) · 正在从网络加载"
        }
        return items.isEmpty
            ? selectedGroup.title
            : "\(selectedGroup.title) · \(items.count) 条"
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
                .accessibilityIdentifier("doutv.notices.group.\(group.id)")
            }
        }
        .padding(.horizontal, TVDesign.panelContentInset)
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
                .accessibilityIdentifier("doutv.notices.retry")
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
                .accessibilityIdentifier("doutv.notices.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: TVDesign.controlSpacing) {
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
                .padding(.horizontal, TVDesign.panelContentInset)
                .padding(.vertical, TVDesign.panelSectionSpacing)
            }
            .scrollIndicators(.hidden)
            .focusSection()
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
            .buttonStyle(TVNoticeRowButtonStyle())
            .focused($focused, equals: .notice(notice.id))
            .disabled(openingNoticeID != nil)
            .accessibilityLabel(noticeAccessibilityLabel(notice))
            .accessibilityHint("打开相关作品")
            .accessibilityIdentifier("doutv.notices.item")
        } else {
            noticeRow(notice)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.white.opacity(0.035))
                )
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("doutv.notices.item")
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
        openingNoticeID = notice.id
        defer { openingNoticeID = nil }
        do {
            let item = try await model.fetchNoticeVideo(notice)
            model.playSingleNoticeVideo(item)
            onPlay()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        if reset {
            guard !loading else { return }
            items = []
            maxTime = 0
            hasMore = false
            errorMessage = nil
        }
        loading = true
        defer { loading = false }
        do {
            let requestedGroup = selectedGroup
            let page = try await model.fetchNotices(
                group: requestedGroup,
                maxTime: reset ? 0 : maxTime
            )
            guard requestedGroup == selectedGroup else { return }
            var seen = Set(items.map(\.id))
            items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            maxTime = page.maxTime
            hasMore = page.hasMore
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            if reset {
                await focusRetry()
            }
        }
    }

    private func focusRetry() async {
        try? await Task.sleep(for: .milliseconds(120))
        focused = .retry
        resetFocus(in: panelFocusScope)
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

private struct TVNoticeRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVNoticeRowButtonBody(configuration: configuration)
    }
}

private struct TVNoticeRowButtonBody: View {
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
