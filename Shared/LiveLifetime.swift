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

/// The local setting is independent of the optional remote dialogue. A
/// plain input is already the fallback and must not reopen itself on error.
struct LiveInputMode {
    private let route: LiveRoute
    private(set) var useEcho: Bool

    init(route: LiveRoute, preferEcho: Bool) {
        self.route = route
        useEcho = route == .openAI || preferEcho
    }

    mutating func retryWithoutEcho() -> Bool {
        guard route == .local, useEcho else { return false }
        useEcho = false
        return true
    }
}

/// During recognition the current turn owns the result. Protect the time
/// before the first output just like playback. Tapping remains independent.
enum LocalVoiceInput {
    case listen, pause, interrupt

    init(recognizing: Bool, answering: Bool, echo: Bool) {
        if recognizing { self = .pause }
        else if answering { self = echo ? .interrupt : .pause }
        else { self = .listen }
    }
}

/// A manual turn bypasses only onset and pause detection. The duration limit,
/// mute, cancellation and connection checks still apply.
enum LiveTrigger {
    case automatic, manual, finish

    func starts(strong: Int, speaking: Bool) -> Bool {
        self == .manual ? !speaking : strong >= (speaking ? 4 : 2)
    }

    func discardAtLimit(silence: Int) -> Bool {
        self == .manual || silence < 160
    }

    func ends(silence: Int, pause: Int) -> Bool {
        self == .finish || (self == .automatic && silence >= pause)
    }
}
