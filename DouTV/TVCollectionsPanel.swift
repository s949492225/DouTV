import DouTVCore
import SwiftUI

struct TVCollectionsPanel: View {
    @ObservedObject var model: FeedViewModel
    let onClose: () -> Void
    let onPlay: () -> Void

    @Environment(\.resetFocus) private var resetFocus
    @FocusState private var focused: CollectionFocus?
    @Namespace private var panelFocusScope
    @State private var selectedKind = DouyinCollectionKind.mix
    @State private var topics: [DouyinCollectionTopic] = []
    @State private var cursor = "0"
    @State private var hasMore = false
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var openingTopicID: String?

    private enum CollectionFocus: Hashable {
        case tab(DouyinCollectionKind)
        case topic(String)
        case retry
    }

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.12))
            tabs
            Divider().overlay(Color.white.opacity(0.1))
            content
        }
        .tvFrostedPanel(shape: TVDesign.floatingPageShape)
        .focusSection()
        .focusScope(panelFocusScope)
        .defaultFocus($focused, .tab(.mix))
        .onExitCommand(perform: onClose)
        .onAppear {
            focused = .tab(selectedKind)
            resetFocus(in: panelFocusScope)
        }
        .task {
            await load(reset: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.collections.panel")
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("收藏专题")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("音乐、合集与短剧")
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
        .padding(
            .horizontal,
            TVDesign.panelHeaderInset + TVDesign.focusClearance
        )
        .padding(.top, TVDesign.panelTopInset)
        .padding(.bottom, TVDesign.panelSectionSpacing)
    }

    private var tabs: some View {
        HStack(spacing: TVDesign.controlSpacing) {
            ForEach(DouyinCollectionKind.allCases) { kind in
                Button {
                    select(kind)
                } label: {
                    Label(kind.title, systemImage: kind.symbol)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 58)
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .tab(kind))
                .accessibilityIdentifier("doutv.collections.tab.\(kind.rawValue)")
            }
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .padding(.vertical, TVDesign.panelSectionSpacing)
    }

    @ViewBuilder
    private var content: some View {
        if loading, topics.isEmpty {
            ProgressView("正在加载收藏\(selectedKind.title)")
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if topics.isEmpty, let errorMessage {
            VStack(spacing: 18) {
                Image(systemName: "rectangle.stack.badge.exclamationmark")
                    .font(.system(size: 46, weight: .light))
                Text(errorMessage)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.collections.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if topics.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    "暂无收藏\(selectedKind.title)",
                    systemImage: selectedKind.symbol
                )
                Button("重新加载") {
                    Task { await load(reset: true) }
                }
                .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Capsule())))
                .focused($focused, equals: .retry)
                .accessibilityIdentifier("doutv.collections.retry")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(topics) { topic in
                        Button {
                            Task { await open(topic) }
                        } label: {
                            topicCard(topic)
                        }
                        .buttonStyle(TVCollectionCardStyle())
                        .focused($focused, equals: .topic(topic.id))
                        .disabled(openingTopicID != nil)
                        .accessibilityLabel(topicAccessibilityLabel(topic))
                        .accessibilityHint("播放收藏专题中的作品")
                        .accessibilityIdentifier("doutv.collections.topic")
                        .onAppear {
                            if topic.id == topics.last?.id, hasMore, !loading {
                                Task { await load(reset: false) }
                            }
                        }
                    }
                }
                .padding(
                    .horizontal,
                    TVDesign.panelContentInset + TVDesign.focusClearance
                )
                .padding(.vertical, TVDesign.panelSectionSpacing)

                if loading || openingTopicID != nil {
                    ProgressView()
                        .controlSize(.large)
                        .padding(.bottom, 24)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    private func topicCard(_ topic: DouyinCollectionTopic) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                TVRemoteImage(url: topic.cover.flatMap(validatedHTTPURL)) {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.11),
                            Color.black.opacity(0.76)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: selectedKind.symbol)
                            .font(.system(size: 42, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.2), .black.opacity(0.9)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: geometry.size.width, height: geometry.size.height)

                VStack(alignment: .leading, spacing: 7) {
                    Text(topic.name.isEmpty ? selectedKind.title : topic.name)
                        .font(.system(size: TVDesign.bodySize, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    HStack(spacing: 10) {
                        if !topic.author.isEmpty {
                            Text(topic.author)
                        }
                        if topic.episodes > 0 {
                            Text("\(topic.episodes) 集")
                        } else if topic.duration > 0 {
                            Text(FeedFormatting.duration(topic.duration))
                        }
                    }
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                }
                .padding(18)
            }
        }
        .frame(height: 230)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TVDesign.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private func select(_ kind: DouyinCollectionKind) {
        guard kind != selectedKind, !loading else { return }
        selectedKind = kind
        Task { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard reset || (!loading && hasMore) else { return }
        let requestedKind = selectedKind
        if reset {
            guard !loading else { return }
            topics = []
            cursor = "0"
            hasMore = false
            errorMessage = nil
        }
        loading = true
        defer { loading = false }
        do {
            let requestedCursor = cursor
            let page = try await model.fetchCollectionTopics(
                requestedKind,
                cursor: requestedCursor
            )
            guard requestedKind == selectedKind else { return }
            var seen = Set(topics.map(\.id))
            topics.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            cursor = page.cursor
            hasMore = page.hasMore
                && page.cursor != requestedCursor
                && !page.items.isEmpty
            errorMessage = nil
            if reset {
                await focusFirstTopic()
            }
        } catch {
            guard requestedKind == selectedKind else { return }
            errorMessage = error.localizedDescription
            if reset {
                await focusRetry()
            }
        }
    }

    private func open(_ topic: DouyinCollectionTopic) async {
        guard openingTopicID == nil else { return }
        openingTopicID = topic.id
        defer { openingTopicID = nil }
        do {
            let page = try await model.fetchCollectionVideos(
                selectedKind,
                topicID: topic.id
            )
            guard let first = page.items.first else {
                throw DouyinClientError.actionDenied(
                    "这个收藏\(selectedKind.title)暂时没有可播放作品"
                )
            }
            model.playCollectionVideos(page.items, startID: first.id)
            onPlay()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func focusFirstTopic() async {
        try? await Task.sleep(for: .milliseconds(180))
        if let first = topics.first {
            focused = .topic(first.id)
        } else {
            focused = .retry
        }
        resetFocus(in: panelFocusScope)
    }

    private func focusRetry() async {
        try? await Task.sleep(for: .milliseconds(120))
        focused = .retry
        resetFocus(in: panelFocusScope)
    }

    private func topicAccessibilityLabel(_ topic: DouyinCollectionTopic) -> String {
        [
            topic.name,
            topic.author,
            topic.episodes > 0 ? "\(topic.episodes) 集" : nil,
            topic.duration > 0 ? FeedFormatting.duration(topic.duration) : nil
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        .joined(separator: "，")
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

private struct TVCollectionCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVCollectionCardBody(configuration: configuration)
    }
}

private struct TVCollectionCardBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(
                    cornerRadius: TVDesign.cardCornerRadius,
                    style: .continuous
                )
                .tvStrokeInside(
                    isFocused ? Color.white : Color.white.opacity(0.08),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.035 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.24) : .black.opacity(0.3),
                radius: isFocused ? 18 : 8,
                y: isFocused ? 0 : 4
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}
