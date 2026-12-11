import Foundation

/// Identity for the currently active route and focus restoration epoch.
public struct TVRouteFocusToken: Equatable, Hashable, Sendable {
    public let routeID: String
    public let instanceID: UUID
    public let generation: Int

    public init(
        routeID: String,
        instanceID: UUID,
        generation: Int
    ) {
        self.routeID = routeID
        self.instanceID = instanceID
        self.generation = generation
    }
}

public struct TVRouteFocusNode: Equatable, Sendable {
    public let routeID: String
    public let instanceID: UUID
    public let focusScopeID: String
    public private(set) var lastFocusedControlID: String?
    public private(set) var focusRestorationGeneration: Int
    public private(set) var isActive: Bool

    fileprivate init(
        routeID: String,
        instanceID: UUID,
        focusScopeID: String,
        lastFocusedControlID: String?,
        focusRestorationGeneration: Int,
        isActive: Bool
    ) {
        self.routeID = routeID
        self.instanceID = instanceID
        self.focusScopeID = focusScopeID
        self.lastFocusedControlID = lastFocusedControlID
        self.focusRestorationGeneration = focusRestorationGeneration
        self.isActive = isActive
    }

    fileprivate mutating func updateFocus(_ controlID: String?) {
        guard isActive else { return }
        lastFocusedControlID = controlID
    }

    fileprivate mutating func setActive(_ active: Bool) {
        isActive = active
    }

    fileprivate mutating func advanceRestoration(to generation: Int) {
        focusRestorationGeneration = generation
    }

    public var token: TVRouteFocusToken {
        TVRouteFocusToken(
            routeID: routeID,
            instanceID: instanceID,
            generation: focusRestorationGeneration
        )
    }
}

public struct TVRouteFocusPopResult: Equatable, Sendable {
    public let popped: TVRouteFocusNode
    public let restored: TVRouteFocusNode?

    public init(
        popped: TVRouteFocusNode,
        restored: TVRouteFocusNode?
    ) {
        self.popped = popped
        self.restored = restored
    }
}

/// Executable route ownership for tvOS focus.
///
/// Only the final node is active. Pushing and popping advance one global
/// generation so delayed closures can reject focus work captured for an older
/// route instance.
public struct TVRouteFocusStack: Equatable, Sendable {
    public private(set) var nodes: [TVRouteFocusNode]
    public private(set) var generation: Int

    public init(nodes: [TVRouteFocusNode] = [], generation: Int = 0) {
        self.nodes = nodes
        self.generation = generation
    }

    public var activeNode: TVRouteFocusNode? {
        nodes.last
    }

    public var activeToken: TVRouteFocusToken? {
        activeNode?.token
    }

    public mutating func reset(
        to routeID: String,
        focusScopeID: String,
        lastFocusedControlID: String? = nil
    ) -> TVRouteFocusToken {
        generation &+= 1
        let node = TVRouteFocusNode(
            routeID: routeID,
            instanceID: UUID(),
            focusScopeID: focusScopeID,
            lastFocusedControlID: lastFocusedControlID,
            focusRestorationGeneration: generation,
            isActive: true
        )
        nodes = [node]
        return node.token
    }

    public mutating func push(
        routeID: String,
        focusScopeID: String,
        initialFocusControlID: String? = nil
    ) -> TVRouteFocusToken {
        deactivateAll()
        generation &+= 1
        let node = TVRouteFocusNode(
            routeID: routeID,
            instanceID: UUID(),
            focusScopeID: focusScopeID,
            lastFocusedControlID: initialFocusControlID,
            focusRestorationGeneration: generation,
            isActive: true
        )
        nodes.append(node)
        return node.token
    }

    @discardableResult
    public mutating func updateFocus(
        for token: TVRouteFocusToken,
        controlID: String?
    ) -> Bool {
        guard
            isActive(token),
            let index = nodes.indices.last
        else {
            return false
        }
        nodes[index].updateFocus(controlID)
        return true
    }

    @discardableResult
    public mutating func pop(
        matching token: TVRouteFocusToken
    ) -> TVRouteFocusPopResult? {
        guard
            let top = nodes.last,
            top.token == token
        else {
            return nil
        }
        nodes.removeLast()
        generation &+= 1
        if let index = nodes.indices.last {
            nodes[index].setActive(true)
            nodes[index].advanceRestoration(to: generation)
            let active = nodes[index]
            return TVRouteFocusPopResult(
                popped: top,
                restored: active
            )
        }
        return TVRouteFocusPopResult(popped: top, restored: nil)
    }

    public func isActive(_ token: TVRouteFocusToken) -> Bool {
        guard let top = nodes.last else { return false }
        return top.token == token
    }

    private mutating func deactivateAll() {
        for index in nodes.indices {
            nodes[index].setActive(false)
        }
    }
}
