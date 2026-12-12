import DouTVCore
import SwiftUI

/// One independently retained author-playback page above its source page.
///
/// The source model owns the child session; this view owns only its route token,
/// activation-driven focus, and recursive child presentation. Opening another
/// work always creates another node, so A -> B -> C returns in stack order.
struct TVDetachedAuthorPlaybackRoute: View {
    @ObservedObject var sourceModel: FeedViewModel
    @ObservedObject var session: FeedViewModel
    @ObservedObject var appRouter: TVAppRootRouter
    let depth: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var focusScope
    @State private var routeToken: TVRouteFocusToken?

    private var childSession: FeedViewModel? {
        session.detachedAuthorPlaybackSession
    }

    private var routeIsActive: Bool {
        guard let routeToken else { return false }
        return appRouter.isActive(instanceID: routeToken.instanceID)
    }

    private var pageIsActive: Bool {
        routeIsActive && childSession == nil
    }

    var body: some View {
        ZStack {
            if routeToken != nil {
                TVAuthorPlaybackPage(
                    model: session,
                    uiState: session.authorPlaybackUIState,
                    focusScope: focusScope,
                    routeIsActive: { pageIsActive },
                    onRouteFocusChanged: updateRouteFocus,
                    onAuthorPanelRouteFocusChanged: updatePanelRouteFocus,
                    onClose: closePage
                )
                .disabled(!pageIsActive)
                .allowsHitTesting(pageIsActive)
                .accessibilityHidden(!pageIsActive)
                .opacity(pageIsActive ? 1 : 0)
                .transition(routeTransition)
            }

            if let childSession {
                TVDetachedAuthorPlaybackRoute(
                    sourceModel: session,
                    session: childSession,
                    appRouter: appRouter,
                    depth: depth + 1
                )
                .id(childSession.playbackPageInstanceID)
                .transition(routeTransition)
                .zIndex(1)
            }

            #if DEBUG
            if pageIsActive {
                routeDebugOverlay
            }
            #endif
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: childSession?.playbackPageInstanceID
        )
        .onAppear(perform: ensureRoute)
        .onChange(
            of: sourceModel.detachedAuthorPlaybackPresentationID
        ) { _, presentationID in
            if presentationID == nil {
                retireRouteIfNeeded()
            }
        }
        .onDisappear(perform: retireRouteIfNeeded)
    }

    private var routeTransition: AnyTransition {
        reduceMotion ? .identity : .opacity
    }

    #if DEBUG
    private var routeDebugOverlay: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("播放页面路由状态")
            .accessibilityValue(
                [
                    "depth:\(depth)",
                    "session:\(session.playbackPageInstanceID.uuidString)",
                    "parent:\(sourceModel.playbackPageInstanceID.uuidString)",
                    "active:\(pageIsActive)",
                    "covered:\(childSession != nil)",
                    "work:\(session.current?.id ?? "none")"
                ].joined(separator: ",")
            )
            .accessibilityIdentifier(
                "doutv.playback.page.state.\(depth)"
            )
            .allowsHitTesting(false)
    }
    #endif

    private func ensureRoute() {
        guard routeToken == nil else { return }
        routeToken = appRouter.pushRootPage(
            routeID:
                "route.author.playback.page.detached." +
                session.playbackPageInstanceID.uuidString,
            focusScopeID:
                "author.detached.focus." +
                session.playbackPageInstanceID.uuidString,
            initialFocusControlID: "video",
            allowNested: true
        )
    }

    private func closePage() {
        guard
            pageIsActive,
            !appRouter.isMenuInteractionGuarded,
            let token = routeToken
        else {
            return
        }
        session.pauseForInactivity()
        guard appRouter.popRootPage(matching: token.instanceID) else {
            session.resumeIfNeeded()
            return
        }
        sourceModel.endDetachedAuthorPlayback()
    }

    private func retireRouteIfNeeded() {
        guard
            sourceModel.detachedAuthorPlaybackPresentationID == nil,
            let token = routeToken,
            appRouter.isActive(instanceID: token.instanceID)
        else {
            return
        }
        _ = appRouter.popRootPage(matching: token.instanceID)
    }

    private func updateRouteFocus(_ target: TVFocusTarget) {
        guard
            let routeToken,
            let activeToken = appRouter.activeToken(
                for: routeToken.instanceID
            )
        else {
            return
        }
        appRouter.updateFocus(
            for: activeToken,
            controlID: target == .playback
                ? "video"
                : String(describing: target)
        )
    }

    private func updatePanelRouteFocus(_ controlID: String) {
        guard
            let routeToken,
            let activeToken = appRouter.activeToken(
                for: routeToken.instanceID
            )
        else {
            return
        }
        appRouter.updateFocus(for: activeToken, controlID: controlID)
    }
}
