import DouTVCore
import SwiftUI

struct TVSearchPanel: View {
    @ObservedObject var model: FeedViewModel
    var onDismiss: (() -> Void)? = nil
    let onShowNavigation: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var showLogin = false
    @FocusState private var focused: SearchFocus?

    private enum SearchFocus: Hashable {
        case field
        case submit
        case result(String)
        case history(String)
        case clearHistory
        case more
        case close
    }

    private let columns = [
        GridItem(.adaptive(minimum: 330, maximum: 430), spacing: 24)
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 26) {
                header
                searchBar
                results
            }
            .frame(width: 1_360)
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 62)
            .padding(.vertical, 46)
        }
        .onAppear {
            query = model.searchKeyword
        }
        .defaultFocus($focused, .field)
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            focused = .field
        }
        .sheet(isPresented: $showLogin, onDismiss: {
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }
            Task { await model.search(query) }
        }) {
            TVLoginView(login: model.login)
        }
        .onExitCommand(perform: onShowNavigation)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("搜索")
                    .font(.system(size: TVDesign.titleSize, weight: .bold))
                Text("用遥控器输入关键词，浏览作品并直接全屏播放")
                    .font(.system(size: TVDesign.bodySize, weight: .medium))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button {
                close()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 58, height: 58)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .buttonStyle(TVFocusedButtonStyle(shape: AnyShape(Circle())))
            .focused($focused, equals: .close)
            .accessibilityLabel("关闭搜索")
            .accessibilityIdentifier("doutv.search.close")
        }
    }

    private var searchBar: some View {
        HStack(spacing: 14) {
            TextField("搜索抖音内容", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: TVDesign.bodySize, weight: .medium))
                .padding(.horizontal, 22)
                .frame(height: 68)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 20))
                .focused($focused, equals: .field)
                .onSubmit {
                    Task { await model.search(query) }
                }
                .accessibilityIdentifier("doutv.search.field")

            Button {
                Task { await model.search(query) }
            } label: {
                Label("搜索", systemImage: "magnifyingglass")
                    .font(.system(size: TVDesign.secondarySize, weight: .bold))
                    .padding(.horizontal, 26)
                    .frame(height: 60)
            }
            .buttonStyle(TVSearchActionStyle())
            .focused($focused, equals: .submit)
            .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("doutv.search.submit")
        }
        .frame(maxWidth: .infinity)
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
            emptySearchState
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
        if model.searchHistory.isEmpty {
            ContentUnavailableView(
                "搜索你想看的内容",
                systemImage: "magnifyingglass",
                description: Text("输入关键词后按遥控器 Select")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 20) {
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
                            query = keyword
                            Task { await model.search(keyword) }
                        } label: {
                            Label(keyword, systemImage: "clock.arrow.circlepath")
                                .font(.system(size: TVDesign.secondarySize, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 58)
                        }
                        .buttonStyle(TVSearchHistoryStyle())
                        .focused($focused, equals: .history(keyword))
                        .accessibilityIdentifier("doutv.search.history")
                    }
                }
                Spacer()
            }
            .padding(.top, 8)
        }
    }

    private func resultCard(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AsyncImage(url: item.coverURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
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

private struct TVSearchActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVSearchActionBody(configuration: configuration)
    }
}

private struct TVSearchActionBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                isFocused ? TVDesign.accent : Color.white.opacity(0.1),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.1),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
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
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .background(
                isFocused ? Color.white.opacity(0.22) : Color.white.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isFocused ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .scaleEffect(isFocused ? 1.03 : 1)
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
                    .stroke(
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
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
