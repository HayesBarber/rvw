import AppKit

func testWindowLifecycle() {
    let window = NSWindow(
        contentRect: .zero,
        styleMask: [.titled],
        backing: .buffered,
        defer: false
    )
    expect(window.isReleasedWhenClosed, "AppKit windows should release themselves by default")

    retainApplicationWindowAfterClose(window)

    expect(
        !window.isReleasedWhenClosed,
        "the application session should retain its window after it closes"
    )
}

func testWindowTrafficLightsAreHidden() {
    let window = NSWindow(
        contentRect: .zero,
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
    )

    hideWindowTrafficLights(window)

    for buttonType in [
        NSWindow.ButtonType.closeButton,
        .miniaturizeButton,
        .zoomButton,
    ] {
        expect(
            window.standardWindowButton(buttonType)?.isHidden == true,
            "the application window should hide its traffic light buttons"
        )
    }
}
