import SwiftUI

struct TVAuthorPlaybackScreen: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var uiState: TVFeedUIState
    let focusScope: Namespace.ID
    let onClose: () -> Void

    var body: some View {
        TVFeedScreen(
            model: model,
            presentationMode: .authorPlayback,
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
            "作者作品播放，\(model.authorPlaybackContext?.authorName ?? "作者")"
        )
        .accessibilityIdentifier("doutv.author.player")
        .id(
            "author-playback-" +
            (model.authorPlaybackContext?.originItemID ?? "unknown")
        )
    }
}
