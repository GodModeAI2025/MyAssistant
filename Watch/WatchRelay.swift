import Foundation
import Observation
import WatchConnectivity

private struct DraftChannel: @unchecked Sendable {
    let send: (Data) -> Void
}

/// Interactive delivery only. A contribution must never be queued for later transfer.
@MainActor @Observable
final class WatchRelay: NSObject, WCSessionDelegate {
    let installer = ModelInstaller()
    @ObservationIgnored weak var studio: Studio?
    private(set) var connected = false
    private(set) var installed = false
    private(set) var allowed: Bool?
    private(set) var phoneModelReady: Bool?
    private(set) var supportsLive = false
    private(set) var openAIEnabled = false
    private(set) var voiceStyle: String?
    private(set) var probeMessage: String?
    private(set) var probeConfirmed = false
    private(set) var probing = false
    @ObservationIgnored private var probeID: UUID?
    @ObservationIgnored private var probeTimeout: Task<Void, Never>?
    @ObservationIgnored private var probeChannel: LiveChannel?
    @ObservationIgnored private var directStatus: LiveReadiness?
    @ObservationIgnored var receiveLive: (@MainActor (LivePacket) -> Bool)?
    var availability: PhoneAvailability {
        PhoneAvailability(connected: connected, allowed: allowed, modelReady: phoneModelReady)
    }
    private(set) var speechLocales: [String]?
    @ObservationIgnored private var pending: (id: UUID, result: CheckedContinuation<RelayReply, Error>)?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var onPreview: (@MainActor (String) -> Void)?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    // A microphone tap only needs the current connection. Keep model file
    // checks and context writes out of the recording start path.
    func update(syncInstaller: Bool = true) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            connected = false
            directStatus = nil
            return
        }
        installed = WCSession.default.isCompanionAppInstalled
        connected = installed && WCSession.default.isReachable
        if !connected { directStatus = nil }
        let status = WCSession.default.receivedApplicationContext
        let fresh = directStatus?.enabled ?? (status["enabled"] as? Bool)
        if !connected || fresh != allowed { probeMessage = nil; probeConfirmed = false }
        allowed = fresh
        phoneModelReady = directStatus?.model ?? (status["localChat"] as? Bool)
        supportsLive = (directStatus?.protocolVersion ?? (status["liveVersion"] as? Int)) == LiveProbe.version
        openAIEnabled = directStatus?.openAI ?? (status["liveOpenAI"] as? Bool == true)
        let reported = directStatus == nil ? status["neuralVoice"] as? String : directStatus?.neuralVoice
        voiceStyle = fresh == true && supportsLive ? reported.flatMap { VoiceProfile.styles.contains($0) ? $0 : nil } : nil
        let languages = directStatus?.locales ?? (status["speech"] as? [String])
        speechLocales = languages.map { locales in
            LivePacket.languages.filter { OfflineLocale.best(for: $0, installed: locales) != nil }
        }
        if syncInstaller { installer.sync() }
    }

    // Only the latest technical snapshot survives a lost connection. No audio
    // or live message is ever queued for later delivery.
    func publishDiagnosis(_ trace: VoiceTrace) {
        guard allowed == true, WCSession.isSupported(),
              WCSession.default.activationState == .activated,
              let data = try? Wire.pack(trace), data.count <= 8192 else { return }
        let session = WCSession.default
        var context = session.applicationContext
        context["voiceDiagnosis"] = data
        try? session.updateApplicationContext(context)
    }

    func checkConnection(statusOnly: Bool = false) {
        guard !probing else { return }
        probeConfirmed = false
        update()
        guard connected else {
            probeMessage = "Öffne Lumi auf deinem iPhone und prüfe erneut."
            return
        }
        let probe = LiveProbe()
        guard let data = try? Wire.pack(probe) else { return }
        probeID = probe.checkID
        probing = true
        probeMessage = nil
        probeTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            self?.finishProbe(probe, message: "Keine Bestätigung. Öffne Lumi auf beiden Geräten.")
        }
        let sent = ContinuousClock.now
        WCSession.default.sendMessageData(data) { @Sendable [weak self] data in
            let elapsed = sent.duration(to: .now).components
            let ms = max(1, Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000))
            Task { @MainActor in
                guard let self, self.probeID == probe.checkID else { return }
                guard let status = try? Wire.unpack(LiveReadiness.self, data), status.answers(probe) else {
                    self.finishProbe(probe, message: "Aktualisiere Lumi auf beiden Geräten.")
                    return
                }
                self.directStatus = status
                self.update()
                guard self.connected else {
                    self.finishProbe(probe, message: "iPhone nicht mehr erreichbar.")
                    return
                }
                // Opening the translator needs only the current inventory.
                // Keep the full round-trip test under "Verbindung prüfen".
                if statusOnly {
                    self.finishProbe(probe, message: nil)
                    return
                }
                let pipe = LiveChannel(id: probe.checkID, route: .local, localReply: { [weak self] response in
                    guard let self, self.probeID == probe.checkID else { return }
                    self.probeConfirmed = response.event == .ready
                    let message = self.probeConfirmed
                        ? "iPhone erreicht · \(ms) ms\nLive-Rückweg bestätigt" + (status.enabled ? "" : " · Freigabe aus")
                        : "iPhone erreicht. Live konnte nicht bestätigt werden."
                    self.finishProbe(probe, message: message)
                }) { [weak self] problem in
                    self?.finishProbe(probe, message: "Live-Rückweg · " + problem)
                }
                self.probeChannel = pipe
                pipe.post(.check)
            }
        } errorHandler: { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.finishProbe(probe, message: "Prüfung fehlgeschlagen. Öffne Lumi auf dem iPhone.")
            }
        }
    }

    private func finishProbe(_ probe: LiveProbe, message: String?) {
        guard probeID == probe.checkID else { return }
        probeTimeout?.cancel()
        probeTimeout = nil
        probeID = nil
        probeChannel = nil
        probing = false
        probeMessage = message
    }

    func recordingProblem(language: String) -> String? {
        if !connected { return "Öffne Lumi auf deinem iPhone. Lokale Befehle gehen auch per Text." }
        if !availability.maySend { return "Aktiviere die Watch-Verbindung in Lumi auf deinem iPhone." }
        if let speechLocales, !speechLocales.contains(language) {
            let name = switch language {
            case "de-DE": "Deutsch"
            case "en-GB": "Englisch"
            case "es-ES": "Spanisch"
            default: language
            }
            return "Prüfe unter „Lumi Live“ auf dem iPhone die Spracherkennung für \(name)."
        }
        return nil
    }

    func ask(_ request: RelayRequest, firstSentence: (@MainActor (String) -> Void)? = nil) async throws -> String {
        let reply = try await exchange(request, firstSentence: firstSentence)
        guard reply.pair == nil, !reply.text.isEmpty else { throw RelayFailure("Die Antwort war unvollständig.") }
        return reply.text
    }

    func interpret(_ audio: Data, other: String) async throws -> BilingualTranscript {
        let reply = try await exchange(RelayRequest(kind: .interpret, audio: audio, target: other))
        guard let pair = reply.pair, pair.valid, pair.otherLocale == other, reply.text.isEmpty else {
            throw RelayFailure("Das Sprachpaar stimmt nicht überein. Aktualisiere Lumi auf beiden Geräten.")
        }
        return pair
    }

    private func exchange(_ request: RelayRequest, firstSentence: (@MainActor (String) -> Void)? = nil) async throws -> RelayReply {
        try Task.checkCancellation()
        update()
        guard connected else {
            throw RelayFailure("Öffne Lumi auf dem gekoppelten iPhone. Lokale Befehle gehen auch per Text.")
        }
        guard availability.maySend else {
            throw RelayFailure("Aktiviere die Watch-Verbindung in Lumi auf dem iPhone.")
        }
        guard request.valid else { throw RelayFailure("Bitte einen kürzeren Beitrag versuchen.") }
        let data = try Wire.pack(request)
        cancel()
        let id = request.id
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending = (id, continuation)
                onPreview = request.kind == .chat && !request.cloud ? firstSentence : nil
                deadline = Task { [weak self] in
                    let timeout = request.kind == .chat ? 45 : request.kind == .interpret ? 35 : 25
                    do { try await Task.sleep(for: .seconds(timeout)) } catch { return }
                    self?.cancel(id, error: RelayFailure("Das iPhone braucht zu lange. Bitte erneut versuchen."))
                }
                // WatchConnectivity calls both handlers on its own operation queue.
                // A closure that inherits MainActor would trap before it can enqueue the Task.
                WCSession.default.sendMessageData(data) { @Sendable [weak self] response in
                    Task { @MainActor in
                        guard let reply = try? Wire.unpack(RelayReply.self, response), reply.id == id else {
                            self?.resolve(id, .failure(RelayFailure("Die Antwort war unvollständig.")))
                            return
                        }
                        if let reason = reply.problem {
                            self?.resolve(id, .failure(RelayFailure(reason)))
                        } else {
                            self?.resolve(id, .success(reply))
                        }
                    }
                } errorHandler: { @Sendable [weak self] _ in
                    Task { @MainActor in
                        self?.resolve(id, .failure(RelayFailure("Verbindung unterbrochen. Öffne Lumi auf dem iPhone.")))
                    }
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.cancel(id) }
        }
    }

    private func resolve(_ id: UUID, _ result: Result<RelayReply, Error>) {
        guard let current = pending, current.id == id else { return }
        deadline?.cancel()
        deadline = nil
        pending = nil
        onPreview = nil
        current.result.resume(with: result)
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
        if let stop = try? Wire.unpack(LocalLiveStop.self, data) {
            Task { @MainActor in studio?.call.stopFromPhone(stop) }
            return
        }
        guard let part = try? Wire.unpack(RelayReply.self, data), part.problem == nil,
              !part.text.isEmpty, part.text.count <= 600 else { return }
        Task { @MainActor in
            guard pending?.id == part.id else { return }
            let callback = onPreview
            onPreview = nil
            callback?(part.text)
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let package = ModelPackage.current
        guard WatchWeights.supported, file.metadata?["watchModel"] as? String == package.digest else { return }
        do {
            // Apple deletes the original as soon as the delegate returns.
            let staging = try package.take(file.fileURL, in: package.folder)
            Task { @MainActor in installer.received(staging) }
        } catch {
            Task { @MainActor in installer.deliveryFailed() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data,
                             replyHandler: @escaping (Data) -> Void) {
        if let packet = try? Wire.unpack(LivePacket.self, data) {
            guard packet.valid, packet.addressedToWatch else { replyHandler(Data()); return }
            let channel = DraftChannel(send: replyHandler)
            DispatchQueue.main.async {
                let accepted = self.receiveLive?(packet) == true
                channel.send(Data([accepted ? 1 : 0]))
            }
            return
        }
        guard let draft = try? Wire.unpack(WatchDraft.self, data) else { replyHandler(Data()); return }
        let channel = DraftChannel(send: replyHandler)
        Task { @MainActor in
            let accepted = allowed == true && studio?.receive(draft) == true
            let receipt = DraftReceipt(id: draft.id, accepted: accepted)
            channel.send((try? Wire.pack(receipt)) ?? Data())
        }
    }

    func cancel(_ id: UUID? = nil, error: Error = CancellationError()) {
        guard let current = pending, id == nil || id == current.id else { return }
        resolve(current.id, .failure(error))
        if WCSession.default.isReachable, let data = try? Wire.pack(RelayCancel(id: current.id)) {
            WCSession.default.sendMessageData(data, replyHandler: nil, errorHandler: nil)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in update() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in update() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in directStatus = nil; update() }
    }

    nonisolated func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        Task { @MainActor in update() }
    }
}
