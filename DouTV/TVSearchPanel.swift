import DouTVCore
import SwiftUI

struct TVSearchPanel: View {
    @ObservedObject var model: FeedViewModel
    var onDismiss: (() -> Void)? = nil
    let onShowNavigation: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var showLogin = false
    @State private var showKeyboard = false
    @State private var showAllHotSearches = false
    @FocusState private var focused: SearchFocus?

    private enum SearchFocus: Hashable {
        case field
        case submit
        case result(String)
        case history(String)
        case clearHistory
        case hot(String)
        case expandHot
        case retryHot
        case more
    }

    private let hotSearchPreviewLimit = 9
    private let columns = [
        GridItem(.adaptive(minimum: 330, maximum: 430), spacing: 24)
    ]

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            TVPageGlassScaffold(
                accessibilityIdentifier: "doutv.search.page.surface"
            ) {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    searchBar
                    results
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onAppear {
            query = model.searchKeyword
        }
        .task {
            await model.loadHotSearch()
        }
        .defaultFocus($focused, .field)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            focused = .field
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }
            Task { await model.search(query) }
        }) {
            TVLoginView(model: model, login: model.login)
        }
        .fullScreenCover(
            isPresented: $showKeyboard,
            onDismiss: {
                focused = .field
            }
        ) {
            TVSearchInput(model: model, initialQuery: query) { value in
                query = value
                Task { await model.search(value) }
            }
        }
        .onExitCommand(perform: onShowNavigation)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("搜索")
                    .font(.system(size: TVDesign.heroSize, weight: .bold))
                Text("查找作者、作品与抖音热榜")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
        }
    }

    private var searchBar: some View {
        HStack(spacing: 18) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 29, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .frame(width: 34)

            Button {
                showKeyboard = true
            } label: {
                HStack(spacing: 12) {
                    Text(
                        query.isEmpty
                            ? "搜索抖音内容"
                            : query
                    )
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(
                            query.isEmpty
                                ? Color.white.opacity(0.48)
                                : Color.white
                        )
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if query.isEmpty {
                        Image(systemName: "keyboard")
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(.white.opacity(0.34))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(TVSearchFieldStyle())
            .focusEffectDisabled()
            .focused($focused, equals: .field)
            .accessibilityLabel(
                query.isEmpty
                    ? "搜索抖音内容，按下输入"
                    : "当前搜索 \(query)，按下修改"
            )
            .accessibilityIdentifier("doutv.search.field")

            Button {
                Task { await model.search(query) }
            } label: {
                Label("搜索", systemImage: "magnifyingglass")
            }
            .buttonStyle(TVSearchActionStyle())
            .focused($focused, equals: .submit)
            .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("doutv.search.submit")
        }
        .padding(.leading, 26)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(
                    isSearchControlFocused
                        ? Color.white.opacity(0.92)
                        : Color.white.opacity(TVDesign.glassBorderOpacity),
                    lineWidth: isSearchControlFocused ? 2 : 1
                )
                .clipShape(
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("搜索栏")
                .accessibilityIdentifier("doutv.search.bar")
        }
        .shadow(
            color: isSearchControlFocused
                ? .black.opacity(0.58)
                : .black.opacity(0.34),
            radius: isSearchControlFocused ? 24 : 16,
            y: 10
        )
        .scaleEffect(isSearchControlFocused ? 1.006 : 1)
        .animation(.easeOut(duration: 0.14), value: isSearchControlFocused)
    }

    private var isSearchControlFocused: Bool {
        focused == .field || focused == .submit
    }

    @ViewBuilder
    private var results: some View {
        if model.searchLoading && model.searchResults.isEmpty {
            VStack(spacing: 18) {
                ProgressView().controlSize(.large)
                Text("正在搜索…")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.searchError, model.searchResults.isEmpty {
            VStack(spacing: 18) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 46, weight: .light))
                Text(error)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .multilineTextAlignment(.center)
                Button("重试") {
                    Task { await model.search(query) }
                }
                .buttonStyle(TVSearchActionStyle())
                if !model.isLoggedIn {
                    Button("登录抖音") {
                        showLogin = true
                    }
                    .buttonStyle(TVSearchActionStyle())
                    .accessibilityIdentifier("doutv.search.login")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.searchResults.isEmpty {
            ScrollView {
                emptySearchState
            }
            .scrollIndicators(.hidden)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 26) {
                    ForEach(model.searchResults) { item in
                        Button {
                            model.playSearchResult(item)
                            close()
                        } label: {
                            resultCard(item)
                        }
                        .buttonStyle(SearchResultCardStyle())
                        .focused($focused, equals: .result(item.id))
                        .accessibilityLabel(
                            "\(item.desc.isEmpty ? "抖音作品" : item.desc)，作者 \(item.author.name)，\(FeedFormatting.compactCount(item.stats.digg)) 个赞"
                        )
                        .accessibilityIdentifier("doutv.search.result")
                    }
                    if model.searchHasMore {
                        Button {
                            Task { await model.loadMoreSearch() }
                        } label: {
                            VStack(spacing: 12) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 42, weight: .light))
                                Text("加载更多")
                                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 220)
                        }
                        .buttonStyle(SearchResultCardStyle())
                        .focused($focused, equals: .more)
                    }
                }
                .padding(.bottom, 30)
            }
        }
    }

    private func close() {
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }

    @ViewBuilder
    private var emptySearchState: some View {
        VStack(alignment: .leading, spacing: 24) {
            if model.searchHistory.isEmpty {
                ContentUnavailableView(
                    "搜索你想看的内容",
                    systemImage: "magnifyingglass",
                    description: Text("搜索作者、作品或话题")
                )
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                recentSearchPanel
            }
            hotSearchPanel
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var recentSearchPanel: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("最近搜索")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Spacer()
                Button("清除记录") {
                    model.clearSearchHistory()
                }
                .buttonStyle(TVSearchActionStyle())
                .focused($focused, equals: .clearHistory)
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3),
                spacing: 16
            ) {
                ForEach(model.searchHistory, id: \.self) { keyword in
                    Button {
                        runSearch(keyword)
                    } label: {
                        Label(keyword, systemImage: "clock.arrow.circlepath")
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 68)
                    }
                    .buttonStyle(TVSearchHistoryStyle())
                    .focused($focused, equals: .history(keyword))
                    .accessibilityIdentifier("doutv.search.history")
                }
            }
        }
        .padding(TVDesign.panelContentInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: false)
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.search.history.panel")
    }

    private var hotSearchPanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("抖音热榜")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Spacer()
                if model.hotSearchLoading {
                    ProgressView().controlSize(.small)
                }
            }

            if model.hotSearchWords.isEmpty {
                if let error = model.hotSearchError {
                    HStack(spacing: 16) {
                        Text(error)
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                            .lineLimit(2)
                        Button("重试") {
                            Task { await model.loadHotSearch(force: true) }
                        }
                        .buttonStyle(TVSearchActionStyle())
                        .focused($focused, equals: .retryHot)
                    }
                } else {
                    Text("正在从网络加载热榜")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3),
                    spacing: 16
                ) {
                    ForEach(visibleHotSearchWords) { item in
                        Button {
                            runSearch(item.word)
                        } label: {
                            HStack(spacing: 14) {
                                if let position = item.position {
                                    Text("\(position)")
                                        .font(.system(size: TVDesign.bodySize, weight: .bold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundStyle(position <= 3 ? TVDesign.accent : TVDesign.secondaryText)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                Text(item.word)
                                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                if item.hot > 0 {
                                    Text(FeedFormatting.compactCount(item.hot))
                                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                                        .foregroundStyle(TVDesign.secondaryText)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 68)
                        }
                        .buttonStyle(TVSearchHistoryStyle())
                        .focused($focused, equals: .hot(item.word))
                        .accessibilityIdentifier("doutv.search.hot")
                    }
                }

                if model.hotSearchWords.count > hotSearchPreviewLimit,
                   !showAllHotSearches {
                    Button {
                        revealAllHotSearches()
                    } label: {
                        HStack {
                            Spacer(minLength: 0)
                            Label(
                                "查看完整热榜（\(model.hotSearchWords.count)）",
                                systemImage: "chevron.down"
                            )
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                    }
                    .buttonStyle(TVSearchHistoryStyle())
                    .focused($focused, equals: .expandHot)
                    .accessibilityIdentifier("doutv.search.hot.more")
                }
            }
        }
        .padding(TVDesign.panelContentInset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: false)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.search.hot.panel")
        .focusSection()
    }

    private var visibleHotSearchWords: [DouyinHotSearchWord] {
        guard !showAllHotSearches else {
            return model.hotSearchWords
        }
        return Array(model.hotSearchWords.prefix(hotSearchPreviewLimit))
    }

    private func runSearch(_ keyword: String) {
        query = keyword
        Task { await model.search(keyword) }
    }

    private func revealAllHotSearches() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showAllHotSearches = true
        }
        guard
            model.hotSearchWords.count > hotSearchPreviewLimit,
            let next = model.hotSearchWords.dropFirst(hotSearchPreviewLimit).first
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            focused = .hot(next.word)
        }
    }

    private func resultCard(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TVRemoteImage(
                url: item.coverURL,
                loadedAccessibilityIdentifier: "doutv.search.result.cover"
            ) {
                LinearGradient(
                    colors: [Color.white.opacity(0.12), Color.white.opacity(0.03)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .frame(height: 230)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            Text(item.desc.isEmpty ? "抖音作品" : item.desc)
                .font(.system(size: TVDesign.bodySize, weight: .semibold))
                .lineLimit(2)
                .foregroundStyle(.white)
            HStack {
                Text("@\(item.author.name)")
                    .lineLimit(1)
                Spacer()
                Label(FeedFormatting.compactCount(item.stats.digg), systemImage: "heart.fill")
            }
            .font(.system(size: TVDesign.secondarySize, weight: .medium))
            .foregroundStyle(TVDesign.secondaryText)
        }
        .padding(14)
        .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct TVSearchFieldStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

private struct TVSearchInput: View {
    @ObservedObject var model: FeedViewModel
    let onSearch: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case draft
        case suggestion(String)
        case submit
    }

    init(
        model: FeedViewModel,
        initialQuery: String,
        onSearch: @escaping (String) -> Void
    ) {
        self.model = model
        self.onSearch = onSearch
        _draft = State(initialValue: initialQuery)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 28) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("搜索抖音")
                            .font(.system(size: TVDesign.titleSize, weight: .bold))
                        Text("输入作者、作品或话题")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                    Spacer()
                }

                TextField("搜索抖音内容", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .padding(.horizontal, 24)
                    .frame(minHeight: 104)
                    .background(
                        .white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                    )
                    .focused($focused, equals: .draft)
                    .onSubmit(submit)
                    .accessibilityIdentifier("doutv.search.keyboard.field")

                if !model.searchSuggestions.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(Array(model.searchSuggestions.prefix(8).enumerated()), id: \.offset) {
                                _, suggestion in
                                Button {
                                    draft = suggestion
                                    focused = .draft
                                } label: {
                                    Label(suggestion, systemImage: "magnifyingglass")
                                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                                        .padding(.horizontal, 20)
                                        .frame(minHeight: 66)
                                }
                                .buttonStyle(TVSearchActionStyle())
                                .focused($focused, equals: .suggestion(suggestion))
                                .accessibilityIdentifier("doutv.search.keyboard.suggestion")
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                HStack(spacing: 16) {
                    Spacer()
                    Button {
                        submit()
                    } label: {
                        Label("搜索", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(TVSearchActionStyle())
                    .focused($focused, equals: .submit)
                    .disabled(
                        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    .accessibilityIdentifier("doutv.search.keyboard.submit")
                }
            }
            .padding(TVDesign.dialogContentInset)
            .frame(width: 900)
            .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: true)
        }
        .defaultFocus($focused, .draft)
        .task {
            try? await Task.sleep(for: .milliseconds(260))
            focused = .draft
        }
        .task(id: draft) {
            await model.loadSearchSuggestions(draft)
        }
        .onExitCommand {
            dismiss()
        }
    }

    private func submit() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        draft = value
        onSearch(value)
        dismiss()
    }
}

private struct TVSearchActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVSearchActionBody(configuration: configuration)
    }
}

private struct TVSearchActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: TVDesign.bodySize, weight: .bold))
            .padding(.horizontal, 22)
            .frame(minWidth: 164, minHeight: 74)
            .foregroundStyle(
                isFocused
                    ? Color.black.opacity(0.9)
                    : Color.white.opacity(isEnabled ? 1 : 0.42)
            )
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        isFocused
                            ? AnyShapeStyle(Color.white.opacity(0.94))
                            : AnyShapeStyle(Color.white.opacity(0.06))
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .tvStrokeInside(
                        isFocused
                            ? Color.white
                            : Color.white.opacity(isEnabled ? 0.15 : 0.05),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.035 : 1)
            .shadow(
                color: isFocused ? .black.opacity(0.5) : .clear,
                radius: 16,
                y: 7
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct SearchResultCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SearchResultCardBody(configuration: configuration)
    }
}

private struct TVSearchHistoryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVSearchHistoryBody(configuration: configuration)
    }
}

private struct TVSearchHistoryBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black.opacity(0.9) : Color.white)
            .padding(.horizontal, 18)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isFocused
                            ? AnyShapeStyle(Color.white.opacity(0.94))
                            : AnyShapeStyle(Color.white.opacity(0.06))
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.025 : 1)
            .shadow(color: isFocused ? .black.opacity(0.36) : .clear, radius: 12, y: 5)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
    }
}

private struct SearchResultCardBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.045 : 1)
            .shadow(
                color: isFocused ? .white.opacity(0.22) : .black.opacity(0.25),
                radius: isFocused ? 18 : 8,
                y: 6
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
