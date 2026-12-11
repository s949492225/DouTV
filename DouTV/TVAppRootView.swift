import SwiftUI

struct TVAppRootView: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var authorPlaybackFocusScope
    @Namespace private var libraryPlaybackFocusScope
    @StateObject private var libraryPlaybackUIState = TVFeedUIState()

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
                isCovered: globalPlaybackVisible
            )
            .disabled(
                globalPlaybackVisible
            )
            .allowsHitTesting(
                !globalPlaybackVisible
            )
            .accessibilityHidden(
                globalPlaybackVisible
            )

            if let livePlaybackContext = model.livePlaybackContext {
                TVLivePlayerScreen(
                    model: model,
                    room: livePlaybackContext.initialRoom,
                    onFocusChanged: { controlID in
                        model.updateActiveRouteFocus(
                            for: livePlaybackContext.routeToken,
                            controlID: controlID
                        )
                    },
                    onReturn: model.endLivePlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
            } else if model.libraryPlaybackContext != nil {
                TVLibraryPlaybackScreen(
                    model: model,
                    uiState: libraryPlaybackUIState,
                    focusScope: libraryPlaybackFocusScope,
                    onClose: model.endLibraryPlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
            } else if let authorSession =
                        model.detachedAuthorPlaybackSession {
                TVAuthorPlaybackScreen(
                    model: authorSession,
                    uiState: authorSession.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    onClose: model.endDetachedAuthorPlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
            } else if model.authorPlaybackContext != nil,
               !model.isProfileOwnedAuthorPlayback {
                TVAuthorPlaybackScreen(
                    model: model,
                    uiState: model.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    onClose: {
                        model.endAuthorPlayback()
                    }
                )
                .transition(playbackPageTransition)
                .zIndex(10)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: playbackPageKey
        )
        .onChange(of: model.libraryPlaybackContext) {
            previous,
            current in
            if previous != nil, current == nil {
                libraryPlaybackUIState.reset()
            }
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

    private var globalPlaybackVisible: Bool {
        model.livePlaybackContext != nil
            || model.libraryPlaybackContext != nil
            || model.detachedAuthorPlaybackSession != nil
            || (
                model.authorPlaybackContext != nil
                    && !model.isProfileOwnedAuthorPlayback
            )
    }

    private var playbackPageTransition: AnyTransition {
        reduceMotion ? .identity : .opacity
    }

    private var playbackPageKey: String? {
        if let context = model.livePlaybackContext {
            return "live.\(context.routeToken.instanceID)"
        }
        if let context = model.libraryPlaybackContext {
            return "library.\(context.routeToken.instanceID)"
        }
        if let context =
            model.detachedAuthorPlaybackSession?.authorPlaybackContext {
            return "author.detached.\(context.routeToken.instanceID)"
        }
        if let context = model.authorPlaybackContext,
           !model.isProfileOwnedAuthorPlayback {
            return "author.\(context.routeToken.instanceID)"
        }
        return nil
    }

    #if DEBUG
    private var routeFocusStateValue: String {
        let stack = model.detachedAuthorPlaybackSession?
            .routeFocusStack ?? model.routeFocusStack
        let node = stack.activeNode
        return [
            "active:\(node?.routeID ?? "none")",
            "instance:\(node?.instanceID.uuidString ?? "none")",
            "last:\(node?.lastFocusedControlID ?? "none")",
            "depth:\(stack.nodes.count)",
            "generation:\(stack.generation)"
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
