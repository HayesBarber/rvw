import AppKit

/// Mouse back/forward buttons do not reach WKWebView as DOM events. Depending
/// on the mouse and driver they arrive as regular mouse buttons, swipe
/// gestures, or system-defined aux-button events, so monitor every path at the
/// application boundary.
final class MouseNavigationMonitor {
    /// `NX_SUBTYPE_AUX_MOUSE_BUTTONS`; AppKit does not expose a Swift name.
    private static let auxiliaryMouseButtonSubtype: Int16 = 7

    private let onNavigate: (HistoryNavigationDirection) -> Void
    private var monitor: Any?
    private var cooldown = MouseNavigationCooldown()
    private var swipeHandled = false

    init(onNavigate: @escaping (HistoryNavigationDirection) -> Void) {
        self.onNavigate = onNavigate
    }

    deinit {
        stop()
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.otherMouseDown, .otherMouseUp, .swipe, .systemDefined]
        ) { [weak self] event in
            self?.handle(event) ?? event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .otherMouseDown:
            guard MouseNavigation.direction(forButtonNumber: event.buttonNumber) != nil else {
                return event
            }
            return nil
        case .otherMouseUp:
            guard let direction = MouseNavigation.direction(forButtonNumber: event.buttonNumber) else {
                return event
            }
            navigate(direction, at: event.timestamp)
            return nil
        case .swipe:
            // A swipe arrives as a began/changed/ended sequence. Navigate at
            // most once per gesture and reset when the gesture ends.
            let direction = MouseNavigation.direction(forSwipeDeltaX: event.deltaX)
            if event.phase.isEmpty {
                guard let direction else { return event }
                navigate(direction, at: event.timestamp)
                return nil
            }
            if event.phase.contains(.began) {
                swipeHandled = false
            }
            if let direction, !swipeHandled {
                navigate(direction, at: event.timestamp)
                swipeHandled = true
            }
            if event.phase.contains(.ended) {
                swipeHandled = false
            }
            return direction == nil ? event : nil
        case .systemDefined:
            // Aux mouse buttons encode the button in `data1`; `data2` is
            // non-zero only on the press.
            guard event.subtype.rawValue == Self.auxiliaryMouseButtonSubtype,
                let direction = MouseNavigation.direction(forSystemDefinedData1: event.data1)
            else {
                return event
            }
            if event.data2 != 0 {
                navigate(direction, at: event.timestamp)
            }
            return nil
        default:
            return event
        }
    }

    private func navigate(_ direction: HistoryNavigationDirection, at timestamp: TimeInterval) {
        guard cooldown.shouldNavigate(direction, at: timestamp) else { return }
        onNavigate(direction)
    }
}
