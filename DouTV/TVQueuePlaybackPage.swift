import DouTVCore
import SwiftUI

struct TVQueuePlaybackPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var uiState: TVFeedUIState
    let focusScope: Namespace.ID
    let routeIsActive: (() -> Bool)?
    let onRouteFocusChanged: ((TVFocusTarget) -> Void)?
    let onClose: () -> Void

    var body: some View {
        playbackPage(for: model.queuePlaybackContext)
    }

    private func playbackPage(
        for context: QueuePlaybackContext?
    ) -> some View {
        let accessibilityTitle =
            "\(context?.source.title ?? "作品")播放"
        let accessibilityIdentifier =
            "\(context?.source.accessibilityPrefix ?? "doutv.queue").player"
        let playbackID = [
            "queue-playback",
            context?.source.routeID ?? "none",
            context?.sourceItemID ?? "none",
            context?.routeToken.instanceID.uuidString ?? "none"
        ].joined(separator: "-")

        return TVFeedPage(
            model: model,
            presentationMode: .queuePlayback,
            preferredFocusNamespace: focusScope,
            prefersDefaultFocus: true,
            navigationVisible: false,
            onShowNavigation: onClose,
            onOpenRecommendations: {},
            onExitRoot: onClose,
            uiState: uiState,
            routeIsActiveOverride: routeIsActive?(),
            onRouteFocusChanged: onRouteFocusChanged
        )
        .ignoresSafeArea(.container, edges: .horizontal)
        .focusScope(focusScope)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityIdentifier(accessibilityIdentifier)
        .id(playbackID)
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Queue playback state")
                .accessibilityValue(
                    context.map {
                        "\($0.source.routeID):\($0.sourceItemID)"
                    } ?? "none"
                )
                .accessibilityIdentifier(
                    "\(context?.source.accessibilityPrefix ?? "doutv.queue").queue.state"
                )
        }
        #endif
    }
}
