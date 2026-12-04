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
}
