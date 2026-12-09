import SwiftUI

struct TVAuthorPlaybackScreen: View {
    @ObservedObject var model: FeedViewModel
    let onClose: () -> Void

    @Namespace private var focusScope

    var body: some View {
        TVFeedScreen(
            model: model,
            presentationMode: .authorPlayback,
            preferredFocusNamespace: focusScope,
            prefersDefaultFocus: true,
            navigationVisible: false,
            onShowNavigation: onClose,
            onOpenRecommendations: {},
            onExitRoot: onClose
        )
        .focusScope(focusScope)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            "作者作品播放，\(model.authorPlaybackContext?.authorName ?? "作者")"
        )
        .accessibilityIdentifier("doutv.author.player")
    }
}
