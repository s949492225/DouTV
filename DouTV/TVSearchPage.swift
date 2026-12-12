import DouTVCore
import SwiftUI
import UIKit

struct TVSearchPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var appRouter: TVAppRootRouter
    var onDismiss: (() -> Void)? = nil
    let onShowNavigation: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var searchFocusScope
    @State private var query = ""
    @State private var showLogin = false
    @State private var showKeyboard = false
    @State private var showAllHotSearches = false
    @State private var authorTarget: FeedItem?
    @State private var authorPanelSourceFocus: SearchFocus?
    @State private var suppressNavigationUntil: TimeInterval = 0
    @State private var livePlaybackSourceRoomID: String?
    @State private var pendingResultFocusScope: DouyinSearchScope?
    @State private var suppressScopeResultAutofocus = false
    @State private var resultsFocusGeneration = 0
    @State private var pendingGeneralUserNavigation = false
    @State private var explicitResultFocusGeneration = 0
    @State private var suppressDefaultSearchFocus = false
    @State private var authorPanelFocusTask: Task<Void, Never>?
    @State private var liveResultFocusTask: Task<Void, Never>?
    @FocusState private var focused: SearchFocus?

    private enum SearchFocus: Hashable {
        case field
        case submit
        case scope(DouyinSearchScope)
        case result(String)
        case history(String)
        case clearHistory
        case hot(String)
        case expandHot
        case retryHot
        case retryResults
        case more

        var isResult: Bool {
            switch self {
            case .result, .more:
                true
            default:
                false
            }
        }
    }

    private let hotSearchPreviewLimit = 9
    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 16),
        count: 6
    )
    private let userColumns = [
        GridItem(.flexible(), spacing: 20),
        GridItem(.flexible(), spacing: 20)
    ]

    var body: some View {
        ZStack {
            TVAmbientBackdrop(item: model.current)
            TVPageScaffold(
                accessibilityIdentifier: "doutv.search.page.surface"
            ) {
                VStack(alignment: .leading, spacing: TVDesign.moduleSpacing) {
                    header
                    searchBar
                        .id("search.bar.\(resultsFocusGeneration)")
                    scopeSelector
                        .id("search.scopes.\(resultsFocusGeneration)")
                    results
                        .id("search.results.\(resultsFocusGeneration)")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .disabled(authorTarget != nil)
            .accessibilityHidden(authorTarget != nil)

            if let authorTarget {
                GeometryReader { proxy in
                    TVAuthorPanel(
                        model: model,
                        item: authorTarget,
                        onClose: closeAuthorPanel
                    )
                    .frame(
                        width: min(
                            TVDesign.trailingPanelWidth,
                            max(
                                0,
                                proxy.size.width
                                    - TVDesign.floatingPageInset * 2
                            )
                        ),
                        height: min(
                            TVDesign.authorPageHeight,
                            max(
                                0,
                                proxy.size.height
                                    - TVDesign.floatingPageInset * 2
                            )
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
        .onAppear {
            query = model.searchKeyword
        }
        .focusScope(searchFocusScope)
        .overlay {
            TVRemoteInputObserver(
                isActive: capturesSearchFocusNavigation,
                captureDirectionalPresses: {
                    capturesSearchFocusNavigation
                },
                onDirectionBegan: handleSearchFocusDirection,
                onHoldBegan: { _ in },
                onDirectionEnded: { _, _ in }
            )
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
        }
        .task {
            await model.loadHotSearch()
        }
        .defaultFocus(
            $focused,
            suppressDefaultSearchFocus ? nil : .field
        )
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            guard
                !Task.isCancelled,
                authorTarget == nil,
                !appRouter.hasPageRoutes,
                !suppressDefaultSearchFocus,
                focused == nil
            else {
                return
            }
            focused = .field
        }
        .onChange(of: focused) { _, target in
            guard let target else { return }
            if case let .scope(scope) = target {
                if pendingResultFocusScope != scope {
                    pendingResultFocusScope = nil
                }
                model.selectSearchScope(scope)
            } else if focusAllowsResultTransition(target) == false {
                pendingResultFocusScope = nil
            }
            if case .scope = target {
                return
            }
            suppressScopeResultAutofocus = false
        }
        .task(id: focused) {
            guard case let .scope(scope) = focused else { return }
            do {
                try await Task.sleep(for: .milliseconds(140))
            } catch {
                return
            }
            guard focused == .scope(scope), !model.searchKeyword.isEmpty else {
                return
            }
            pendingResultFocusScope = scope
            await model.loadSelectedSearchScope()
            guard !suppressScopeResultAutofocus else {
                pendingResultFocusScope = nil
                return
            }
            focusPendingSearchResultIfReady()
        }
        .fullScreenCover(isPresented: $showLogin, onDismiss: {
            suppressNavigationUntil =
                ProcessInfo.processInfo.systemUptime + 0.35
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }
            submitSearch(query)
        }) {
            TVLoginDialog(model: model, login: model.login)
        }
        .fullScreenCover(
            isPresented: $showKeyboard,
            onDismiss: {
                suppressNavigationUntil =
                    ProcessInfo.processInfo.systemUptime + 0.35
                focused = .field
                focusPendingSearchResultIfReady()
            }
        ) {
            TVSearchInputDialog(model: model, initialQuery: query) { value in
                query = value
                submitSearch(value)
            }
        }
        .onChange(of: model.livePlaybackContext) { previous, current in
            guard previous != nil, current == nil else { return }
            suppressDefaultSearchFocus = true
            restoreLiveResultFocus()
        }
        .onChange(of: model.currentAccountCacheScope) { previous, current in
            guard previous != current else { return }
            guard model.accountScopeChangeInvalidatesPresentation else {
                return
            }
            pendingResultFocusScope = nil
            suppressDefaultSearchFocus = true
            resultsFocusGeneration &+= 1
            focused = nil
            Task { @MainActor in
                await Task.yield()
                guard !Task.isCancelled else { return }
                focused = .field
                suppressDefaultSearchFocus = false
                resetFocus(in: searchFocusScope)
            }
        }
        .onChange(of: model.searchLoading) { _, loading in
            guard !loading else { return }
            focusPendingSearchResultIfReady()
            focusSearchErrorIfNeeded()
        }
        .onMoveCommand { direction in
            suppressDefaultSearchFocus = false
            if direction == .up, focused?.isResult == true {
                focused = .scope(model.searchScope)
                return
            }
            if direction == .down,
               model.searchScope == .general,
               let user = model.generalSearchUsers.first,
               focused == .result(user.id),
               let firstVideo = model.searchResults.first {
                focused = .result(firstVideo.id)
                return
            }
            switch (focused, direction) {
            case (.field?, .down), (.submit?, .down):
                pendingResultFocusScope = nil
                focused = .scope(model.searchScope)
            case (.scope?, .up), (.retryResults?, .up):
                pendingResultFocusScope = nil
                focused = .field
            default:
                break
            }
        }
        .onExitCommand(perform: handleSearchMenu)
        .onDisappear {
            authorPanelFocusTask?.cancel()
            authorPanelFocusTask = nil
            liveResultFocusTask?.cancel()
            liveResultFocusTask = nil
            suppressDefaultSearchFocus = false
        }
    }

    private var header: some View {
        TVPageMenuTitleRow(
            title: "搜索",
            accessibilityIdentifier: "doutv.search.title"
        )
    }

    private var searchBar: some View {
        HStack(spacing: 18) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 29, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .frame(width: 34)
                .padding(.leading, TVDesign.inputHorizontalInset)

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
                        .frame(maxHeight: .infinity, alignment: .center)
                    Spacer(minLength: 0)
                    if query.isEmpty {
                        Image(systemName: "keyboard")
                            .font(.system(size: TVDesign.secondarySize, weight: .medium))
                            .foregroundStyle(.white.opacity(0.34))
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .leading
                )
                .contentShape(
                    RoundedRectangle(
                        cornerRadius: TVDesign.inputCornerRadius,
                        style: .continuous
                    )
                )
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
                submitSearch(query)
            } label: {
                Label("搜索", systemImage: "magnifyingglass")
            }
            .buttonStyle(TVSearchActionStyle())
            .focused($focused, equals: .submit)
            .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("doutv.search.submit")
        }
        .padding(.horizontal, 6)
        .frame(
            maxWidth: .infinity,
            alignment: .leading
        )
        .frame(height: TVDesign.inputHeight)
        .background {
            TVAdaptiveGlassFill(
                shape: RoundedRectangle(
                    cornerRadius: TVDesign.inputCornerRadius,
                    style: .continuous
                )
            )
        }
        .overlay {
            RoundedRectangle(
                cornerRadius: TVDesign.inputCornerRadius,
                style: .continuous
            )
                .strokeBorder(
                    isSearchControlFocused
                        ? Color.white.opacity(0.92)
                        : Color.white.opacity(TVDesign.glassBorderOpacity),
                    lineWidth: isSearchControlFocused ? 3 : 1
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
        .tvFocusGlow(
            isFocused: isSearchControlFocused,
            opacity: 0.22,
            radius: 18
        )
        .scaleEffect(
            isSearchControlFocused
                ? TVDesign.inputFocusedScale
                : 1
        )
        .animation(.easeOut(duration: 0.14), value: isSearchControlFocused)
    }

    private var scopeSelector: some View {
        HStack(spacing: 26) {
            ForEach(DouyinSearchScope.allCases) { scope in
                Button {
                    Task { await model.loadSelectedSearchScope() }
                } label: {
                    VStack(spacing: 7) {
                        Text(scope.title)
                            .font(
                                .system(
                                    size: TVDesign.bodySize,
                                    weight: model.searchScope == scope
                                        ? .semibold
                                        : .regular
                                )
                            )
                        Capsule()
                            .fill(
                                model.searchScope == scope
                                    ? Color.white
                                    : Color.clear
                            )
                            .frame(width: 28, height: 4)
                    }
                    .frame(minWidth: 72, minHeight: 64, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SearchScopeTabStyle())
                .focused($focused, equals: .scope(scope))
                .accessibilityIdentifier("doutv.search.scope.\(scope.rawValue)")
                .accessibilityValue(
                    model.searchScope == scope ? "已选择" : "未选择"
                )
                .onMoveCommand { direction in
                    if direction == .up {
                        focused = .field
                        return
                    }
                    if direction == .down {
                        focusFirstResultForUserDirection(scope)
                        return
                    }
                    guard direction == .left || direction == .right else {
                        return
                    }
                    suppressScopeResultAutofocus = true
                    moveScope(
                        from: scope,
                        direction: direction
                    )
                }
            }
            Spacer(minLength: 0)
        }
        .padding(
            .horizontal,
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .focusSection()
    }

    private var isSearchControlFocused: Bool {
        focused == .field || focused == .submit
    }

    private var capturesSearchFocusNavigation: Bool {
        guard authorTarget == nil, !showKeyboard else { return false }
        if pendingGeneralUserNavigation {
            return true
        }
        if case .scope = focused {
            return true
        }
        return false
    }

    private func handleSearchFocusDirection(
        _ type: UIPress.PressType
    ) {
        if pendingGeneralUserNavigation {
            if type == .upArrow {
                pendingGeneralUserNavigation = false
                focused = .scope(.general)
                return
            }
            if type == .downArrow,
               let firstVideo = model.searchResults.first {
                pendingGeneralUserNavigation = false
                focused = .result(firstVideo.id)
            }
            return
        }
        guard case .scope(let scope) = focused else { return }
        switch type {
        case .upArrow:
            focused = .field
        case .downArrow:
            focusFirstResultForUserDirection(scope)
        case .leftArrow:
            moveScope(from: scope, direction: .left)
        case .rightArrow:
            moveScope(from: scope, direction: .right)
        default:
            break
        }
    }

    private func moveScope(
        from scope: DouyinSearchScope,
        direction: MoveCommandDirection
    ) {
        explicitResultFocusGeneration &+= 1
        let scopes = DouyinSearchScope.allCases
        guard
            let index = scopes.firstIndex(of: scope)
        else {
            return
        }
        let requested = direction == .left ? index - 1 : index + 1
        guard scopes.indices.contains(requested) else { return }
        focused = .scope(scopes[requested])
    }

    private func focusFirstResultForUserDirection(
        _ scope: DouyinSearchScope
    ) {
        explicitResultFocusGeneration &+= 1
        let generation = explicitResultFocusGeneration
        pendingResultFocusScope = scope
        Task { @MainActor in
            for _ in 0..<30 {
                guard
                    generation == explicitResultFocusGeneration,
                    authorTarget == nil,
                    !showKeyboard,
                    !showLogin,
                    !appRouter.hasPageRoutes,
                    scope == model.searchScope
                else {
                    return
                }
                if !model.searchLoading,
                   let target = firstResultFocus {
                    pendingResultFocusScope = nil
                    focused = target
                    return
                }
                try? await Task.sleep(
                    for: .milliseconds(100)
                )
            }
        }
    }

    private var firstResultFocus: SearchFocus? {
        switch model.searchScope {
        case .general:
            if let user = model.generalSearchUsers.first {
                return .result(user.id)
            }
            if let item = model.searchResults.first {
                return .result(item.id)
            }
        case .videos:
            if let item = model.searchVideoResults.first {
                return .result(item.id)
            }
        case .users:
            if let user = model.searchUsers.first {
                return .result(user.id)
            }
        case .live:
            if let room = model.searchLiveRooms.first {
                return .result(room.id)
            }
        }
        return nil
    }

    @ViewBuilder
    private var results: some View {
        Group {
            if model.searchLoading && currentScopeIsEmpty {
                VStack(spacing: 18) {
                    ProgressView().controlSize(.large)
                    Text("正在搜索\(model.searchScope.title)…")
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = model.searchError, currentScopeIsEmpty {
                VStack(spacing: 18) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 46, weight: .light))
                    Text(error)
                        .font(.system(size: TVDesign.bodySize, weight: .medium))
                        .foregroundStyle(TVDesign.secondaryText)
                        .multilineTextAlignment(.center)
                    Button("重试") {
                        submitSearch(query)
                    }
                    .buttonStyle(TVSearchActionStyle())
                    .focused($focused, equals: .retryResults)
                    if !model.isLoggedIn {
                        Button("登录抖音") {
                            showLogin = true
                        }
                        .buttonStyle(TVSearchActionStyle())
                        .accessibilityIdentifier("doutv.search.login")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if currentScopeIsEmpty {
                ScrollView {
                    emptySearchState
                }
                .scrollIndicators(.hidden)
            } else {
                switch model.searchScope {
                case .general:
                    generalResults
                case .videos:
                    videoResults
                case .users:
                    userResults
                case .live:
                    liveResults
                }
            }
        }
    }

    private var currentScopeIsEmpty: Bool {
        switch model.searchScope {
        case .general:
            model.searchResults.isEmpty && model.generalSearchUsers.isEmpty
        case .videos: model.searchVideoResults.isEmpty
        case .users: model.searchUsers.isEmpty
        case .live: model.searchLiveRooms.isEmpty
        }
    }

    private var currentScopeHasMore: Bool {
        switch model.searchScope {
        case .general: model.searchHasMore
        case .videos: model.searchVideoHasMore
        case .users: model.searchUsersHasMore
        case .live: model.searchLiveHasMore
        }
    }

    private var generalResults: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let user = model.generalSearchUsers.first {
                    Button {
                        openUser(user)
                    } label: {
                        searchUserRow(user)
                    }
                    .buttonStyle(SearchUserRowStyle())
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    .focused($focused, equals: .result(user.id))
                    .accessibilityHint("打开作者主页")
                    .accessibilityIdentifier("doutv.search.general.user")
                    .onMoveCommand { direction in
                        switch direction {
                        case .up:
                            focused = .scope(.general)
                        case .down:
                            guard
                                let firstVideo = model.searchResults.first
                            else {
                                return
                            }
                            focused = .result(firstVideo.id)
                        default:
                            return
                        }
                    }

                    Divider()
                        .overlay(Color.white.opacity(0.12))
                        .padding(.horizontal, 24)
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(model.searchResults) { item in
                        Button {
                            model.playSearchResult(item)
                            close()
                        } label: {
                            resultCard(item)
                        }
                        .buttonStyle(SearchResultCardStyle())
                        .focused($focused, equals: .result(item.id))
                        .accessibilityIdentifier("doutv.search.general.video")
                    }
                    if currentScopeHasMore {
                        loadMoreButton
                    }
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, TVDesign.safeAreaInset)
        }
        .scrollIndicators(.hidden)
    }

    private var videoResults: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(model.searchVideoResults) { item in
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
                if currentScopeHasMore {
                    loadMoreButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, TVDesign.safeAreaInset)
        }
        .scrollIndicators(.hidden)
    }

    private var userResults: some View {
        ScrollView {
            LazyVGrid(
                columns: userColumns,
                alignment: .leading,
                spacing: 16
            ) {
                ForEach(model.searchUsers) { user in
                    Button {
                        openUser(user)
                    } label: {
                        searchUserRow(user)
                    }
                    .buttonStyle(SearchUserRowStyle())
                    .frame(
                        maxWidth: .infinity,
                        alignment: .leading
                    )
                    .focused($focused, equals: .result(user.id))
                    .accessibilityLabel(
                        "\(user.name)，\(FeedFormatting.compactCount(user.followers)) 个粉丝"
                    )
                    .accessibilityHint("打开作者主页")
                    .accessibilityIdentifier("doutv.search.user")
                }
                if currentScopeHasMore {
                    loadMoreButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, TVDesign.safeAreaInset)
        }
        .scrollIndicators(.hidden)
    }

    private var liveResults: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(
                        .adaptive(minimum: 260, maximum: 340),
                        spacing: 24
                    )
                ],
                spacing: 26
            ) {
                ForEach(model.searchLiveRooms) { room in
                    Button {
                        playLiveResult(room)
                    } label: {
                        searchLiveCard(room)
                    }
                    .buttonStyle(SearchResultCardStyle())
                    .focused($focused, equals: .result(room.id))
                    .accessibilityLabel(
                        "\(room.title.isEmpty ? room.owner + " 的直播" : room.title)，\(room.viewers) 人观看"
                    )
                    .accessibilityIdentifier("doutv.search.live")
                }
                if currentScopeHasMore {
                    loadMoreButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, TVDesign.safeAreaInset)
        }
        .scrollIndicators(.hidden)
    }

    private var loadMoreButton: some View {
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
        .padding(.bottom, TVDesign.safeAreaInset)
    }

    private var recentSearchPanel: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("搜索历史")
                    .font(
                        .system(
                            size: TVDesign.pageContentTitleSize,
                            weight: .bold
                        )
                    )
                Spacer()
                Button("清空") {
                    model.clearSearchHistory()
                }
                .buttonStyle(TVSearchActionStyle())
                .focused($focused, equals: .clearHistory)
            }

            TVFlowLayout(spacing: 16) {
                ForEach(model.searchHistory, id: \.self) { keyword in
                    Button {
                        runSearch(keyword)
                    } label: {
                        Label(keyword, systemImage: "clock.arrow.circlepath")
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 22)
                            .frame(minHeight: 64)
                    }
                    .buttonStyle(TVSearchChipStyle())
                    .focused($focused, equals: .history(keyword))
                    .accessibilityIdentifier("doutv.search.history")
                }
            }
        }
        .padding(
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tvFrostedPanel(shape: TVDesign.floatingPageShape, elevated: false)
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.search.history.panel")
    }

    private var hotSearchPanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("抖音热搜")
                    .font(
                        .system(
                            size: TVDesign.pageContentTitleSize,
                            weight: .bold
                        )
                    )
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
        .padding(
            TVDesign.panelContentInset + TVDesign.focusClearance
        )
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
        submitSearch(keyword)
    }

    private func submitSearch(_ value: String) {
        let keyword = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        query = keyword
        pendingResultFocusScope = model.searchScope
        Task {
            switch model.searchScope {
            case .general:
                await model.searchGeneral(keyword)
            case .videos:
                await model.search(keyword)
            case .users:
                await model.searchUsers(keyword)
            case .live:
                await model.searchLive(keyword)
            }
            focusPendingSearchResultIfReady()
        }
    }

    private func focusPendingSearchResultIfReady() {
        guard
            !showKeyboard,
            !showLogin,
            !appRouter.hasPageRoutes,
            let scope = pendingResultFocusScope,
            scope == model.searchScope,
            !model.searchLoading,
            focused.map(focusAllowsResultTransition) ?? true,
            let target = firstResultFocus
        else {
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            guard
                !showKeyboard,
                !showLogin,
                !appRouter.hasPageRoutes,
                pendingResultFocusScope == scope,
                scope == model.searchScope,
                !model.searchLoading,
                focused.map(focusAllowsResultTransition) ?? true
            else {
                return
            }
            pendingResultFocusScope = nil
            focused = target
        }
    }

    private func restoreLiveResultFocus() {
        guard let roomID = livePlaybackSourceRoomID else { return }
        suppressDefaultSearchFocus = true
        liveResultFocusTask?.cancel()
        liveResultFocusTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    suppressDefaultSearchFocus = false
                }
                liveResultFocusTask = nil
            }
            try? await Task.sleep(for: .milliseconds(80))
            for _ in 0..<10 where appRouter.hasPageRoutes {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard
                !Task.isCancelled,
                model.livePlaybackContext == nil,
                !appRouter.hasPageRoutes
            else {
                return
            }
            resultsFocusGeneration &+= 1
            try? await Task.sleep(for: .milliseconds(120))
            for attempt in 0..<4 {
                if attempt > 0 {
                    try? await Task.sleep(
                        for: .milliseconds(80)
                    )
                }
                focused = .result(roomID)
                await Task.yield()
                guard
                    !Task.isCancelled,
                    model.livePlaybackContext == nil,
                    !appRouter.hasPageRoutes
                else {
                    return
                }
                resetFocus(in: searchFocusScope)
                if focused == .result(roomID), attempt == 3 {
                    break
                }
            }
        }
    }

    private func focusSearchErrorIfNeeded() {
        guard
            !showKeyboard,
            !showLogin,
            !appRouter.hasPageRoutes,
            model.searchError != nil,
            currentScopeIsEmpty,
            focused == nil || focused == .retryResults
        else {
            return
        }
        focused = .retryResults
    }

    private func focusAllowsResultTransition(_ focus: SearchFocus) -> Bool {
        switch focus {
        case .field, .submit, .history, .clearHistory, .hot, .expandHot,
             .retryHot, .retryResults:
            true
        case .scope, .result, .more:
            false
        }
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
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                Color.black.opacity(0.4)

                TVRemoteImage(
                    url: item.coverURL,
                    loadedAccessibilityIdentifier: "doutv.search.result.cover"
                ) {
                    LinearGradient(
                        colors: [Color.white.opacity(0.12), Color.black.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height
                )
                .clipped()

                VStack(alignment: .leading, spacing: 8) {
                    if !item.desc.isEmpty {
                        Text(item.desc)
                            .font(.system(size: TVDesign.bodySize, weight: .semibold))
                            .lineLimit(2)
                    }
                    Label(
                        FeedFormatting.compactCount(item.stats.digg),
                        systemImage: "heart.fill"
                    )
                    .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.72)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func searchUserRow(_ user: DouyinSearchUser) -> some View {
        HStack(alignment: .center, spacing: 18) {
            TVRemoteImage(url: validatedHTTPURL(user.avatar ?? "")) {
                Circle()
                    .fill(.white.opacity(0.12))
                    .overlay {
                        Text(String(user.name.prefix(1)))
                            .font(.system(size: 30, weight: .bold))
                    }
            }
            .frame(width: 72, height: 72)
            .clipShape(Circle())
            .overlay(alignment: .bottom) {
                if let roomID = user.liveRoomID, !roomID.isEmpty, roomID != "0" {
                    Text("直播中")
                        .font(.system(size: TVDesign.secondarySize, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(TVDesign.live, in: Capsule())
                        .offset(y: 5)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(user.name)
                    .font(.system(size: TVDesign.bodySize, weight: .semibold))
                    .lineLimit(1)
                Text(userFansLine(user))
                .font(.system(size: TVDesign.secondarySize, weight: .medium))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
                if !user.signature.isEmpty {
                    Text(user.signature)
                        .font(.system(size: TVDesign.secondarySize, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
    }

    private func userFansLine(_ user: DouyinSearchUser) -> String {
        let fans = "粉丝 \(FeedFormatting.compactCount(user.followers))"
        guard let ip = user.ip, !ip.isEmpty else { return fans }
        return "\(fans)  ·  \(ip)"
    }

    private func searchLiveCard(_ room: DouyinLiveRoom) -> some View {
        ZStack(alignment: .topLeading) {
            TVRemoteImage(url: validatedHTTPURL(room.cover ?? "")) {
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.12),
                        Color.black.opacity(0.86)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipped()

            Label("直播中", systemImage: "dot.radiowaves.left.and.right")
                .font(.system(size: TVDesign.secondarySize, weight: .heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(TVDesign.live, in: Capsule())
                .padding(14)

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(room.title.isEmpty ? room.owner : room.title)
                        .font(.system(size: TVDesign.bodySize, weight: .semibold))
                        .lineLimit(2)
                    Text(
                        room.viewers.isEmpty
                            ? room.owner
                            : "\(room.owner) · \(room.viewers) 人在看"
                    )
                    .font(.system(size: TVDesign.secondarySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [.clear, .black.opacity(0.76)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        }
    }

    private func openUser(_ user: DouyinSearchUser) {
        authorPanelFocusTask?.cancel()
        authorPanelFocusTask = nil
        authorPanelSourceFocus = focused
        authorTarget = FeedItem(
            id: "search-user-\(user.id)",
            desc: "",
            width: 0,
            height: 0,
            duration: 0,
            cover: user.avatar,
            author: FeedAuthor(
                name: user.name,
                avatar: user.avatar,
                secUid: user.secUid,
                uid: user.uid,
                signature: user.signature,
                followers: user.followers,
                ip: user.ip
            )
        )
    }

    private func playLiveResult(_ room: DouyinLiveRoom) {
        guard room.bestHLS != nil else {
            model.showToast("这个直播间暂时没有可播放线路")
            return
        }
        liveResultFocusTask?.cancel()
        liveResultFocusTask = nil
        suppressDefaultSearchFocus = true
        guard let routeToken = appRouter.pushRootPage(
            routeID: "route.live.playback.page",
            focusScopeID: "live.playback.page.focus",
            initialFocusControlID: "player"
        ) else {
            suppressDefaultSearchFocus = false
            return
        }
        livePlaybackSourceRoomID = room.id
        guard model.playLive(room, externalRouteToken: routeToken) else {
            livePlaybackSourceRoomID = nil
            suppressDefaultSearchFocus = false
            _ = appRouter.popRootPage(matching: routeToken.instanceID)
            return
        }
    }

    private func closeAuthorPanel() {
        guard authorTarget != nil else { return }
        let returnFocus = authorPanelSourceFocus ?? focused
        resultsFocusGeneration &+= 1
        focused = returnFocus
        if model.searchScope == .general,
           let user = model.generalSearchUsers.first,
           returnFocus == .result(user.id) {
            pendingGeneralUserNavigation = true
        }
        authorTarget = nil
        suppressNavigationUntil =
            ProcessInfo.processInfo.systemUptime + 0.35
        authorPanelFocusTask?.cancel()
        authorPanelFocusTask = Task { @MainActor in
            for attempt in 0..<4 {
                try? await Task.sleep(
                    for: .milliseconds(attempt == 0 ? 80 : 100)
                )
                guard !Task.isCancelled, authorTarget == nil else {
                    return
                }
                if attempt == 0 {
                    authorPanelSourceFocus = nil
                }
                focused = nil
                await Task.yield()
                focused = returnFocus
                await Task.yield()
                guard
                    !Task.isCancelled,
                    authorTarget == nil,
                    focused == returnFocus
                else {
                    return
                }
                resetFocus(in: searchFocusScope)
            }
            authorPanelFocusTask = nil
        }
    }

    private func handleSearchMenu() {
        if authorTarget != nil {
            closeAuthorPanel()
            return
        }
        guard ProcessInfo.processInfo.systemUptime >= suppressNavigationUntil
        else {
            return
        }
        onShowNavigation()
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

private struct TVSearchFieldStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

private struct SearchScopeTabStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SearchScopeTabBody(configuration: configuration)
    }
}

private struct SearchScopeTabBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(.white)
            .brightness(isFocused ? 0.08 : 0)
            .scaleEffect(isFocused ? 1.055 : 1, anchor: .leading)
            .shadow(
                color: isFocused ? .black.opacity(0.58) : .clear,
                radius: 14,
                y: 5
            )
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVSearchInputDialog: View {
    @ObservedObject var model: FeedViewModel
    let onSearch: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @State private var inputFocusRequest = 0
    @FocusState private var focused: Field?

    private enum Field: Hashable {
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
        TVDialogScaffold(width: 900) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("搜索抖音")
                            .font(
                                .system(
                                    size: TVDesign.pageContentTitleSize,
                                    weight: .bold
                                )
                            )
                        Text("输入作者、作品或话题")
                            .font(.system(size: TVDesign.bodySize, weight: .medium))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                    Spacer()
                }
                .padding(.bottom, TVDesign.moduleSpacing)

                TVShadowTextInput(
                    text: $draft,
                    prompt: "搜索抖音内容",
                    accessibilityIdentifier:
                        "doutv.search.keyboard.field",
                    height: TVDesign.inputHeight,
                    multiline: false,
                    focusRequest: inputFocusRequest,
                    isExternallyFocused: focused == nil,
                    onSubmit: submit
                )
                .overlay {
                    Color.clear
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(
                            "doutv.search.keyboard.surface"
                        )
                }

                if !model.searchSuggestions.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(Array(model.searchSuggestions.prefix(8).enumerated()), id: \.offset) {
                                _, suggestion in
                                Button {
                                    draft = suggestion
                                    inputFocusRequest += 1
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
                        .padding(.horizontal, TVDesign.pageContentInset)
                    }
                    .scrollIndicators(.hidden)
                    .padding(.top, TVDesign.inputAdjacentContentSpacing)
                }

                Button {
                    submit()
                } label: {
                    HStack {
                        Spacer(minLength: 0)
                        Label("搜索", systemImage: "magnifyingglass")
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(TVSearchActionStyle())
                .focused($focused, equals: .submit)
                .disabled(
                    draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .accessibilityIdentifier("doutv.search.keyboard.submit")
                .padding(
                    .top,
                    model.searchSuggestions.isEmpty
                        ? TVDesign.inputAdjacentContentSpacing
                        : TVDesign.moduleSpacing
                )
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
            )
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
            .frame(minWidth: 148, minHeight: 64)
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
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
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

private struct SearchUserRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SearchUserRowBody(configuration: configuration)
    }
}

private struct SearchUserRowBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        isFocused
                            ? AnyShapeStyle(Color.white.opacity(0.12))
                            : AnyShapeStyle(Color.clear)
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .tvStrokeInside(
                        isFocused
                            ? Color.white.opacity(0.92)
                            : Color.clear,
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .shadow(
                color: isFocused ? .black.opacity(0.52) : .clear,
                radius: 18,
                y: 7
            )
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

private struct TVSearchHistoryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVSearchHistoryBody(configuration: configuration)
    }
}

private struct TVSearchChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVSearchChipBody(configuration: configuration)
    }
}

private struct TVSearchChipBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black.opacity(0.9) : Color.white)
            .background {
                Capsule()
                    .fill(
                        isFocused
                            ? AnyShapeStyle(Color.white.opacity(0.94))
                            : AnyShapeStyle(Color.white.opacity(0.075))
                    )
            }
            .overlay {
                Capsule()
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.1),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.04 : 1)
            .shadow(
                color: isFocused ? .black.opacity(0.45) : .clear,
                radius: 14,
                y: 5
            )
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.14), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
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
            .tvFocusGlow(isFocused: isFocused, opacity: 0.18, radius: 12)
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
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .tvStrokeInside(
                        isFocused ? Color.white : Color.white.opacity(0.06),
                        lineWidth: isFocused ? 3 : 1
                    )
            }
            .brightness(isFocused ? 0.06 : 0)
            .shadow(
                color: isFocused ? .white.opacity(0.22) : .black.opacity(0.25),
                radius: isFocused ? 14 : 6,
                y: 6
            )
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

private struct TVFlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let width = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(size)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
