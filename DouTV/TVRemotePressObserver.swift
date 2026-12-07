import SwiftUI
import UIKit

struct TVRemotePressObserver: UIViewRepresentable {
    let isActive: Bool
    let captureDirectionalPresses: () -> Bool
    let onDirectionBegan: (UIPress.PressType) -> Void
    let onHoldBegan: (UIPress.PressType) -> Void
    let onDirectionEnded: (UIPress.PressType, Bool) -> Void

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
        private let recognizer = DirectionalPressGestureRecognizer()

        override init() {
            super.init()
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

        func update(from representable: TVRemotePressObserver) {
            isActive = representable.isActive
            captureDirectionalPresses = representable.captureDirectionalPresses
            onDirectionBegan = representable.onDirectionBegan
            onHoldBegan = representable.onHoldBegan
            onDirectionEnded = representable.onDirectionEnded
            recognizer.shouldCapture = { [weak self] in
                guard let self else { return false }
                return self.isActive && (self.captureDirectionalPresses?() ?? false)
            }
        }

        func attach(to window: UIWindow?) {
            guard self.window !== window else { return }
            detach()
            guard let window else { return }
            self.window = window
            window.addGestureRecognizer(recognizer)
        }

        func detach() {
            guard let window else { return }
            window.removeGestureRecognizer(recognizer)
            self.window = nil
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

    private let holdThreshold: TimeInterval = 0.45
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
