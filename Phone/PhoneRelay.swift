import Foundation
import Observation
import WatchConnectivity

// WCSession supplies a one-use Objective-C callback with no actor annotation.
// Ownership is handed to the main actor once, never invoked on the delegate queue.
struct ResponseChannel: @unchecked Sendable {
    let send: (Data) -> Void
}

@MainActor @Observable
final class PhoneRelay: NSObject, WCSessionDelegate {
    private let device: OnDevice
    let live = PhoneLive()
    @ObservationIgnored private let voice = VoiceResponder()
    private(set) var voiceStyle: String?

    func setVoice(_ choice: String?) {
        guard live.route == nil, phoneSession == nil,
              choice.map({ VoiceProfile.styles.contains($0) }) ?? true else { return }
        let preferences = UserDefaults.standard
        preferences.set(choice, forKey: "speech.neural.style")
        preferences.set(choice == nil ? nil : VoiceProfile.revision, forKey: "speech.neural.terms")
        voiceStyle = choice
        voice.stop()
        if choice == nil { Task { await NeuralVoice.shared.purge() } }
        publishAvailability()
    }
    private(set) var liveAccess = false
    @ObservationIgnored private var accessRevision = 0
    private(set) var connected = false
    private(set) var busy = false
    private(set) var phoneSession: UUID?

    func reservePhone(_ id: UUID) -> Bool {
        guard !busy, live.route == nil, phoneSession == nil else { return false }
        phoneSession = id
        return true
    }

    func releasePhone(_ id: UUID) {
        if phoneSession == id { phoneSession = nil }
    }
    private(set) var watchModel = ""
    private(set) var modelMessage: String?
    private(set) var modelProgress: Progress?
    @ObservationIgnored private var sendingModel: WCSessionFileTransfer?
    @ObservationIgnored private var transferIssue: String?
    var modelReady: Bool { watchModel == ModelPackage.current.digest }
    @ObservationIgnored private var draftID: UUID?
    @ObservationIgnored private var draftResult: CheckedContinuation<Void, Error>?
    @ObservationIgnored private var draftTimeout: Task<Void, Never>?
    @ObservationIgnored private var current: UUID?
    @ObservationIgnored private var job: Task<Void, Never>?
    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "relay.enabled")
            if !enabled {
                stopLive(.disabled)
                cancel()
                finishDraft(.failure(CancellationError()))
                cancelModelTransfer()
            } else if live.route == nil {
                // Clear any status belonging to a previously disabled session.
                live.close()
            }
            publishAvailability()
        }
    }

    init(device: OnDevice) {
        self.device = device
        enabled = UserDefaults.standard.bool(forKey: "relay.enabled")
        voiceStyle = VoiceProfile.selected(style: UserDefaults.standard.string(forKey: "speech.neural.style"),
                                          accepted: UserDefaults.standard.string(forKey: "speech.neural.terms"))
        super.init()
        live.localSessionChanged = { [weak self] id in
            guard let self else { return }
            self.voice.stop()
            if id != nil, self.enabled, self.voiceStyle != nil { self.voice.prepare() }
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        refreshLiveAccess()
    }

    func refreshLiveAccess() {
        let revision = accessRevision
        Task { [weak self] in
            let allowed = await CloudService.voice.voiceEnabled()
            guard let self, self.accessRevision == revision else { return }
            self.setLiveAccess(allowed)
        }
    }

    func setLiveAccess(_ allowed: Bool) {
        accessRevision += 1
        liveAccess = allowed
        if !allowed, live.route == .openAI { live.close("OpenAI Live wurde auf dem iPhone ausgeschaltet.") }
        publishAvailability()
    }

    func stopLive(_ reason: LocalLiveStop.Reason) {
        guard live.route != nil else { live.close(); return }
        let id = live.localID
        live.close(reason.message)
        // Optional fast stop. When the reverse direction is unavailable the
        // next Watch message, including the idle heartbeat, is still rejected.
        guard let id, WCSession.default.activationState == .activated, WCSession.default.isReachable,
              let data = try? Wire.pack(LocalLiveStop(stoppedLocalID: id, reason: reason)) else { return }
        WCSession.default.sendMessageData(data, replyHandler: nil, errorHandler: nil)
    }

    private func refresh() {
        let session = WCSession.default
        connected = session.activationState == .activated && session.isWatchAppInstalled && session.isReachable
        // A Watch-initiated local request still has its reply path while
        // isReachable is temporarily false on this side of the connection.
        if !connected, live.route == .openAI { live.close() }
        if session.activationState == .activated {
            if !session.isPaired || !session.isWatchAppInstalled { live.close() }
            watchModel = session.receivedApplicationContext["watchModel"] as? String ?? ""
            if enabled, let data = session.receivedApplicationContext["voiceDiagnosis"] as? Data,
               let trace = VoiceTrace.fromWatch(data) {
                VoiceHistory.shared.ingest(trace)
            }
            if sendingModel == nil {
                sendingModel = session.outstandingFileTransfers.first {
                    $0.file.metadata?["watchModel"] as? String == ModelPackage.current.digest
                }
                modelProgress = sendingModel?.progress
            }
            if modelReady || watchModel == "unsupported" || !enabled {
                cancelModelTransfer()
            }
        }
        publishAvailability()
    }

    func publishAvailability() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let locales = enabled ? device.speechLanguages.map(\.rawValue) : []
        var state: [String: Any] = [
            "enabled": enabled, "speech": locales, "localChat": enabled && device.chatProblem == nil,
            "liveVersion": LiveProbe.version, "liveOpenAI": enabled && liveAccess,
            "neuralVoice": enabled ? voiceStyle ?? "" : ""
        ]
        if sendingModel != nil { state["installing"] = ModelPackage.current.digest }
        if let transferIssue { state["transferIssue"] = transferIssue }
        try? WCSession.default.updateApplicationContext(state)
    }

    /// Only the pinned, public model file can enter the background transfer queue.
    /// Questions, drafts and recordings always use interactive messages.
    @discardableResult
    func sendModel() -> String? {
        let issue = queueModel()
        modelMessage = issue
        return issue
    }

    private func queueModel() -> String? {
        guard enabled else { return "Aktiviere die Watch-Verbindung in Lumi auf dem iPhone." }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else {
            return "Installiere und öffne Lumi auf der gekoppelten Apple Watch."
        }
        guard watchModel != "unsupported" else { return "Diese Watch kann nur lokale Befehle verwenden." }
        guard !modelReady, sendingModel == nil else { return nil }
        #if targetEnvironment(simulator)
        return "Im Simulator auf der Watch „Über WLAN laden“ wählen. Dateiübertragungen erfordern echte Geräte."
        #else
        let package = ModelPackage.current
        guard let source = package.bundled else { return "Das Modell fehlt in der iPhone-App." }
        transferIssue = nil
        let transfer = session.transferFile(source, metadata: [
            "watchModel": package.digest, "transferID": UUID().uuidString
        ])
        sendingModel = transfer
        modelProgress = transfer.progress
        publishAvailability()
        return nil
        #endif
    }

    func cancelModelTransfer() {
        sendingModel?.cancel()
        sendingModel = nil
        modelProgress = nil
        modelMessage = nil
        transferIssue = nil
        publishAvailability()
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        guard let ticket = fileTransfer.file.metadata?["transferID"] as? String else { return }
        let failed = error != nil
        Task { @MainActor in
            guard sendingModel?.file.metadata?["transferID"] as? String == ticket else { return }
            sendingModel = nil
            modelProgress = nil
            transferIssue = failed ? "Übertragung fehlgeschlagen. Bitte erneut versuchen." : nil
            modelMessage = transferIssue ?? "Übertragen. Die Watch prüft die Datei."
            publishAvailability()
        }
    }

    private func cancel() {
        job?.cancel()
        job = nil
        current = nil
        busy = false
    }

    func sendDraft(_ text: String) async throws {
        guard enabled, connected, WCSession.default.isReachable else {
            throw RelayFailure("Aktiviere die Watch-Verbindung und öffne die Startseite von Lumi auf der Uhr.")
        }
        guard draftID == nil, !text.isEmpty, text.count <= 600 else {
            throw RelayFailure("Bitte eine einzelne kurze Frage eingeben.")
        }
        let id = UUID()
        let message = try Wire.pack(WatchDraft(id: id, text: text))
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { continuation in
                draftID = id
                draftResult = continuation
                draftTimeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(8)) } catch { return }
                    guard let self, self.draftID == id else { return }
                    self.finishDraft(.failure(RelayFailure("Keine Bestätigung. Sieh bitte auf der Watch nach.")))
                }
                // Reply and error callbacks arrive off the main actor.
                WCSession.default.sendMessageData(message) { @Sendable [weak self] data in
                    Task { @MainActor in
                        guard let self, self.draftID == id else { return }
                        guard let receipt = try? Wire.unpack(DraftReceipt.self, data), receipt.id == id, receipt.accepted else {
                            self.finishDraft(.failure(RelayFailure("Bitte auf der Watch zur Lumi-Startseite zurückkehren und erneut senden.")))
                            return
                        }
                        self.finishDraft(.success(()))
                    }
                } errorHandler: { @Sendable [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.draftID == id else { return }
                        self.finishDraft(.failure(RelayFailure("Die Watch ist gerade nicht erreichbar.")))
                    }
                }
            }
        } onCancel: { [weak self] in
            Task { @MainActor in
                guard let self, self.draftID == id else { return }
                self.finishDraft(.failure(CancellationError()))
            }
        }
    }

    private func finishDraft(_ outcome: Result<Void, Error>) {
        draftTimeout?.cancel()
        draftTimeout = nil
        let result = draftResult
        draftResult = nil
        draftID = nil
        result?.resume(with: outcome)
    }

    private func process(_ data: Data, reply: ResponseChannel) {
        if let request = try? Wire.unpack(VoiceRequest.self, data) {
            guard enabled, phoneSession == nil, request.allowed(session: live.localID, style: voiceStyle) else {
                reply.send(Data())
                return
            }
            voice.handle(request, reply: reply, diagnose: { [weak self, session = request.session] step in
                self?.live.noteVoice(step, session: session)
            }) { [weak self] in
                guard let self, self.enabled, self.phoneSession == nil else { return false }
                return request.allowed(session: self.live.localID, style: self.voiceStyle)
            }
            return
        }
        if let probe = try? Wire.unpack(LiveProbe.self, data) {
            guard probe.protocolVersion == LiveProbe.version else { reply.send(Data()); return }
            Task { @MainActor in
                if enabled { await device.refreshForProbe() }
                let snapshot = LiveReadiness(for: probe, enabled: enabled,
                                             locales: device.speechLanguages.map(\.rawValue),
                                             model: device.chatProblem == nil, openAI: liveAccess, neuralVoice: voiceStyle)
                reply.send((try? Wire.pack(snapshot)) ?? Data())
                publishAvailability()
            }
            return
        }
        if let setup = try? Wire.unpack(ModelInstallRequest.self, data) {
            let issue = setup.installModel == ModelPackage.current.digest
                ? sendModel() : "Bitte aktualisiere Lumi auf beiden Geräten."
            reply.send((try? Wire.pack(RelayReply(id: setup.id, problem: issue))) ?? Data())
            return
        }
        guard let request = try? Wire.unpack(RelayRequest.self, data), request.valid else {
            reply.send(Data())
            return
        }
        let id = request.id
        guard enabled else {
            let failure = RelayReply(id: id, problem: "Aktiviere die Watch-Verbindung in Lumi auf dem iPhone.")
            reply.send((try? Wire.pack(failure)) ?? Data())
            return
        }
        guard phoneSession == nil else {
            let failure = RelayReply(id: id, problem: "Beende zuerst das Gespräch auf dem iPhone.")
            reply.send((try? Wire.pack(failure)) ?? Data())
            return
        }
        cancel()
        busy = true
        current = id
        job = Task {
            var response = RelayReply(id: id)
            defer {
                if current == id {
                    current = nil
                    busy = false
                    job = nil
                }
                reply.send((try? Wire.pack(response)) ?? Data())
            }
            do {
                try Task.checkCancellation()
                if request.kind == .interpret {
                    let pair = try await device.interpret(request)
                    try Task.checkCancellation()
                    guard self.current == id, self.enabled else { throw CancellationError() }
                    response.pair = pair
                    return
                }
                let result = if request.cloud {
                    try await CloudService.answer(request)
                } else {
                    try await device.answer(request) { sentence in
                        guard self.current == id, self.enabled, !Task.isCancelled,
                              request.kind == .chat, WCSession.default.isReachable,
                              let packet = try? Wire.pack(RelayReply(id: id, text: sentence)) else { return }
                        // Best effort. The request's final reply always contains the entire text.
                        WCSession.default.sendMessageData(packet, replyHandler: nil, errorHandler: nil)
                    }
                }
                try Task.checkCancellation()
                let output = result.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !output.isEmpty, output.count <= 2400 else {
                    throw RelayFailure("Die Antwort war leer oder zu lang. Bitte kürzer fragen.")
                }
                response.text = output
            } catch is CancellationError {
                response.problem = "Vorgang beendet."
            } catch {
                response.problem = String(error.localizedDescription.prefix(240))
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data, replyHandler: @escaping (Data) -> Void) {
        let channel = ResponseChannel(send: replyHandler)
        if let packet = try? Wire.unpack(LivePacket.self, data) {
            guard packet.valid, !packet.addressedToWatch else { channel.send(Data()); return }
            DispatchQueue.main.async {
                self.live.receive(packet, enabled: self.enabled, allowOpenAI: self.liveAccess,
                                  device: self.device, phoneInUse: self.phoneSession != nil, reply: channel.send)
            }
            return
        }
        Task { @MainActor in process(data, reply: channel) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
        guard let stop = try? Wire.unpack(RelayCancel.self, data) else { return }
        Task { @MainActor in if current == stop.id { cancel() } }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in refresh() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in refresh() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in refresh() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        Task { @MainActor in refresh() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor in
            live.close()
            cancel()
            connected = false
            sendingModel = nil
            modelProgress = nil
            watchModel = ""
            modelMessage = nil
            transferIssue = nil
        }
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor in live.close(); cancel(); connected = false; WCSession.default.activate() }
    }
}
