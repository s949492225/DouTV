import DouTVCore
import SwiftUI

struct TVAuthorPlaybackPage: View {
    @ObservedObject var model: FeedViewModel
    @ObservedObject var uiState: TVFeedUIState
    let focusScope: Namespace.ID
    let handlesMenuCommands: Bool
    let externalMenuCommand: Int
    let routeIsActive: (() -> Bool)?
    let onRouteFocusChanged: ((TVFocusTarget) -> Void)?
    let onAuthorPanelRouteFocusChanged: ((String) -> Void)?
    let onAuthorPanelDismissed: (() -> Void)?
    let onClose: () -> Void

    init(
        model: FeedViewModel,
        uiState: TVFeedUIState,
        focusScope: Namespace.ID,
        handlesMenuCommands: Bool = true,
        externalMenuCommand: Int = 0,
        routeIsActive: (() -> Bool)? = nil,
        onRouteFocusChanged: ((TVFocusTarget) -> Void)? = nil,
        onAuthorPanelRouteFocusChanged: ((String) -> Void)? = nil,
        onAuthorPanelDismissed: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.uiState = uiState
        self.focusScope = focusScope
        self.handlesMenuCommands = handlesMenuCommands
        self.externalMenuCommand = externalMenuCommand
        self.routeIsActive = routeIsActive
        self.onRouteFocusChanged = onRouteFocusChanged
        self.onAuthorPanelRouteFocusChanged =
            onAuthorPanelRouteFocusChanged
        self.onAuthorPanelDismissed = onAuthorPanelDismissed
        self.onClose = onClose
    }

    var body: some View {
        TVFeedPage(
            model: model,
            presentationMode: .authorPlayback,
            preferredFocusNamespace: focusScope,
            prefersDefaultFocus: true,
            navigationVisible: false,
            onShowNavigation: onClose,
            onOpenRecommendations: {},
            onExitRoot: onClose,
            uiState: uiState,
            handlesMenuCommands: handlesMenuCommands,
            externalMenuCommand: externalMenuCommand,
            routeIsActiveOverride: routeIsActive?(),
            onRouteFocusChanged: onRouteFocusChanged,
            onAuthorPanelRouteFocusChanged:
                onAuthorPanelRouteFocusChanged,
            onAuthorPanelDismissed: onAuthorPanelDismissed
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
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Author queue instance")
                .accessibilityValue(
                    model.authorPlaybackQueueInstanceID?.uuidString
                        ?? "none"
                )
                .accessibilityIdentifier("doutv.author.queue.instance")
        }
        #endif
    }
}
