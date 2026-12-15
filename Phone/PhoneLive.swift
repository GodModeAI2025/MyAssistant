import Foundation
import Observation

/// Owns one foreground watch session. The local recognizer and remote socket
/// are mutually exclusive, including on reconnect or access revocation.
@Observable @MainActor
final class PhoneLive {
    private(set) var route: LiveRoute?
    @ObservationIgnored private var current: UUID?
    @ObservationIgnored private var channel: LiveChannel?
    @ObservationIgnored private var recognition: LiveUtterance?
    @ObservationIgnored private var locale: String?
    @ObservationIgnored private var interpreting = false
    @ObservationIgnored private var remote: RealtimeConnection?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var lastPacket = ContinuousClock.now
    @ObservationIgnored private var ignored: UUID?
    @ObservationIgnored private var recent = [UUID]()

    /// A reachable companion process may have restarted while the watch is
    /// still sending. A heartbeat must acknowledge a live session, not a PID.
    func accepts(_ packet: LivePacket) -> Bool {
        if packet.event == .local || packet.event == .interpret || packet.event == .openAI {
            return packet.sequence == 0 && current != packet.liveID && !recent.contains(packet.liveID)
        }
        return packet.liveID == current && channel != nil
    }

    func receive(_ packet: LivePacket, enabled: Bool, allowOpenAI: Bool, device: OnDevice) {
        guard !packet.addressedToWatch, packet.valid else { return }
        if packet.event == .local || packet.event == .interpret || packet.event == .openAI {
            guard packet.sequence == 0, current != packet.liveID, !recent.contains(packet.liveID) else { return }
            close()
            let id = packet.liveID
            let mode: LiveRoute = packet.event == .openAI ? .openAI : .local
            current = id
            let link = LiveChannel(id: id, route: mode) { [weak self] _ in
                if self?.current == id { self?.close() }
            }
            channel = link
            guard link.take(packet) else { close(); return }
            guard enabled else { close("Schalte in Lumi die Watch-Verbindung ein."); return }
            route = mode
            startDeadline(id)
            switch mode {
            case .local:
                device.refresh()
                locale = packet.text
                interpreting = packet.event == .interpret
                let needed = interpreting ? ["de-DE", packet.text] : [packet.text]
                guard needed.allSatisfy(device.speechLanguages.map(\.rawValue).contains) else {
                    close("Prüfe die lokale Spracherkennung für \(packet.text) auf dem iPhone.")
                    return
                }
                link.post(.ready)
            case .openAI:
                guard allowOpenAI else { close("Gib OpenAI Live in Lumi auf dem iPhone frei."); return }
                let socket = RealtimeConnection(animal: packet.text, channel: link) { [weak self] message in
                    if self?.current == id { self?.close(message) }
                }
                remote = socket
                socket.connect()
            }
            return
        }
        guard let id = current, packet.liveID == id, let channel, channel.take(packet) else { return }
        guard enabled, route != .openAI || allowOpenAI else { close("Zugriff auf dem iPhone beendet."); return }
        lastPacket = .now
        if packet.event == .close { close(); return }
        if packet.event == .ping { return }
        do {
            if let remote {
                try remote.accept(packet)
                return
            }
            guard route == .local, let turn = packet.turn, ignored != turn else { return }
            switch packet.event {
            case .input:
                guard packet.text == locale, let payload = packet.payload else {
                    close("Sprachpaar geändert. Bitte starte erneut.")
                    return
                }
                if recognition?.turn != turn {
                    recognition?.cancel()
                    recognition = try LiveUtterance(turn: turn, language: packet.text, interpreting: interpreting) { [weak self] event, text, pair in
                        guard let self, self.current == id, self.recognition?.turn == turn else { return }
                        if event == .problem { self.close(text); return }
                        if event != .partial {
                            self.ignored = turn
                            self.recognition = nil
                        }
                        self.channel?.post(event, turn: turn, text: text, pair: pair)
                    }
                }
                try recognition?.append(payload)
            case .commit:
                if recognition?.turn == turn { recognition?.commit() }
            case .discard:
                if recognition?.turn == turn {
                    ignored = turn
                    recognition?.cancel()
                    recognition = nil
                }
            default: break
            }
        } catch let failure as LiveRecognition.EarlyFinal {
            close(failure.localizedDescription)
        } catch let failure as RelayFailure {
            close(failure.message)
        } catch {
            close("Die Live-Eingabe konnte nicht verarbeitet werden.")
        }
    }

    private func startDeadline(_ id: UUID) {
        lastPacket = .now
        let start = ContinuousClock.now
        expiry = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, self.current == id else { return }
                if let route = self.route, start.duration(to: .now) >= route.maximumDuration {
                    self.close(route.timeLimitMessage)
                    return
                }
                if self.channel?.healthy != true || self.lastPacket.duration(to: .now) > .seconds(9) {
                    self.close("Live-Verbindung unterbrochen.")
                    return
                }
            }
        }
    }

    func close(_ message: String? = nil) {
        if let current { recent = Array((recent + [current]).suffix(8)) }
        current = nil
        if let message { channel?.post(.problem, text: String(message.prefix(240))) }
        channel = nil
        expiry?.cancel()
        expiry = nil
        recognition?.cancel()
        recognition = nil
        remote?.close()
        remote = nil
        route = nil
        locale = nil
        interpreting = false
        ignored = nil
    }
}
