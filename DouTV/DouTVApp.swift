import Foundation
import SwiftUI

@main
struct DouTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = FeedViewModel()

    init() {
        UserDefaults.standard.register(defaults: [
            "UserAgent": DouyinQueryBuilder.userAgent
        ])
        URLCache.shared = URLCache(
            memoryCapacity: 64 << 20,
            diskCapacity: 256 << 20,
            diskPath: "doutv-url-cache"
        )
    }

    var body: some Scene {
        WindowGroup {
            TVAppRootView(model: model)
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
