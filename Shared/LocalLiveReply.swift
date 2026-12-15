import Foundation

/// An explicit stop on iPhone can cut short a quiet local session. No content
/// or persistent delivery. Only the exact active call may consume it.
struct LocalLiveStop: Codable, Sendable {
    enum Reason: String, Codable, Sendable {
        case hangUp, disabled, permission

        var message: String {
            switch self {
            case .hangUp: "Gespräch auf dem iPhone beendet."
            case .disabled: "Die Watch-Verbindung wurde ausgeschaltet."
            case .permission: "Die Spracherkennung wurde auf dem iPhone ausgeschaltet."
            }
        }
    }

    let stoppedLocalID: UUID
    let reason: Reason

    func applies(to id: UUID?, route: LiveRoute) -> Bool {
        route == .local && stoppedLocalID == id
    }
}

/// Local speech uses only the reply path of Watch-initiated messages. A reachable
/// iPhone can answer a request even when it cannot initiate a second conversation.
enum LocalLiveReply {
    static func pack(for request: LivePacket, event: LivePacket.Event, text: String = "",
                     pair: BilingualTranscript? = nil) -> Data {
        let turn = event == .problem ? nil : request.turn
        var packet = LivePacket(request.liveID, event, turn: turn, text: text, pair: pair)
        packet.sequence = request.sequence
        guard packet.valid, let bytes = try? Wire.pack(packet) else { return Data() }
        return bytes
    }

    /// The transport may acknowledge different requests in a different order.
    /// Bind responses to the exact session, request number, event and turn.
    static func unpack(_ bytes: Data, id: UUID, sequence: Int, request: LivePacket.Event,
                       turn: UUID?) throws -> LivePacket? {
        let mismatch = RelayFailure("Aktualisiere Lumi auf iPhone und Watch auf dieselbe Version.")
        if bytes == Data([1]) {
            guard [.input, .ping, .discard, .close].contains(request) else { throw mismatch }
            return nil
        }
        guard let packet = try? Wire.unpack(LivePacket.self, bytes), packet.valid,
              packet.liveID == id, packet.sequence == sequence, packet.addressedToWatch else { throw mismatch }
        if packet.event == .problem { return packet }
        guard packet.turn == turn else { throw mismatch }
        switch (request, packet.event) {
        case (.check, .ready), (.local, .ready), (.interpret, .ready), (.input, .partial),
             (.commit, .recognized), (.commit, .interpreted), (.commit, .empty):
            return packet
        default: throw mismatch
        }
    }
}

/// One reply handler per committed utterance. The recognizer can finalize either
/// before or after the Watch signals the end. Never deliver a partial as final.
@MainActor
final class LocalTurnReply {
    let turn: UUID
    private var partial = ""
    private var terminal: (LivePacket.Event, String, BilingualTranscript?)?
    private var pending: ((LivePacket.Event, String, BilingualTranscript?) -> Void)?
    private(set) var resolved = false
    var accepting: Bool { terminal == nil && pending == nil && !resolved }

    init(turn: UUID) { self.turn = turn }

    func update(_ event: LivePacket.Event, _ text: String, _ pair: BilingualTranscript?) {
        guard !resolved, terminal == nil else { return }
        if event == .partial {
            if pending == nil { partial = text }
            return
        }
        guard [.recognized, .interpreted, .empty, .problem].contains(event) else { return }
        partial = ""
        terminal = (event, text, pair)
        flush()
    }

    func receipt(for packet: LivePacket) -> Data {
        guard packet.turn == turn, !partial.isEmpty else { return Data([1]) }
        defer { partial = "" }
        return LocalLiveReply.pack(for: packet, event: .partial, text: partial)
    }

    func commit(_ packet: LivePacket, reply: @escaping (Data) -> Void) {
        guard packet.turn == turn, !resolved, pending == nil else {
            reply(LocalLiveReply.pack(for: packet, event: .empty))
            return
        }
        pending = { event, text, pair in
            reply(LocalLiveReply.pack(for: packet, event: event, text: text, pair: pair))
        }
        flush()
    }

    func cancel(problem: String? = nil) {
        guard !resolved else { return }
        terminal = nil
        partial = ""
        resolved = true
        let callback = pending
        pending = nil
        callback?(problem == nil ? .empty : .problem, problem ?? "", nil)
    }

    private func flush() {
        guard let pending, let result = terminal else { return }
        self.pending = nil
        terminal = nil
        resolved = true
        pending(result.0, result.1, result.2)
    }
}
