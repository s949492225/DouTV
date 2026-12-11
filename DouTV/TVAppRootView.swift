import SwiftUI

struct TVAppRootView: View {
    @ObservedObject var model: FeedViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.resetFocus) private var resetFocus
    @Namespace private var authorPlaybackFocusScope
    @Namespace private var queuePlaybackFocusScope
    @StateObject private var queuePlaybackUIState = TVFeedUIState()
    @StateObject private var appRouter = TVAppRootRouter()
    @State private var detachedAuthorRouteInstanceID: UUID?

    var body: some View {
        #if DEBUG
        if let referenceURL = Self.debugReferenceURL {
            TVSystemPlaybackReferencePage(url: referenceURL)
        } else {
            appContent
        }
        #else
        appContent
        #endif
    }

    private var appContent: some View {
        ZStack {
            TVRootPage(
                model: model,
                appRouter: appRouter,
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

            if let authorSession = model.detachedAuthorPlaybackSession {
                TVAuthorPlaybackPage(
                    model: authorSession,
                    uiState: authorSession.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    routeIsActive: {
                        guard let instanceID = detachedAuthorRouteInstanceID
                        else {
                            return false
                        }
                        return appRouter.isActive(instanceID: instanceID)
                    },
                    onRouteFocusChanged: { target in
                        guard
                            let instanceID = detachedAuthorRouteInstanceID,
                            let token = appRouter.activeToken(
                                for: instanceID
                            )
                        else {
                            return
                        }
                        appRouter.updateFocus(
                            for: token,
                            controlID: target == .playback
                                ? "video"
                                : String(describing: target)
                        )
                    },
                    onAuthorPanelRouteFocusChanged: { controlID in
                        guard
                            let instanceID = detachedAuthorRouteInstanceID,
                            let token = appRouter.activeToken(
                                for: instanceID
                            )
                        else {
                            return
                        }
                        appRouter.updateFocus(
                            for: token,
                            controlID: controlID
                        )
                    },
                    onClose: closeDetachedAuthorPlayback
                )
                .transition(playbackPageTransition)
                .zIndex(20)
                .onAppear {
                    ensureDetachedAuthorRoute()
                }
                .task(id: detachedAuthorRouteInstanceID) {
                    guard let instanceID = detachedAuthorRouteInstanceID else {
                        return
                    }
                    for attempt in 0..<3 {
                        try? await Task.sleep(
                            for: .milliseconds(attempt == 0 ? 40 : 120)
                        )
                        guard
                            !Task.isCancelled,
                            model.detachedAuthorPlaybackSession != nil,
                            appRouter.isActive(instanceID: instanceID)
                        else {
                            return
                        }
                        resetFocus(in: authorPlaybackFocusScope)
                    }
                }
            }

            if let livePlaybackContext = model.livePlaybackContext {
                TVLivePlayerPage(
                    model: model,
                    room: livePlaybackContext.initialRoom,
                    onFocusChanged: { controlID in
                        guard
                            let token = appRouter.activeToken(
                                for: livePlaybackContext.routeToken.instanceID
                            )
                        else {
                            return
                        }
                        appRouter.updateFocus(for: token, controlID: controlID)
                    },
                    onReturn: closeLivePlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
                .disabled(hasDetachedAuthorOverlay)
                .accessibilityHidden(hasDetachedAuthorOverlay)
            }

            if let queueContext = model.queuePlaybackContext {
                // Keep the queue page mounted when an author session covers it.
                TVQueuePlaybackPage(
                    model: model,
                    uiState: queuePlaybackUIState,
                    focusScope: queuePlaybackFocusScope,
                    routeIsActive: {
                        appRouter.isActive(
                            instanceID: queueContext.routeToken.instanceID
                        )
                    },
                    onRouteFocusChanged: { target in
                        guard
                            let token = appRouter.activeToken(
                                for: queueContext.routeToken.instanceID
                            )
                        else {
                            return
                        }
                        appRouter.updateFocus(
                            for: token,
                            controlID: target == .playback
                                ? "video"
                                : String(describing: target)
                        )
                    },
                    onClose: closeQueuePlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
                .disabled(hasDetachedAuthorOverlay)
                .accessibilityHidden(hasDetachedAuthorOverlay)
                .task(id: queueContext.routeToken.instanceID) {
                    for attempt in 0..<3 {
                        try? await Task.sleep(
                            for: .milliseconds(attempt == 0 ? 40 : 120)
                        )
                        guard
                            !Task.isCancelled,
                            !hasDetachedAuthorOverlay,
                            appRouter.isActive(
                                instanceID: queueContext.routeToken.instanceID
                            )
                        else {
                            return
                        }
                        resetFocus(in: queuePlaybackFocusScope)
                    }
                }
            }

            if model.authorPlaybackContext != nil,
               model.isFollowPageAuthorPlayback,
               appRouter.authorPlaybackPageRoute != nil {
                TVAuthorPlaybackPage(
                    model: model,
                    uiState: model.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    routeIsActive: {
                        guard
                            let route = appRouter.authorPlaybackPageRoute
                        else {
                            return false
                        }
                        return appRouter.isActive(
                            instanceID: route.instanceID
                        )
                    },
                    onRouteFocusChanged: { target in
                        guard let token = appRouter.activeToken else {
                            return
                        }
                        appRouter.updateFocus(
                            for: token,
                            controlID: target == .playback
                                ? "video"
                                : String(describing: target)
                        )
                    },
                    onAuthorPanelRouteFocusChanged: { controlID in
                        guard let token = appRouter.activeToken else {
                            return
                        }
                        appRouter.updateFocus(
                            for: token,
                            controlID: controlID
                        )
                    },
                    onAuthorPanelDismissed: {
                        model.noteAuthorPanelDismissed()
                        appRouter.noteMenuDismissal(
                            for: TVDesign.authorPanelMenuGuardDuration
                        )
                    },
                    onClose: closeFollowAuthorPlayback
                )
                .transition(playbackPageTransition)
                .zIndex(10)
                .disabled(hasDetachedAuthorOverlay)
                .accessibilityHidden(hasDetachedAuthorOverlay)
                // Establish panel focus after the route is attached to the window.
                .task(id: appRouter.authorPlaybackPageRoute?.id) {
                    guard
                        let routeID = appRouter.authorPlaybackPageRoute?.id
                    else {
                        return
                    }
                    for attempt in 0..<3 {
                        try? await Task.sleep(
                            for: .milliseconds(attempt == 0 ? 40 : 120)
                        )
                        guard
                            !Task.isCancelled,
                            model.isFollowPageAuthorPlayback,
                            appRouter.authorPlaybackPageRoute?.id == routeID,
                            appRouter.isActive(instanceID: routeID)
                        else {
                            return
                        }
                        resetFocus(in: authorPlaybackFocusScope)
                    }
                }
            }

            if model.authorPlaybackContext != nil,
               !model.isFollowPageAuthorPlayback {
                TVAuthorPlaybackPage(
                    model: model,
                    uiState: model.authorPlaybackUIState,
                    focusScope: authorPlaybackFocusScope,
                    onClose: {
                        model.endAuthorPlayback()
                    }
                )
                .transition(playbackPageTransition)
                .zIndex(10)
                .disabled(hasDetachedAuthorOverlay)
                .accessibilityHidden(hasDetachedAuthorOverlay)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: playbackPageKey
        )
        .onChange(of: model.queuePlaybackContext) {
            previous,
            current in
            if previous != nil, current == nil {
                queuePlaybackUIState.reset()
                if let previous, !previous.ownsModelRoute {
                    _ = appRouter.popRootPage(
                        matching: previous.routeToken.instanceID
                    )
                }
            }
        }
        .onChange(of: model.livePlaybackContext) { previous, current in
            if let previous, current == nil, !previous.ownsModelRoute {
                _ = appRouter.popRootPage(
                    matching: previous.routeToken.instanceID
                )
            }
        }
        .onChange(of: model.authorPlaybackContext) { previous, current in
            if let previous,
               current == nil,
               !previous.ownsModelRoute,
               appRouter.authorPlaybackPageRoute != nil {
                _ = appRouter.popAuthorPlaybackPage()
            }
        }
        .onChange(of: model.detachedAuthorPlaybackPresentationID) {
            previous,
            current in
            if current != nil, previous == nil {
                ensureDetachedAuthorRoute()
            } else if previous != nil, current == nil {
                if let instanceID = detachedAuthorRouteInstanceID {
                    _ = appRouter.popRootPage(matching: instanceID)
                }
                detachedAuthorRouteInstanceID = nil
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
            || model.queuePlaybackContext != nil
            || model.detachedAuthorPlaybackSession != nil
            || model.authorPlaybackContext != nil
    }

    private var hasDetachedAuthorOverlay: Bool {
        model.detachedAuthorPlaybackSession != nil
    }

    private var playbackPageTransition: AnyTransition {
        reduceMotion ? .identity : .opacity
    }

    private var playbackPageKey: String? {
        if let context =
            model.detachedAuthorPlaybackSession?.authorPlaybackContext {
            return "author.detached.\(context.routeToken.instanceID)"
        }
        if let context = model.livePlaybackContext {
            return "live.\(context.routeToken.instanceID)"
        }
        if let context = model.queuePlaybackContext {
            return "queue.\(context.source.routeID).\(context.routeToken.instanceID)"
        }
        if model.isFollowPageAuthorPlayback,
           let context = model.authorPlaybackContext {
            return "author.follow.\(context.routeToken.instanceID)"
        }
        if let context = model.authorPlaybackContext,
           !model.isFollowPageAuthorPlayback {
            return "author.\(context.routeToken.instanceID)"
        }
        return nil
    }

    private func closeFollowAuthorPlayback() {
        guard
            model.isFollowPageAuthorPlayback,
            !model.authorPlaybackUIState.showAuthor,
            model.canDismissAuthorPlaybackPage,
            !appRouter.isMenuInteractionGuarded,
            let instanceID = appRouter.authorPlaybackPageRoute?.instanceID
        else {
            return
        }
        let dismissalGeneration = appRouter.menuDismissalGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard
                !Task.isCancelled,
                model.isFollowPageAuthorPlayback,
                model.canDismissAuthorPlaybackPage,
                !appRouter.isMenuInteractionGuarded,
                appRouter.menuDismissalGeneration
                    == dismissalGeneration,
                appRouter.isActive(instanceID: instanceID)
            else {
                return
            }
            model.endAuthorPlayback()
            guard model.authorPlaybackContext == nil else {
                return
            }
            _ = appRouter.popAuthorPlaybackPage()
        }
    }

    private func ensureDetachedAuthorRoute() {
        guard detachedAuthorRouteInstanceID == nil else { return }
        let routeToken = appRouter.pushRootPage(
            routeID: "route.author.playback.page.detached",
            focusScopeID: "author.detached.focus",
            initialFocusControlID: "video",
            allowNested: true
        )
        detachedAuthorRouteInstanceID = routeToken?.instanceID
    }

    private func closeDetachedAuthorPlayback() {
        let instanceID = detachedAuthorRouteInstanceID
        model.endDetachedAuthorPlayback()
        if let instanceID {
            _ = appRouter.popRootPage(matching: instanceID)
            detachedAuthorRouteInstanceID = nil
        }
    }

    private func closeLivePlayback() {
        guard let context = model.livePlaybackContext else { return }
        model.endLivePlayback()
        if !context.ownsModelRoute {
            _ = appRouter.popRootPage(
                matching: context.routeToken.instanceID
            )
        }
    }

    private func closeQueuePlayback() {
        guard let context = model.queuePlaybackContext else { return }
        model.endQueuePlayback()
        if !context.ownsModelRoute {
            _ = appRouter.popRootPage(
                matching: context.routeToken.instanceID
            )
        }
    }

    #if DEBUG
    private var routeFocusStateValue: String {
        let stack =
            appRouter.hasPageRoutes
                ? appRouter.focusStack
                : (
                    model.detachedAuthorPlaybackSession?
                        .routeFocusStack
                    ?? model.routeFocusStack
                )
        let node = stack.activeNode
        let appScope = appRouter.hasPageRoutes
        let depth = appScope
            ? max(0, stack.nodes.count - 1)
            : stack.nodes.count
        return [
            "active:\(node?.routeID ?? "none")",
            "instance:\(node?.instanceID.uuidString ?? "none")",
            "last:\(node?.lastFocusedControlID ?? "none")",
            "depth:\(depth)",
            "generation:\(stack.generation)",
            "scope:\(appScope ? "app" : "section")"
        ].joined(separator: ",")
    }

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
