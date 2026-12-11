import SwiftUI

struct TVAppRootView: View {
    @ObservedObject var model: FeedViewModel
    @Namespace private var authorPlaybackFocusScope
    @State private var focusResetToken = 0

    var body: some View {
        #if DEBUG
        if let referenceURL = Self.debugReferenceURL {
            TVSystemPlaybackReferenceScreen(url: referenceURL)
        } else {
            appContent
        }
        #else
        appContent
        #endif
    }

    private var appContent: some View {
        ZStack {
            TVRootView(
                model: model,
                focusResetToken: focusResetToken
            )
            .disabled(model.authorPlaybackContext != nil)
            .allowsHitTesting(model.authorPlaybackContext == nil)
            .accessibilityHidden(model.authorPlaybackContext != nil)

            if model.authorPlaybackContext != nil {
                TVAuthorPlaybackScreen(
                    model: model,
                    uiState: model.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    onClose: {
                        model.endAuthorPlayback()
                    }
                )
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .onChange(of: model.authorPlaybackContext) { previous, current in
            guard previous != nil, current == nil else { return }
            focusResetToken &+= 1
        }
    }

    #if DEBUG
    private static var debugReferenceURL: URL? {
        guard
            ProcessInfo.processInfo.environment[
                "DOUTV_SYSTEM_PLAYER_REFERENCE"
            ] == "1",
            let rawValue = ProcessInfo.processInfo.environment[
                "DOUTV_SYSTEM_PLAYER_REFERENCE_URL"
            ]
        else {
            return nil
        }
        return URL(string: rawValue)
    }
    #endif
}
