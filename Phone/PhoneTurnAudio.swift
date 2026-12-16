import AVFoundation
import Foundation

/// A session belongs to the whole process. Serialise activation off the main
/// thread. A late cleanup can release only the session it originally acquired.
private final class PhoneAudioRoute: @unchecked Sendable {
    static let shared = PhoneAudioRoute()
    private var owner: UUID?

    func open(_ id: UUID, category: AVAudioSession.Category, mode: AVAudioSession.Mode,
              request: DeviceStartup<Void>) throws {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard !request.cancelled else { throw CancellationError() }
        if let owner { close(owner) }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: [.allowBluetoothHFP])
        guard !request.cancelled else { throw CancellationError() }
        try session.setActive(true)
        owner = id
        // Honor wired and Bluetooth outputs. Only switch a built-in receiver
        // to the speaker. This temporary override clears on route changes.
        if session.currentRoute.outputs.map(\.portType) == [.builtInReceiver] {
            do { try session.overrideOutputAudioPort(.speaker) }
            catch { close(id); throw error }
        }
        if request.cancelled {
            close(id)
            throw CancellationError()
        }
    }

    func close(_ id: UUID) {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard owner == id else { return }
        owner = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

@MainActor
final class PhoneTurnAudio {
    enum Stop: Sendable {
        case interrupted, routeLost, services
        var message: String {
            switch self {
            case .interrupted: "Das iPhone hat das Gespräch unterbrochen. Starte es erneut, sobald das Mikrofon frei ist."
            case .routeLost: "Das Audiogerät wurde getrennt. Prüfe die Verbindung und starte erneut."
            case .services: "Die Audiodienste wurden neu gestartet. Bitte starte das Gespräch erneut."
            }
        }
    }

    private var current: UUID?
    private var opening: DeviceStartup<Void>?
    private var observers: [NSObjectProtocol] = []

    func begin(_ category: AVAudioSession.Category, mode: AVAudioSession.Mode = .default,
               interrupted: @escaping @MainActor @Sendable (Stop) -> Void) async throws {
        end()
        let id = UUID()
        current = id
        let request = DeviceStartup<Void>()
        opening = request
        do {
            try await request.run(timeout: .seconds(5)) { done in
                try PhoneAudioRoute.shared.open(id, category: category, mode: mode, request: request)
                done(.success(()))
            }
            guard !Task.isCancelled, current == id else { throw CancellationError() }
        } catch {
            if current == id { end() }
            throw error
        }
        opening = nil
        let names = [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereLostNotification, AVAudioSession.mediaServicesWereResetNotification]
        for name in names {
            let observer = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
                @Sendable [weak self] notification in
                let reason: Stop
                switch notification.name {
                case AVAudioSession.interruptionNotification:
                    guard notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
                            AVAudioSession.InterruptionType.began.rawValue else { return }
                    reason = .interrupted
                case AVAudioSession.routeChangeNotification:
                    guard notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ==
                            AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                    reason = .routeLost
                default: reason = .services
                }
                Task { @MainActor in
                    guard self?.current == id else { return }
                    interrupted(reason)
                }
            }
            observers.append(observer)
        }
    }

    func end() {
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
        guard let id = current else { return }
        current = nil
        opening?.cancel()
        opening = nil
        // FIFO with LiveGraph.close(), even after timeout or immediate restart.
        DeviceLane.queue.async { PhoneAudioRoute.shared.close(id) }
    }
}
