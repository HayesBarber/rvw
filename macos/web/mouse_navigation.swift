import Foundation

enum HistoryNavigationDirection: Equatable {
    case back
    case forward
}

enum MouseNavigation {
    static func direction(forButtonNumber buttonNumber: Int) -> HistoryNavigationDirection? {
        switch buttonNumber {
        case 3: .back
        case 4: .forward
        default: nil
        }
    }

    /// AppKit reports a page-swipe gesture with a positive delta for back and a
    /// negative delta for forward. Phase-only events have a zero delta.
    static func direction(forSwipeDeltaX deltaX: CGFloat) -> HistoryNavigationDirection? {
        if deltaX > 0 { return .back }
        if deltaX < 0 { return .forward }
        return nil
    }

    /// System-defined events encode the button number as a bit in `data1`
    /// (`1 << buttonNumber`), so bits 3 and 4 identify back and forward.
    static func direction(forSystemDefinedData1 data1: Int) -> HistoryNavigationDirection? {
        if data1 & (1 << 3) != 0 { return .back }
        if data1 & (1 << 4) != 0 { return .forward }
        return nil
    }
}

/// Coalesces the multiple event paths a single side-button press can produce.
struct MouseNavigationCooldown {
    let interval: TimeInterval
    private var lastDirection: HistoryNavigationDirection?
    private var lastTimestamp: TimeInterval?

    init(interval: TimeInterval = 0.15) {
        self.interval = interval
    }

    mutating func shouldNavigate(
        _ direction: HistoryNavigationDirection,
        at timestamp: TimeInterval
    ) -> Bool {
        if lastDirection == direction,
            let lastTimestamp,
            timestamp - lastTimestamp < interval
        {
            return false
        }
        lastDirection = direction
        lastTimestamp = timestamp
        return true
    }
}
