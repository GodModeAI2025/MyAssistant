import Foundation
#if os(watchOS)
import AVFAudio
#endif

/// The process has one route. Its owner is read and written only on the
/// serial device queue. A late activation cannot deactivate a successor.
private final class WatchRoute: @unchecked Sendable {
    static let shared = WatchRoute()
    private var owner: UUID?
    private enum Failure: Error { case unavailable }

    func open(_ token: UUID, category: AVAudioSession.Category, mode: AVAudioSession.Mode,
              options: AVAudioSession.CategoryOptions, request: DeviceStartup<Void>,
              complete: @escaping DeviceStartup<Void>.Completion) throws {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: options)
        guard !request.cancelled else { return }
        owner = token
        session.activate(options: []) { @Sendable success, error in
            if success { complete(.success(())) }
            else { complete(.failure(error ?? Failure.unavailable)) }
        }
    }

    func close(_ token: UUID, late: Bool = false) {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard owner == token || (late && owner == nil) else { return }
        owner = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Shared interruption policy. Only the live engine keeps a dual I/O session.
@MainActor
final class WatchTurnAudio {
    enum Stop: Sendable {
        case interrupted, routeLost, services
        var message: String {
            switch self {
            case .interrupted: "watchOS hat das Mikrofon unterbrochen. Beende einen aktiven Anruf und versuche es erneut."
            case .routeLost: "Das Audiogerät wurde getrennt. Prüfe die Verbindung und starte erneut."
            case .services: "watchOS hat die Audiodienste neu gestartet. Starte Live erneut."
            }
        }
    }

    private static weak var current: WatchTurnAudio?
    private var generation: UUID?
    private var observers: [NSObjectProtocol] = []
    private var activation: DeviceStartup<Void>?

    static func waitForForeground(_ visible: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<50 {
            guard !Task.isCancelled else { return false }
            if visible() { return true }
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return false }
        }
        return !Task.isCancelled && visible()
    }

    func begin(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode = .default,
        options: AVAudioSession.CategoryOptions = [],
        interrupted: @escaping @MainActor @Sendable (Stop) -> Void
    ) async throws {
        try Task.checkCancellation()
        end()
        Self.current?.end()
        Self.current = self
        let attempt = UUID()
        generation = attempt
        let request = DeviceStartup<Void>()
        activation = request
        do {
            try await request.run(timeout: .seconds(5), discard: {
                WatchRoute.shared.close(attempt, late: true)
            }) { complete in
                try WatchRoute.shared.open(attempt, category: category, mode: mode, options: options,
                                           request: request, complete: complete)
            }
            guard !Task.isCancelled, generation == attempt else { throw CancellationError() }
        } catch {
            if generation == attempt { end() }
            throw error
        }
        activation = nil
        for name in [
            AVAudioSession.interruptionNotification,
            AVAudioSession.routeChangeNotification,
            AVAudioSession.mediaServicesWereLostNotification,
            AVAudioSession.mediaServicesWereResetNotification
        ] {
            let token = NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: nil
            ) { @Sendable [weak self] note in
                let reason: Stop
                if note.name == AVAudioSession.interruptionNotification {
                    guard note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                        == AVAudioSession.InterruptionType.began.rawValue else { return }
                    reason = .interrupted
                } else if note.name == AVAudioSession.routeChangeNotification {
                    guard note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                        == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                    reason = .routeLost
                } else { reason = .services }
                Task { @MainActor in
                    guard self?.generation == attempt else { return }
                    interrupted(reason)
                }
            }
            observers.append(token)
        }
    }

    func end() {
        guard let attempt = generation else { return }
        generation = nil
        if Self.current === self { Self.current = nil }
        activation?.cancel()
        activation = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        DeviceLane.queue.async { WatchRoute.shared.close(attempt) }
    }
}
