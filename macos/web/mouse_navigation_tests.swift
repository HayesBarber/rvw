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

    expect(
        MouseNavigation.direction(forSwipeDeltaX: 1) == .back,
        "a positive swipe delta should navigate back"
    )
    expect(
        MouseNavigation.direction(forSwipeDeltaX: -1) == .forward,
        "a negative swipe delta should navigate forward"
    )
    expect(
        MouseNavigation.direction(forSwipeDeltaX: 0) == nil,
        "a phase-only swipe should not navigate history"
    )

    expect(
        MouseNavigation.direction(forSystemDefinedData1: 1 << 3) == .back,
        "auxiliary back-button data should navigate back"
    )
    expect(
        MouseNavigation.direction(forSystemDefinedData1: 1 << 4) == .forward,
        "auxiliary forward-button data should navigate forward"
    )
    for data1 in [0, 1, 1 << 2, 1 << 5] {
        expect(
            MouseNavigation.direction(forSystemDefinedData1: data1) == nil,
            "auxiliary data \(data1) should not navigate history"
        )
    }

    var cooldown = MouseNavigationCooldown(interval: 0.15)
    expect(cooldown.shouldNavigate(.back, at: 1), "the first press should navigate")
    expect(
        !cooldown.shouldNavigate(.back, at: 1.05),
        "a duplicate press from another event path should be ignored"
    )
    expect(
        cooldown.shouldNavigate(.forward, at: 1.05),
        "a different direction should navigate immediately"
    )
    expect(
        cooldown.shouldNavigate(.back, at: 1.2),
        "the same direction should navigate after the cooldown"
    )
}
