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
    private var tickets: [Int: ContinuousClock.Instant] = [:]
    private var failed = false
    private let onFailure: @MainActor (String) -> Void

    init(id: UUID, route: LiveRoute, failure: @escaping @MainActor (String) -> Void) {
        self.id = id
        self.route = route
        inbound = LiveSequence(id)
        self.onFailure = failure
    }

    var healthy: Bool {
        guard !failed, WCSession.default.activationState == .activated,
              WCSession.default.isReachable else { return false }
        if let oldest = tickets.values.min(), oldest.duration(to: .now) > .seconds(4) { return false }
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
              payload: Data? = nil, milliseconds: Int = 0, pair: BilingualTranscript? = nil) {
        guard !failed else { return }
        var packet = LivePacket(id, event, turn: turn, text: text,
                                payload: payload, milliseconds: milliseconds, pair: pair)
        let number = sent
        packet.sequence = number
        guard packet.valid, route.allows(packet), let bytes = try? Wire.pack(packet) else {
            fail("Die Geräte verwenden unterschiedliche Versionen. Bitte aktualisiere Lumi.")
            return
        }
        guard healthy, tickets.count < 24 else {
            fail("Die Verbindung stockt. Halte die Geräte nah beieinander und starte erneut.")
            return
        }
        sent += 1
        tickets[number] = .now
        WCSession.default.sendMessageData(bytes, replyHandler: { @Sendable [weak self] receipt in
            Task { @MainActor in
                guard let self, self.tickets.removeValue(forKey: number) != nil else { return }
                if receipt == Data([0]) { self.fail("Die andere App hat Live beendet. Bitte starte erneut.") }
                else if receipt != Data([1]) { self.fail("Bitte aktualisiere Lumi auf beiden Geräten.") }
            }
        }, errorHandler: { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.fail("Verbindung unterbrochen. Bitte öffne Lumi auf beiden Geräten.")
            }
        })
    }

    private func fail(_ message: String) {
        guard !failed else { return }
        failed = true
        tickets.removeAll()
        onFailure(message)
    }
}
#endif
