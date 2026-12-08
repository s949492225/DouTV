import Foundation

public enum TVPresentationLayerKind: Int, CaseIterable, Comparable, Sendable {
    case playback
    case playbackControls
    case pageOverlay
    case sidePanel
    case globalModal

    public static func < (
        lhs: TVPresentationLayerKind,
        rhs: TVPresentationLayerKind
    ) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct TVPresentationLayer: Equatable, Sendable {
    public let id: String
    public let kind: TVPresentationLayerKind
    public let depth: Int
    public let focusTarget: String

    public init(
        id: String,
        kind: TVPresentationLayerKind,
        depth: Int = 0,
        focusTarget: String
    ) {
        self.id = id
        self.kind = kind
        self.depth = depth
        self.focusTarget = focusTarget
    }
}

public struct TVPresentationStack: Sendable {
    public private(set) var layers: [TVPresentationLayer]

    public init(layers: [TVPresentationLayer] = []) {
        self.layers = layers
    }

    public var focusOwner: TVPresentationLayer? {
        guard let index = focusOwnerIndex else { return nil }
        return layers[index]
    }

    public var allowsPlaybackDirectionalCommands: Bool {
        focusOwner?.kind == .playback
    }

    public mutating func present(_ layer: TVPresentationLayer) {
        layers.append(layer)
    }

    @discardableResult
    public mutating func dismissTopmost() -> TVPresentationLayer? {
        guard let index = focusOwnerIndex else { return nil }
        return layers.remove(at: index)
    }

    private var focusOwnerIndex: Int? {
        layers.indices.max { lhs, rhs in
            let left = layers[lhs]
            let right = layers[rhs]
            if left.kind != right.kind {
                return left.kind < right.kind
            }
            if left.depth != right.depth {
                return left.depth < right.depth
            }
            return lhs < rhs
        }
    }
}
