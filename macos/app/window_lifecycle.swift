import AppKit

func retainApplicationWindowAfterClose(_ window: NSWindow) {
    window.isReleasedWhenClosed = false
}

func hideWindowTrafficLights(_ window: NSWindow) {
    window.standardWindowButton(.closeButton)?.isHidden = true
    window.standardWindowButton(.miniaturizeButton)?.isHidden = true
    window.standardWindowButton(.zoomButton)?.isHidden = true
}
