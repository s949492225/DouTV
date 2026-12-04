import SwiftUI

@main
struct DouTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = FeedViewModel()

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                model.resumeIfNeeded()
            case .inactive, .background:
                model.pauseForInactivity()
            @unknown default:
                break
            }
        }
    }
}

struct RootView: View {
    @ObservedObject var model: FeedViewModel

    var body: some View {
        TVFeedScreen(model: model)
        .task {
            await model.start()
        }
    }
}
