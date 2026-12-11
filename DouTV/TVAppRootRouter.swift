import Combine
import DouTVCore
import Foundation

struct TVFollowPageRoute: Equatable, Identifiable {
    let kind: FeedRelationKind
    let profile: FeedUserProfile
    let instanceID: UUID

    var id: UUID { instanceID }
}

struct TVAuthorPlaybackPageRoute: Equatable, Identifiable {
    let instanceID: UUID

    var id: UUID { instanceID }
}

@MainActor
final class TVAppRootRouter: ObservableObject {
    @Published private(set) var focusStack: TVRouteFocusStack
    @Published private(set) var followPageRoute: TVFollowPageRoute?
    @Published private(set) var authorPlaybackPageRoute:
        TVAuthorPlaybackPageRoute?
    @Published private(set) var menuGuardUntil: TimeInterval = 0
    @Published private(set) var menuDismissalGeneration = 0

    init() {
        // Every menu-bearing section reuses this one page instance.
        var stack = TVRouteFocusStack()
        _ = stack.reset(
            to: "route.app.root",
            focusScopeID: "app.root.focus",
            lastFocusedControlID: "section"
        )
        focusStack = stack
    }

    var activeRouteID: String? {
        focusStack.activeNode?.routeID
    }

    var activeToken: TVRouteFocusToken? {
        focusStack.activeToken
    }

    var hasPageRoutes: Bool {
        focusStack.nodes.count > 1
    }

    var baseRouteToken: TVRouteFocusToken {
        guard let token = focusStack.nodes.first?.token else {
            preconditionFailure("The app root page must remain on the stack")
        }
        return token
    }

    var isMenuInteractionGuarded: Bool {
        ProcessInfo.processInfo.systemUptime < menuGuardUntil
    }

    func noteMenuDismissal(
        for duration: TimeInterval = TVDesign.menuCloseGuardDuration
    ) {
        menuDismissalGeneration &+= 1
        armMenuGuard(for: duration)
    }

    @discardableResult
    func pushRootPage(
        routeID: String,
        focusScopeID: String,
        initialFocusControlID: String? = nil,
        allowNested: Bool = false
    ) -> TVRouteFocusToken? {
        guard allowNested || focusStack.nodes.count <= 1 else { return nil }
        return focusStack.push(
            routeID: routeID,
            focusScopeID: focusScopeID,
            initialFocusControlID: initialFocusControlID
        )
    }

    @discardableResult
    func popRootPage(matching instanceID: UUID) -> Bool {
        guard
            focusStack.nodes.count > 1,
            focusStack.activeNode?.instanceID == instanceID,
            followPageRoute?.instanceID != instanceID,
            authorPlaybackPageRoute?.instanceID != instanceID,
            let token = focusStack.activeToken,
            focusStack.pop(matching: token) != nil
        else {
            return false
        }
        armMenuGuard()
        return true
    }

    @discardableResult
    func pushFollowPage(
        kind: FeedRelationKind,
        profile: FeedUserProfile
    ) -> TVRouteFocusToken? {
        guard followPageRoute == nil, focusStack.nodes.count == 1 else {
            return nil
        }
        let token = focusStack.push(
            routeID: "route.\(kind.rawValue).page",
            focusScopeID: "\(kind.rawValue).page.focus",
            initialFocusControlID: "loading"
        )
        followPageRoute = TVFollowPageRoute(
            kind: kind,
            profile: profile,
            instanceID: token.instanceID
        )
        return token
    }

    @discardableResult
    func pushAuthorPlaybackPage(
        authorID: String
    ) -> TVRouteFocusToken? {
        guard
            let followPage = followPageRoute,
            authorPlaybackPageRoute == nil,
            activeToken?.instanceID == followPage.instanceID
        else {
            return nil
        }
        let token = focusStack.push(
            routeID: "route.author.playback.page.\(authorID)",
            focusScopeID: "author.playback.page.focus",
            initialFocusControlID: "author.panel.loading"
        )
        authorPlaybackPageRoute = TVAuthorPlaybackPageRoute(
            instanceID: token.instanceID
        )
        return token
    }

    @discardableResult
    func updateFocus(
        for token: TVRouteFocusToken,
        controlID: String?
    ) -> Bool {
        focusStack.updateFocus(for: token, controlID: controlID)
    }

    func isActive(instanceID: UUID) -> Bool {
        focusStack.activeNode?.instanceID == instanceID
    }

    func containsRootPage(routeID: String) -> Bool {
        focusStack.nodes.contains { $0.routeID == routeID }
    }

    func activeToken(for instanceID: UUID) -> TVRouteFocusToken? {
        guard focusStack.activeNode?.instanceID == instanceID else {
            return nil
        }
        return focusStack.activeToken
    }

    @discardableResult
    func popFollowPage() -> Bool {
        guard
            let followPage = followPageRoute,
            focusStack.activeNode?.instanceID
                == followPage.instanceID,
            let token = focusStack.activeToken,
            focusStack.pop(matching: token) != nil
        else {
            return false
        }
        followPageRoute = nil
        armMenuGuard()
        return true
    }

    @discardableResult
    func popAuthorPlaybackPage() -> Bool {
        guard
            let authorPlaybackPage = authorPlaybackPageRoute,
            focusStack.activeNode?.instanceID
                == authorPlaybackPage.instanceID,
            let token = focusStack.activeToken,
            focusStack.pop(matching: token) != nil
        else {
            return false
        }
        authorPlaybackPageRoute = nil
        armMenuGuard()
        return true
    }

    private func armMenuGuard(
        for duration: TimeInterval = TVDesign.menuCloseGuardDuration
    ) {
        menuGuardUntil = ProcessInfo.processInfo.systemUptime + duration
    }
}
