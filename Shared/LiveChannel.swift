#if os(iOS) || os(watchOS)
import Foundation
import WatchConnectivity

/// WCSession delivers immediate messages serially. Every live message has
/// a short receipt. Bound the outstanding messages even if the peer stalls.
@MainActor
final class LiveChannel {
    private let id: UUID
    private let route: LiveRoute
    private var inbound: LiveSequence
    private var sent = 0
    private var deadlines: [Int: ContinuousClock.Instant] = [:]
    private var latestPartial = -1
    private let localReply: @MainActor (LivePacket) -> Void
    private var failed = false
    private(set) var errorCode: Int?
    private let onFailure: @MainActor (String) -> Void

    init(id: UUID, route: LiveRoute, localReply: @escaping @MainActor (LivePacket) -> Void = { _ in },
         failure: @escaping @MainActor (String) -> Void) {
        self.localReply = localReply
        self.id = id
        self.route = route
        inbound = LiveSequence(id)
        self.onFailure = failure
    }

    var healthy: Bool {
        guard !failed, WCSession.default.activationState == .activated,
              WCSession.default.isReachable else { return false }
        if let first = deadlines.values.min(), first < .now { return false }
        return true
    }

    func take(_ packet: LivePacket) -> Bool {
        guard !failed, id == packet.liveID else { return false }
        switch inbound.receive(packet) {
        case .stale: return false
        case .accept where route.allows(packet): return true
        default:
            fail("Daten fehlen. Bitte starte das Gespräch neu.")
            return false
        }
    }

    func post(_ event: LivePacket.Event, turn: UUID? = nil, text: String = "",
              payload: Data? = nil, milliseconds: Int = 0, pair: BilingualTranscript? = nil, diagnostics: Data? = nil) {
        guard !failed else { return }
        var packet = LivePacket(id, event, turn: turn, text: text,
                                payload: payload, milliseconds: milliseconds, pair: pair)
        let number = sent
        packet.sequence = number
        if let diagnostics, diagnostics.count <= 8192 { packet.diagnostics = diagnostics }
        guard packet.valid, route.allows(packet), let bytes = try? Wire.pack(packet) else {
            fail("Die Geräte verwenden unterschiedliche Versionen. Bitte aktualisiere Lumi.")
            return
        }
        guard healthy, deadlines.count < 24 else {
            fail("iPhone nicht erreichbar. Öffne Lumi auf dem iPhone und halte die Geräte nah beieinander.")
            return
        }
        sent += 1
        let timeout: Duration = route == .local ? (event == .commit ? .seconds(20) : .seconds(8)) : .seconds(4)
        deadlines[number] = ContinuousClock.now.advanced(by: timeout)
        WCSession.default.sendMessageData(bytes, replyHandler: { @Sendable [weak self] receipt in
            Task { @MainActor in
                guard let self, self.deadlines.removeValue(forKey: number) != nil else { return }
                if receipt == Data([0]) { self.fail("Das iPhone hat Live beendet. Öffne Lumi dort und starte erneut."); return }
                guard self.route == .local else {
                    if receipt != Data([1]) { self.fail("Bitte aktualisiere Lumi auf beiden Geräten.") }
                    return
                }
                do {
                    if let response = try LocalLiveReply.unpack(receipt, id: self.id, sequence: number,
                                                                request: event, turn: turn) {
                        if response.event == .partial {
                            guard number > self.latestPartial else { return }
                            self.latestPartial = number
                        }
                        self.localReply(response)
                    }
                } catch { self.fail(error.localizedDescription) }
            }
        }, errorHandler: { @Sendable [weak self] error in
            let code = (error as NSError).code
            Task { @MainActor in
                guard let self, self.deadlines.removeValue(forKey: number) != nil else { return }
                self.errorCode = code
                let step = switch event {
                case .local, .interpret, .openAI: "Start"
                case .input: "Übertragung"
                case .commit: "Erkennung"
                default: "Verbindung"
                }
                self.fail("\(step) mit iPhone fehlgeschlagen (WC \(code)). Öffne Lumi auf beiden Geräten.")
            }
        })
    }

    private func fail(_ message: String) {
        guard !failed else { return }
        failed = true
        deadlines.removeAll()
        onFailure(message)
    }
}
#endif
