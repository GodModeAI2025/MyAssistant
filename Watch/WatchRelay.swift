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
    var availability: PhoneAvailability {
        PhoneAvailability(connected: connected, allowed: allowed, modelReady: phoneModelReady)
    }
    private(set) var speechLocales: [String]?
    @ObservationIgnored private var pending: (id: UUID, result: CheckedContinuation<String, Error>)?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private var onPreview: (@MainActor (String) -> Void)?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func update() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            connected = false
            return
        }
        installed = WCSession.default.isCompanionAppInstalled
        connected = installed && WCSession.default.isReachable
        let status = WCSession.default.receivedApplicationContext
        allowed = status["enabled"] as? Bool
        phoneModelReady = status["localChat"] as? Bool
        speechLocales = status["speech"] as? [String]
        installer.sync()
    }

    func recordingProblem(language: String) -> String? {
        if !connected { return "Öffne Lumi auf deinem iPhone. Lokale Befehle gehen auch per Text." }
        if !availability.maySend { return "Aktiviere die Watch-Verbindung in Lumi auf deinem iPhone." }
        if let speechLocales, !speechLocales.contains(language) {
            return "Prüfe die lokale Spracherkennung für \(language) in Lumi auf dem iPhone."
        }
        return nil
    }

    func ask(_ request: RelayRequest, firstSentence: (@MainActor (String) -> Void)? = nil) async throws -> String {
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
                    let timeout = request.kind == .chat ? 45 : 25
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
                            self?.resolve(id, .success(reply.text))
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

    private func resolve(_ id: UUID, _ result: Result<String, Error>) {
        guard let current = pending, current.id == id else { return }
        deadline?.cancel()
        deadline = nil
        pending = nil
        onPreview = nil
        current.result.resume(with: result)
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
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
        Task { @MainActor in update() }
    }

    nonisolated func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        Task { @MainActor in update() }
    }
}
