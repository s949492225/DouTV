import DouTVCore
import SwiftUI

enum TVRootSection: Hashable {
    case following
    case recommended
    case live
    case search
    case profile

    var channel: FeedChannel? {
        switch self {
        case .following: .following
        case .recommended: .recommended
        case .live: .live
        case .search, .profile: nil
        }
    }
}

struct TVRootView: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var rootFocusScope
    @State private var selection: TVRootSection = .recommended
    @State private var navigationVisible = false
    @State private var suppressNavigationReopen = false
    @FocusState private var navigationFocus: TVRootSection?

    private let navigationItems = [
        TVNavigationItem(section: .following, title: "关注", symbol: "person.2.fill"),
        TVNavigationItem(section: .recommended, title: "推荐", symbol: "play.rectangle.on.rectangle"),
        TVNavigationItem(section: .live, title: "直播", symbol: "dot.radiowaves.left.and.right"),
        TVNavigationItem(section: .search, title: "搜索", symbol: "magnifyingglass"),
        TVNavigationItem(section: .profile, title: "我的", symbol: "person.crop.circle")
    ]

    var body: some View {
        ZStack {
            rootContent
                .disabled(navigationVisible)
                .allowsHitTesting(!navigationVisible)
                .accessibilityHidden(navigationVisible)

            if navigationVisible {
                navigationOverlay
                    .zIndex(20)
            }
        }
        .focusScope(rootFocusScope)
        .task {
            await model.start()
        }
        .onChange(of: selection, initial: true) { _, section in
            switch section {
            case .following, .recommended:
                if let channel = section.channel {
                    model.selectChannel(channel)
                }
            case .live:
                model.selectChannel(.live)
            case .search, .profile:
                model.pauseForInactivity()
            }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch selection {
        case .following:
            TVFeedScreen(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                onShowNavigation: showNavigation
            )
        case .recommended:
            TVFeedScreen(
                model: model,
                preferredFocusNamespace: rootFocusScope,
                prefersDefaultFocus: true,
                onShowNavigation: showNavigation
            )
        case .live:
            TVLiveBrowserScreen(model: model, onShowNavigation: showNavigation)
        case .search:
            TVSearchPanel(
                model: model,
                onDismiss: { select(.recommended) },
                onShowNavigation: showNavigation
            )
        case .profile:
            TVProfileScreen(model: model, onShowNavigation: showNavigation)
        }
    }

    private var navigationOverlay: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.38)
                .ignoresSafeArea()

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("DouTV")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                        Text("抖音短视频")
                            .font(.system(size: 25, weight: .medium, design: .rounded))
                            .foregroundStyle(TVDesign.secondaryText)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 26)

                    ForEach(navigationItems) { item in
                        Button {
                            select(item.section)
                        } label: {
                            HStack(spacing: 18) {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 28, weight: .semibold))
                                    .frame(width: 34)
                                Text(item.title)
                                    .font(.system(size: 29, weight: .semibold, design: .rounded))
                                Spacer()
                                if selection == item.section {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 21, weight: .bold))
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                        }
                        .buttonStyle(TVSidebarButtonStyle(isSelected: selection == item.section))
                        .focusEffectDisabled()
                        .focused($navigationFocus, equals: item.section)
                        .accessibilityIdentifier("doutv.navigation.\(item.title)")
                    }

                    Spacer(minLength: 40)

                    Label("按 Menu 返回视频", systemImage: "menubar.arrow.up.rectangle")
                        .font(.system(size: 25, weight: .medium, design: .rounded))
                        .foregroundStyle(TVDesign.secondaryText)
                        .padding(.horizontal, 18)
                }
                .padding(.horizontal, 38)
                .padding(.top, 60)
                .padding(.bottom, 54)
                .frame(width: 430)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(.ultraThinMaterial)
                .background(Color.black.opacity(0.58))
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 1)
                }
                .focusSection()
                .defaultFocus($navigationFocus, selection)
                .onExitCommand(perform: closeNavigation)
                .transition(.move(edge: .leading).combined(with: .opacity))

                Spacer()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doutv.sidebar")
    }

    private func showNavigation() {
        guard !navigationVisible, !suppressNavigationReopen else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            navigationVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            navigationFocus = selection
            resetFocus(in: rootFocusScope)
        }
    }

    private func closeNavigation() {
        suppressNavigationReopen = true
        withAnimation(.easeInOut(duration: 0.2)) {
            navigationVisible = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            suppressNavigationReopen = false
            resetFocus(in: rootFocusScope)
        }
    }

    private func select(_ section: TVRootSection) {
        selection = section
        closeNavigation()
    }
}

private struct TVNavigationItem: Identifiable {
    let section: TVRootSection
    let title: String
    let symbol: String

    var id: TVRootSection { section }
}

private struct TVSidebarButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        TVSidebarButtonBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct TVSidebarButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .foregroundStyle(isFocused ? Color.black : Color.white.opacity(isSelected ? 0.95 : 0.72))
            .padding(.horizontal, 18)
            .background(
                isFocused
                    ? Color.white.opacity(0.94)
                    : Color.white.opacity(isSelected ? 0.11 : 0.001),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .scaleEffect(isFocused ? 1.025 : 1)
            .shadow(color: isFocused ? .white.opacity(0.22) : .clear, radius: 14)
            .animation(.easeInOut(duration: 0.15), value: isFocused)
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}
