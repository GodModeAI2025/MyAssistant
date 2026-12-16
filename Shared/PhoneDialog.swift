import Foundation

/// Pure control state for the conversation on the phone. A canceled turn
/// cannot complete a later one, even if a framework calls back after a stop.
struct PhoneDialog {
    enum Phase: Equatable {
        case idle, permission, starting, listening, hearing, recognizing, choosing, thinking, showing, speaking
    }

    private(set) var phase: Phase = .idle
    private(set) var session: UUID?
    private(set) var turn: UUID?
    private(set) var muted = false
    private(set) var history: [RelayMessage] = []
    private var pending: [RelayMessage] = []

    var active: Bool { session != nil }
    var interruptible: Bool { [.recognizing, .thinking, .showing, .speaking].contains(phase) }
    var mayInterrupt: Bool { interruptible && phase != .recognizing }

    mutating func begin(_ id: UUID) -> Bool {
        guard !active else { return false }
        self = Self()
        session = id
        phase = .permission
        return true
    }

    mutating func authorized(_ id: UUID) -> Bool {
        guard session == id, phase == .permission else { return false }
        phase = .starting
        return true
    }

    mutating func ready(_ id: UUID) {
        guard session == id, phase == .starting else { return }
        phase = .listening
    }

    mutating func reopenInput(_ id: UUID) -> Bool {
        guard session == id, phase == .listening, !muted, turn == nil else { return false }
        phase = .starting
        return true
    }

    mutating func beginTurn(_ id: UUID) -> Bool {
        guard !muted, phase == .listening || mayInterrupt else { return false }
        pending = []
        turn = id
        phase = .hearing
        return true
    }

    mutating func commit(_ id: UUID) -> Bool {
        guard turn == id, phase == .hearing else { return false }
        phase = .recognizing
        return true
    }

    mutating func chooseLanguage(_ id: UUID) -> Bool {
        guard turn == id, phase == .recognizing else { return false }
        phase = .choosing
        return true
    }

    mutating func answer(_ id: UUID, showing: Bool = false) -> Bool {
        guard turn == id, phase == .recognizing || phase == .choosing else { return false }
        phase = showing ? .showing : .thinking
        return true
    }

    mutating func speaking(_ id: UUID) {
        guard turn == id, phase == .thinking else { return }
        phase = .speaking
    }

    mutating func remember(_ id: UUID, question: String, answer: String) {
        guard turn == id, phase == .speaking || phase == .thinking else { return }
        pending = [.init(user: true, text: String(question.prefix(1200))),
                   .init(user: false, text: String(answer.prefix(1200)))]
    }

    @discardableResult
    mutating func resume(_ id: UUID, completed: Bool) -> Bool {
        guard turn == id else { return false }
        if completed { history = Array((history + pending).suffix(6)) }
        pending = []
        turn = nil
        phase = .listening
        return true
    }

    mutating func toggleMute() -> Bool {
        guard active, ![.permission, .starting, .choosing].contains(phase) else { return false }
        muted.toggle()
        if muted, let turn, phase == .hearing || phase == .recognizing {
            resume(turn, completed: false)
            return true
        }
        return false
    }

    mutating func end() { self = Self() }
}

/// Sentences go to speech synthesis once. If a streamed opening is revised,
/// report it instead of reading two conflicting answers or repeating a prefix.
struct SpokenResponse {
    private var opening: String?
    private var queue: [String] = []
    private(set) var final = false
    private(set) var rendering = false
    var drained: Bool { final && queue.isEmpty && !rendering }

    mutating func start(_ text: String) -> Bool {
        guard !final, opening == nil, !text.isEmpty else { return false }
        opening = text
        queue.append(text)
        return true
    }

    mutating func finish(_ text: String) throws {
        guard !final, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RelayFailure("Die Antwort war leer. Bitte frag noch einmal.")
        }
        if let opening, !text.hasPrefix(opening) {
            throw RelayFailure("Lumi hat die Antwort korrigiert. Bitte frag noch einmal.")
        }
        let rest = text.dropFirst(opening?.count ?? 0).trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { queue.append(rest) }
        final = true
    }

    mutating func next() -> String? {
        guard !rendering, !queue.isEmpty else { return nil }
        rendering = true
        return queue.removeFirst()
    }

    mutating func rendered() { rendering = false }
}
