import AppKit
import WebKit

final class RvwWebView: WKWebView {
    var onHistoryNavigation: ((HistoryNavigationDirection) -> Void)?

    override func otherMouseDown(with event: NSEvent) {
        guard MouseNavigation.direction(forButtonNumber: event.buttonNumber) != nil else {
            super.otherMouseDown(with: event)
            return
        }
        // Consume the press so WebKit does not handle the side button.
    }

    override func otherMouseUp(with event: NSEvent) {
        guard let direction = MouseNavigation.direction(forButtonNumber: event.buttonNumber) else {
            super.otherMouseUp(with: event)
            return
        }
        onHistoryNavigation?(direction)
    }
}
