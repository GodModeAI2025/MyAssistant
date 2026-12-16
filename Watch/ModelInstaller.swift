import Foundation
import Observation
import WatchConnectivity

/// Handles a one-time installation without holding the GGUF in RAM. The iPhone path uses
/// the signed companion's resources. The alternative network path requires an explicit tap.
@MainActor @Observable
final class ModelInstaller {
    private let package = ModelPackage.current
    private(set) var ready = WatchWeights.file != nil
    private(set) var checking = false
    private(set) var askingPhone = false
    private(set) var receiving = false
    private(set) var progress: Progress?
    private(set) var message: String?
    @ObservationIgnored private var request: UUID?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var download: URLSessionDownloadTask?
    @ObservationIgnored private var network: URLSession?
    @ObservationIgnored private var downloadID: UUID?
    @ObservationIgnored private var inVerification: URL?

    init() {
        // A background delivery can be suspended after the delegate moved the file.
        // On the next launch finish verification of any staged model.
        recover()
    }

    private func recover() {
        guard WatchWeights.supported, inVerification == nil else { return }
        let paths = (try? FileManager.default.contentsOfDirectory(at: package.folder,
            includingPropertiesForKeys: nil)) ?? []
        for path in paths where path.pathExtension == "incoming" {
            if ready { try? FileManager.default.removeItem(at: path) }
            else { received(path); return }
        }
    }

    func sync() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        ready = WatchWeights.file != nil
        let inbound = session.receivedApplicationContext
        receiving = !ready && inbound["installing"] as? String == package.digest
        if let failure = inbound["transferIssue"] as? String, !ready, !checking, download == nil {
            message = failure
        }
        let state = ready ? package.digest : (WatchWeights.supported ? "missing" : "unsupported")
        if session.applicationContext["watchModel"] as? String != state {
            var context = session.applicationContext
            context["watchModel"] = state
            try? session.updateApplicationContext(context)
        }
    }

    func askPhone() {
        guard WatchWeights.supported, !ready, !askingPhone, !checking, download == nil else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            message = "Öffne Lumi auf dem gekoppelten iPhone und aktiviere die Watch-Verbindung."
            return
        }
        let intent = ModelInstallRequest()
        guard let data = try? Wire.pack(intent) else { return }
        askingPhone = true
        request = intent.id
        message = nil
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            self?.acknowledge(intent.id, "Prüfe die Übertragung in Lumi auf dem iPhone.")
        }
        session.sendMessageData(data) { @Sendable [weak self] response in
            let reply = try? Wire.unpack(RelayReply.self, response)
            let reason = reply?.id == intent.id ? reply?.problem : "Bitte die Übertragung auf dem iPhone prüfen."
            Task { @MainActor in self?.acknowledge(intent.id, reason) }
        } errorHandler: { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.acknowledge(intent.id, "Das iPhone ist gerade nicht erreichbar.")
            }
        }
    }

    private func acknowledge(_ id: UUID, _ issue: String?) {
        guard request == id else { return }
        request = nil
        askingPhone = false
        watchdog?.cancel()
        watchdog = nil
        if !ready && !checking {
            message = issue ?? "Übertragung angefordert. Den Fortschritt siehst du auf dem iPhone."
        }
    }

    func downloadDirectly() {
        guard WatchWeights.supported, !ready, !checking, !askingPhone, download == nil else { return }
        let id = UUID()
        let package = self.package
        message = nil
        let config = URLSessionConfiguration.ephemeral
        config.allowsCellularAccess = false
        config.allowsExpensiveNetworkAccess = false
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 900
        let session = URLSession(configuration: config)
        network = session
        downloadID = id
        let task = session.downloadTask(with: package.source) { @Sendable [weak self] temporary, response, error in
            let staged: URL?
            if error == nil, let temporary, let http = response as? HTTPURLResponse,
               http.statusCode == 200, http.url?.scheme == "https" {
                staged = try? package.take(temporary, in: package.folder)
            } else {
                staged = nil
            }
            Task { @MainActor in
                guard let self, self.downloadID == id else {
                    if let staged { try? FileManager.default.removeItem(at: staged) }
                    return
                }
                self.finishNetwork()
                if let staged { self.received(staged) }
                else { self.message = "Download fehlgeschlagen. Prüfe WLAN und freien Speicher oder nutze das iPhone." }
            }
        }
        download = task
        progress = task.progress
        task.resume()
    }

    private func finishNetwork() {
        network?.finishTasksAndInvalidate()
        network = nil
        downloadID = nil
        download = nil
        progress = nil
    }

    func cancelDownload() {
        download?.cancel()
        finishNetwork()
        message = nil
    }

    func deliveryFailed() {
        if !ready && !checking { message = "Übertragung unvollständig. Prüfe den freien Speicher und versuche es erneut." }
    }

    func received(_ staging: URL) {
        guard WatchWeights.supported, !ready else {
            try? FileManager.default.removeItem(at: staging)
            return
        }
        guard inVerification == nil else { return } // recover() consumes further arrivals.
        inVerification = staging
        checking = true
        message = nil
        let package = self.package
        let job = Task.detached(priority: .utility) {
            try package.install(staging, in: package.folder)
        }
        Task { [weak self] in
            let result = await job.result
            guard let self else { return }
            self.checking = false
            self.inVerification = nil
            switch result {
            case .success:
                self.cancelDownload()
                self.ready = true
                self.receiving = false
            case .failure(let failure):
                self.message = (failure as? RelayFailure)?.message ?? "Installation fehlgeschlagen. Prüfe den freien Speicher."
            }
            self.sync()
            self.recover()
        }
    }
}
