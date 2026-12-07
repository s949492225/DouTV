import DouTVCore
import SwiftUI

struct TVLiveBrowserScreen: View {
    @ObservedObject var model: FeedViewModel
    let onShowNavigation: () -> Void
    @Environment(\.resetFocus) private var resetFocus
    @State private var playingRoom: DouyinLiveRoom?
    @State private var didLoad = false
    @FocusState private var focused: LiveBrowserFocus?
    @Namespace private var browserFocusScope

    private enum LiveBrowserFocus: Hashable {
        case featured(String)
        case grid(String)
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 24),
        GridItem(.flexible(), spacing: 24),
        GridItem(.flexible(), spacing: 24)
    ]

    var body: some View {
        browser
        .fullScreenCover(item: $playingRoom, onDismiss: {
            model.stopLiveForBrowser()
            restoreDefaultFocus()
        }) { room in
            TVLivePlayerScreen(
                model: model,
                room: room,
                onReturn: returnToBrowser
            )
        }
        .task {
            guard !didLoad else { return }
            didLoad = true
            await model.loadLiveRooms()
            restoreDefaultFocus()
        }
        .focusScope(browserFocusScope)
        .onExitCommand(perform: onShowNavigation)
    }

    private var browser: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.07, green: 0.08, blue: 0.11),
                    Color(red: 0.025, green: 0.03, blue: 0.045)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 42) {
                    browserHeader

                    if model.liveRoomsLoading, model.liveRooms.isEmpty {
                        loadingState
                    } else if let message = model.channelMessage, model.liveRooms.isEmpty {
                        errorState(message)
                    } else if model.liveRooms.isEmpty {
                        emptyState
                    } else {
                        featuredShelf
                        allRoomsGrid
                    }
                }
                .padding(.horizontal, 72)
                .padding(.top, 54)
                .padding(.bottom, 80)
                .frame(maxWidth: 1_680, alignment: .leading)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .defaultFocus($focused, defaultFocus)
        .onChange(of: model.liveRooms) { _, _ in
            restoreDefaultFocus()
        }
        .accessibilityIdentifier("doutv.live.browser")
    }

    private var browserHeader: some View {
        HStack(alignment: .bottom, spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                Text("正在直播")
                    .font(.system(size: 58, weight: .bold, design: .rounded))
                    .accessibilityIdentifier("doutv.live.browser.title")
                Text("浏览热门频道，选择后进入直播播放器")
                    .font(.system(size: 29, weight: .medium, design: .rounded))
                    .foregroundStyle(TVDesign.secondaryText)
            }
            Spacer()
            Button {
                Task {
                    await model.loadLiveRooms(reset: true)
                    restoreDefaultFocus()
                }
            } label: {
                Label("刷新直播", systemImage: "arrow.clockwise")
            }
            .buttonStyle(TVLiveSecondaryButtonStyle())
            .accessibilityIdentifier("doutv.live.browser.refresh")
        }
        .padding(.bottom, 4)
    }

    private var featuredShelf: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("热门推荐")
                .font(.system(size: 48, weight: .bold, design: .rounded))

            ScrollView(.horizontal) {
                LazyHStack(spacing: 24) {
                    ForEach(model.liveRooms.prefix(8)) { room in
                        Button {
                            open(room)
                        } label: {
                            TVLiveRoomCard(
                                room: room,
                                width: 430,
                                imageHeight: 242,
                                isCurrent: model.currentLiveRoom?.id == room.id
                            )
                        }
                        .buttonStyle(TVLiveCardButtonStyle())
                        .focused($focused, equals: .featured(room.id))
                        .accessibilityLabel(accessibilityLabel(room))
                        .accessibilityIdentifier("doutv.live.featured.\(room.id)")
                    }
                }
                .padding(.vertical, 20)
                .padding(.horizontal, 4)
            }
            .scrollIndicators(.hidden)
            .focusSection()
        }
    }

    private var allRoomsGrid: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("全部直播")
                .font(.system(size: 48, weight: .bold, design: .rounded))

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 30) {
                ForEach(model.liveRooms) { room in
                    Button {
                        open(room)
                    } label: {
                        TVLiveRoomCard(
                            room: room,
                            width: nil,
                            imageHeight: 252,
                            isCurrent: model.currentLiveRoom?.id == room.id
                        )
                    }
                    .buttonStyle(TVLiveCardButtonStyle())
                    .focused($focused, equals: .grid(room.id))
                    .accessibilityLabel(accessibilityLabel(room))
                    .accessibilityIdentifier("doutv.live.room.\(room.id)")
                }
            }
            .padding(.vertical, 18)
            .focusSection()
        }
    }

    private var loadingState: some View {
        VStack(spacing: 24) {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
            Text("正在发现直播频道")
                .font(.system(size: 29, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 640)
        .accessibilityIdentifier("doutv.live.browser.loading")
    }

    private func errorState(_ message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 56, weight: .light))
            Text("暂时无法加载直播")
                .font(.system(size: 38, weight: .bold, design: .rounded))
            Text(message)
                .font(.system(size: 29, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 780)
            Button("重新加载") {
                Task {
                    await model.loadLiveRooms(reset: true)
                    restoreDefaultFocus()
                }
            }
            .buttonStyle(TVLiveSecondaryButtonStyle())
            .accessibilityIdentifier("doutv.live.browser.retry")
        }
        .frame(maxWidth: .infinity, minHeight: 640)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "暂时没有直播",
            systemImage: "dot.radiowaves.left.and.right",
            description: Text("稍后刷新，或返回推荐流继续观看")
        )
        .frame(maxWidth: .infinity, minHeight: 640)
    }

    private var defaultFocus: LiveBrowserFocus {
        if let currentID = model.currentLiveRoom?.id,
           model.liveRooms.contains(where: { $0.id == currentID }) {
            return .grid(currentID)
        }
        if let id = model.liveRooms.first?.id {
            return .featured(id)
        }
        return .featured("")
    }

    private func restoreDefaultFocus() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            focused = defaultFocus
            resetFocus(in: browserFocusScope)
        }
    }

    private func open(_ room: DouyinLiveRoom) {
        guard room.bestHLS != nil else {
            model.showToast("这个直播间暂时没有可播放线路")
            return
        }
        model.playLive(room)
        playingRoom = room
    }

    private func returnToBrowser() {
        model.stopLiveForBrowser()
        playingRoom = nil
    }

    private func accessibilityLabel(_ room: DouyinLiveRoom) -> String {
        let title = room.title.isEmpty ? "\(room.owner) 的直播" : room.title
        return "\(title)，主播 \(room.owner)，\(room.viewers) 人观看，\(model.currentLiveRoom?.id == room.id ? "当前频道，" : "")按下进入"
    }
}

private struct TVLiveRoomCard: View {
    let room: DouyinLiveRoom
    let width: CGFloat?
    let imageHeight: CGFloat
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topLeading) {
                cover
                    .frame(height: imageHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                liveBadge
                    .padding(14)

                VStack {
                    HStack {
                        Spacer()
                        if isCurrent {
                            Label("正在观看", systemImage: "play.fill")
                                .font(.system(size: 25, weight: .semibold, design: .rounded))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(.black.opacity(0.72), in: Capsule())
                                .padding(14)
                        }
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        Label(room.viewers, systemImage: "person.2.fill")
                            .font(.system(size: 25, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.64), in: Capsule())
                            .padding(14)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        isCurrent ? Color.white : Color.white.opacity(0.08),
                        lineWidth: isCurrent ? 4 : 1
                    )
            }

            Text(room.title.isEmpty ? "\(room.owner) 正在直播" : room.title)
                .font(.system(size: 31, weight: .semibold, design: .rounded))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(room.owner)
                .font(.system(size: 25, weight: .medium, design: .rounded))
                .foregroundStyle(TVDesign.secondaryText)
                .lineLimit(1)
        }
        .padding(14)
        .frame(width: width, alignment: .leading)
        .background(
            Color.white.opacity(isCurrent ? 0.1 : 0.05),
            in: RoundedRectangle(cornerRadius: 30, style: .continuous)
        )
    }

    @ViewBuilder
    private var cover: some View {
        AsyncImage(url: room.cover.flatMap(URL.init(string:))) { phase in
            if let image = phase.image {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.13, green: 0.18, blue: 0.24),
                        Color(red: 0.05, green: 0.06, blue: 0.09)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }

    private var liveBadge: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(.white)
                .frame(width: 8, height: 8)
            Text("LIVE")
                .font(.system(size: TVDesign.secondarySize, weight: .heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .padding(.vertical, 7)
        .background(TVDesign.live, in: Capsule())
    }
}

struct TVLiveCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveCardButtonBody(configuration: configuration)
    }
}

private struct TVLiveCardButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .scaleEffect(isFocused ? 1.055 : 1)
            .brightness(isFocused ? 0.06 : 0)
            .shadow(
                color: isFocused ? .white.opacity(0.34) : .black.opacity(0.36),
                radius: isFocused ? 22 : 10,
                y: isFocused ? 0 : 6
            )
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct TVLiveSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVLiveSecondaryButtonBody(configuration: configuration)
    }
}

private struct TVLiveSecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.system(size: 25, weight: .semibold, design: .rounded))
            .padding(.horizontal, 28)
            .frame(minHeight: 68)
            .background(
                isFocused ? Color.white.opacity(0.25) : Color.white.opacity(0.09),
                in: Capsule()
            )
            .overlay {
                Capsule().stroke(
                    isFocused ? Color.white : Color.white.opacity(0.14),
                    lineWidth: isFocused ? 3 : 1
                )
            }
            .scaleEffect(isFocused ? 1.05 : 1)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
