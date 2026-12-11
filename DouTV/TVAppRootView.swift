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
            .disabled(
                model.authorPlaybackContext != nil
                    && !model.isProfileOwnedAuthorPlayback
            )
            .allowsHitTesting(
                model.authorPlaybackContext == nil
                    || model.isProfileOwnedAuthorPlayback
            )
            .accessibilityHidden(
                model.authorPlaybackContext != nil
                    && !model.isProfileOwnedAuthorPlayback
            )

            if model.authorPlaybackContext != nil,
               !model.isProfileOwnedAuthorPlayback {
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
            if previous?.launchContext?.opensAuthorPanel == true {
                // The relation list remains mounted underneath the player and
                // restores its own user-row focus, paging state, and scroll.
                return
            }
            focusResetToken &+= 1
        }
        #if DEBUG
        .overlay(alignment: .bottomLeading) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Route focus state")
                .accessibilityValue(routeFocusStateValue)
                .accessibilityIdentifier("doutv.route.focus.state")
        }
        #endif
    }

    #if DEBUG
    private var routeFocusStateValue: String {
        let node = model.routeFocusStack.activeNode
        return [
            "active:\(node?.routeID ?? "none")",
            "instance:\(node?.instanceID.uuidString ?? "none")",
            "last:\(node?.lastFocusedControlID ?? "none")",
            "depth:\(model.routeFocusStack.nodes.count)",
            "generation:\(model.routeFocusStack.generation)"
        ].joined(separator: ",")
    }
    #endif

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
