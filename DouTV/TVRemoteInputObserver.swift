import SwiftUI
import UIKit

struct TVRemoteInputObserver: UIViewRepresentable {
    let isActive: Bool
    let captureDirectionalPresses: () -> Bool
    let onDirectionBegan: (UIPress.PressType) -> Void
    let onHoldBegan: (UIPress.PressType) -> Void
    let onDirectionEnded: (UIPress.PressType, Bool) -> Void
    let captureHorizontalPans: () -> Bool
    let onHorizontalPanBegan: () -> Void
    let onHorizontalPanChanged: (CGPoint) -> Void
    let onHorizontalPanEnded: (Bool, CGPoint, CGPoint) -> Void

    init(
        isActive: Bool,
        captureDirectionalPresses: @escaping () -> Bool,
        onDirectionBegan: @escaping (UIPress.PressType) -> Void,
        onHoldBegan: @escaping (UIPress.PressType) -> Void,
        onDirectionEnded: @escaping (UIPress.PressType, Bool) -> Void,
        captureHorizontalPans: @escaping () -> Bool = { false },
        onHorizontalPanBegan: @escaping () -> Void = {},
        onHorizontalPanChanged: @escaping (CGPoint) -> Void = { _ in },
        onHorizontalPanEnded: @escaping (
            Bool,
            CGPoint,
            CGPoint
        ) -> Void = { _, _, _ in }
    ) {
        self.isActive = isActive
        self.captureDirectionalPresses = captureDirectionalPresses
        self.onDirectionBegan = onDirectionBegan
        self.onHoldBegan = onHoldBegan
        self.onDirectionEnded = onDirectionEnded
        self.captureHorizontalPans = captureHorizontalPans
        self.onHorizontalPanBegan = onHorizontalPanBegan
        self.onHorizontalPanChanged = onHorizontalPanChanged
        self.onHorizontalPanEnded = onHorizontalPanEnded
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ObserverHostView {
        let view = ObserverHostView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        context.coordinator.update(from: self)
        return view
    }

    func updateUIView(_ uiView: ObserverHostView, context: Context) {
        context.coordinator.update(from: self)
    }

    static func dismantleUIView(_ uiView: ObserverHostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private weak var window: UIWindow?
        private var recognizersAttached = false
        private let recognizer = DirectionalPressGestureRecognizer()
        private let panRecognizer = UIPanGestureRecognizer(
            target: nil,
            action: nil
        )

        override init() {
            super.init()
            panRecognizer.delegate = self
            panRecognizer.cancelsTouchesInView = false
            panRecognizer.delaysTouchesBegan = false
            panRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.indirect.rawValue)
            ]
            panRecognizer.addTarget(
                self,
                action: #selector(handleHorizontalPan(_:))
            )
            recognizer.delegate = self
            recognizer.onDirectionBegan = { [weak self] type in
                self?.onDirectionBegan?(type)
            }
            recognizer.onHoldBegan = { [weak self] type in
                self?.onHoldBegan?(type)
            }
            recognizer.onDirectionEnded = { [weak self] type, didHold in
                self?.onDirectionEnded?(type, didHold)
            }
        }

        private var isActive = false
        private var captureDirectionalPresses: (() -> Bool)?
        private var onDirectionBegan: ((UIPress.PressType) -> Void)?
        private var onHoldBegan: ((UIPress.PressType) -> Void)?
        private var onDirectionEnded: ((UIPress.PressType, Bool) -> Void)?
        private var captureHorizontalPans: (() -> Bool)?
        private var onHorizontalPanBegan: (() -> Void)?
        private var onHorizontalPanChanged: ((CGPoint) -> Void)?
        private var onHorizontalPanEnded: ((Bool, CGPoint, CGPoint) -> Void)?

        func update(from representable: TVRemoteInputObserver) {
            isActive = representable.isActive
            captureDirectionalPresses = representable.captureDirectionalPresses
            onDirectionBegan = representable.onDirectionBegan
            onHoldBegan = representable.onHoldBegan
            onDirectionEnded = representable.onDirectionEnded
            captureHorizontalPans = representable.captureHorizontalPans
            onHorizontalPanBegan = representable.onHorizontalPanBegan
            onHorizontalPanChanged = representable.onHorizontalPanChanged
            onHorizontalPanEnded = representable.onHorizontalPanEnded
            recognizer.shouldCapture = { [weak self] in
                guard let self else { return false }
                let panIsActive = self.panRecognizer.state == .began
                    || self.panRecognizer.state == .changed
                return self.isActive
                    && !panIsActive
                    && (self.captureDirectionalPresses?() ?? false)
            }
            synchronizeRecognizerAttachment()
        }

        func attach(to window: UIWindow?) {
            if self.window !== window {
                removeRecognizers()
            }
            self.window = window
            synchronizeRecognizerAttachment()
        }

        func detach() {
            removeRecognizers()
            self.window = nil
        }

        private func synchronizeRecognizerAttachment() {
            guard let window else {
                removeRecognizers()
                return
            }
            if isActive, !recognizersAttached {
                window.addGestureRecognizer(recognizer)
                window.addGestureRecognizer(panRecognizer)
                recognizersAttached = true
            } else if !isActive, recognizersAttached {
                removeRecognizers()
            }
        }

        private func removeRecognizers() {
            guard recognizersAttached, let window else {
                recognizersAttached = false
                return
            }
            window.removeGestureRecognizer(recognizer)
            window.removeGestureRecognizer(panRecognizer)
            recognizersAttached = false
        }

        func gestureRecognizerShouldBegin(
            _ gestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard gestureRecognizer === panRecognizer else { return true }
            guard
                isActive,
                captureHorizontalPans?() ?? false,
                let view = panRecognizer.view
            else {
                return false
            }

            let velocity = panRecognizer.velocity(in: view)
            let translation = panRecognizer.translation(in: view)
            let movement = abs(velocity.x) + abs(velocity.y) >= 1
                ? velocity
                : translation
            guard max(abs(movement.x), abs(movement.y)) >= 2 else {
                return false
            }
            return abs(movement.x) >= abs(movement.y) * 1.25
        }

        @objc private func handleHorizontalPan(
            _ recognizer: UIPanGestureRecognizer
        ) {
            guard let view = recognizer.view else { return }
            switch recognizer.state {
            case .began:
                onHorizontalPanBegan?()
            case .changed:
                onHorizontalPanChanged?(
                    recognizer.translation(in: view)
                )
            case .ended:
                onHorizontalPanEnded?(
                    true,
                    recognizer.translation(in: view),
                    recognizer.velocity(in: view)
                )
            case .cancelled, .failed:
                onHorizontalPanEnded?(
                    false,
                    recognizer.translation(in: view),
                    recognizer.velocity(in: view)
                )
            default:
                break
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    final class ObserverHostView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }
}

private final class DirectionalPressGestureRecognizer: UIGestureRecognizer {
    var shouldCapture: () -> Bool = { false }
    var onDirectionBegan: ((UIPress.PressType) -> Void)?
    var onHoldBegan: ((UIPress.PressType) -> Void)?
    var onDirectionEnded: ((UIPress.PressType, Bool) -> Void)?

    private let holdThreshold: TimeInterval = 0.30
    private var activeType: UIPress.PressType?
    private var didBeginHold = false
    private var holdWorkItem: DispatchWorkItem?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        allowedPressTypes = [
            NSNumber(value: UIPress.PressType.upArrow.rawValue),
            NSNumber(value: UIPress.PressType.downArrow.rawValue),
            NSNumber(value: UIPress.PressType.leftArrow.rawValue),
            NSNumber(value: UIPress.PressType.rightArrow.rawValue)
        ]
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard state == .possible else {
            return
        }
        guard shouldCapture(), let type = directionalType(in: presses) else {
            state = .failed
            return
        }

        activeType = type
        didBeginHold = false
        state = .began
        onDirectionBegan?(type)

        guard type == .leftArrow || type == .rightArrow else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activeType == type, self.state == .began else { return }
            self.didBeginHold = true
            self.onHoldBegan?(type)
        }
        holdWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + holdThreshold, execute: work)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finish(type: directionalType(in: presses), cancelled: false)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finish(type: directionalType(in: presses), cancelled: true)
    }

    override func reset() {
        super.reset()
        holdWorkItem?.cancel()
        holdWorkItem = nil
        activeType = nil
        didBeginHold = false
    }

    private func finish(type: UIPress.PressType?, cancelled: Bool) {
        guard let activeType, type == nil || type == activeType else { return }
        holdWorkItem?.cancel()
        holdWorkItem = nil
        let endedType = activeType
        let held = didBeginHold
        self.activeType = nil
        didBeginHold = false
        state = cancelled ? .cancelled : .ended
        onDirectionEnded?(endedType, held)
    }

    private func directionalType(in presses: Set<UIPress>) -> UIPress.PressType? {
        let candidate = presses.first?.type
        switch candidate {
        case .upArrow, .downArrow, .leftArrow, .rightArrow:
            return candidate
        default:
            return nil
        }
    }
}
