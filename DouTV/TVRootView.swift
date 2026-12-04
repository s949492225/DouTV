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
    @Namespace private var rootFocusScope
    @State private var selection: TVRootSection = .recommended

    var body: some View {
        TabView(selection: $selection) {
            Tab("关注", systemImage: "person.2.fill", value: TVRootSection.following) {
                TVFeedScreen(
                    model: model,
                    preferredFocusNamespace: rootFocusScope,
                    prefersDefaultFocus: selection == .following,
                    isActive: selection == .following
                )
            }
            Tab("推荐", systemImage: "play.rectangle.on.rectangle", value: TVRootSection.recommended) {
                TVFeedScreen(
                    model: model,
                    preferredFocusNamespace: rootFocusScope,
                    prefersDefaultFocus: selection == .recommended,
                    isActive: selection == .recommended
                )
            }
            Tab("直播", systemImage: "dot.radiowaves.left.and.right", value: TVRootSection.live) {
                TVLiveBrowserScreen(model: model)
            }
            Tab("搜索", systemImage: "magnifyingglass", value: TVRootSection.search) {
                TVSearchPanel(model: model, onDismiss: {
                    selection = .recommended
                })
            }
            Tab("我的", systemImage: "person.crop.circle", value: TVRootSection.profile) {
                TVProfileScreen(model: model)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .toolbar(.hidden, for: .tabBar)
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
            case .search:
                model.pauseForInactivity()
            case .profile:
                model.pauseForInactivity()
            }
        }
    }
}
