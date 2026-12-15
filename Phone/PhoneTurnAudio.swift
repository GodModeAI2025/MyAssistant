import AVFoundation
import Foundation

/// A session belongs to the whole process. Serialise activation off the main
/// thread. A late cleanup can release only the session it originally acquired.
private actor PhoneAudioRoute {
    static let shared = PhoneAudioRoute()
    private var owner: UUID?

    func open(_ id: UUID, category: AVAudioSession.Category, mode: AVAudioSession.Mode) throws {
        try Task.checkCancellation()
        if let owner { close(owner) }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: [.allowBluetoothHFP])
        try session.setActive(true)
        owner = id
        // Honor wired and Bluetooth outputs. Only switch a built-in receiver
        // to the speaker. This temporary override clears on route changes.
        if session.currentRoute.outputs.map(\.portType) == [.builtInReceiver] {
            do { try session.overrideOutputAudioPort(.speaker) }
            catch { close(id); throw error }
        }
        if Task.isCancelled {
            close(id)
            throw CancellationError()
        }
    }

    func close(_ id: UUID) {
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
    private var observers: [NSObjectProtocol] = []

    func begin(_ category: AVAudioSession.Category, mode: AVAudioSession.Mode = .default,
               interrupted: @escaping @MainActor @Sendable (Stop) -> Void) async throws {
        end()
        let id = UUID()
        current = id
        try await PhoneAudioRoute.shared.open(id, category: category, mode: mode)
        guard !Task.isCancelled, current == id else {
            await PhoneAudioRoute.shared.close(id)
            throw CancellationError()
        }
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
        Task { await PhoneAudioRoute.shared.close(id) }
    }
}
