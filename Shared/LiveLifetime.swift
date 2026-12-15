import Foundation

/// A dimmed, frontmost watch app and a dismissed app have different privacy
/// boundaries. A lowered wrist can only continue an already started local call.
enum LiveVisibility: Equatable, Sendable {
    case awake, lowered, background

    static func resolve(active: Bool, dimmed: Bool, background: Bool) -> Self {
        if background { return .background }
        return active && !dimmed ? .awake : .lowered
    }

    func permits(_ route: LiveRoute, optedIn: Bool, connected: Bool) -> Bool {
        switch self {
        case .awake: true
        case .lowered: connected && optedIn && route == .local
        case .background: false
        }
    }
}

extension LiveRoute {
    var maximumDuration: Duration { self == .local ? .seconds(3600) : .seconds(600) }

    var timeLimitMessage: String {
        self == .local
            ? "Nach einer Stunde ist das Mikrofon aus. Du kannst neu starten."
            : "Nach zehn Minuten ist das Mikrofon aus. Du kannst neu starten."
    }

    func silenceLimit(longer: Bool) -> Duration {
        self == .local && longer ? .seconds(120) : .seconds(30)
    }
}
