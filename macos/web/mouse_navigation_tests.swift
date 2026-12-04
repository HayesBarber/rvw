func testMouseNavigation() {
    expect(
        MouseNavigation.direction(forButtonNumber: 3) == .back,
        "button 3 should navigate back"
    )
    expect(
        MouseNavigation.direction(forButtonNumber: 4) == .forward,
        "button 4 should navigate forward"
    )
    for buttonNumber in [0, 1, 2, 5, -1] {
        expect(
            MouseNavigation.direction(forButtonNumber: buttonNumber) == nil,
            "button \(buttonNumber) should not navigate history"
        )
    }
}
