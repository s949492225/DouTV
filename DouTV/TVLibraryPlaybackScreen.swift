import SwiftUI

struct TVLibraryPlaybackScreen: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var uiState: TVFeedUIState
    let focusScope: Namespace.ID
    let onClose: () -> Void

    var body: some View {
        TVFeedScreen(
            model: model,
            presentationMode: .libraryPlayback,
            preferredFocusNamespace: focusScope,
            prefersDefaultFocus: true,
            navigationVisible: false,
            onShowNavigation: onClose,
            onOpenRecommendations: {},
            onExitRoot: onClose,
            uiState: uiState
        )
        .ignoresSafeArea(.container, edges: .horizontal)
        .focusScope(focusScope)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            "内容库播放，\(model.libraryPlaybackContext?.kind.title ?? "作品")"
        )
        .accessibilityIdentifier("doutv.library.player")
        .id(
            "library-playback-"
                + (model.libraryPlaybackContext?.kind.rawValue ?? "none")
                + "-"
                + (model.libraryPlaybackContext?.sourceItemID ?? "none")
        )
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Library playback queue")
                .accessibilityValue(
                    model.libraryPlaybackContext.map {
                        "\($0.kind.rawValue):\($0.sourceItemID)"
                    } ?? "none"
                )
                .accessibilityIdentifier("doutv.library.queue.state")
        }
        #endif
    }
}
