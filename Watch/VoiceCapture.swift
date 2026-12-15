import AVFoundation
import Foundation

@MainActor
final class VoiceCapture {
    private(set) var detectionDelay: Int?
    private var silenceLimit = 0.68
    private let audio = WatchTurnAudio()
    private(set) var awaitingPermission = false
    private var startup: Task<Void, Never>?
    private var turn: UUID?
    private var recorder: AVAudioRecorder?
    private var delegate: RecordingEvents?
    private var file: URL?
    private var metering: Task<Void, Never>?
    private var activity = VoiceActivity()
    private var levelHandler: (@MainActor (Double) -> Void)?
    private var completion: (@MainActor (Result<Data, Error>) -> Void)?

    isolated deinit { cancel() }

    func start(
        canRecord: @escaping @MainActor () -> Bool,
        onLevel: @escaping @MainActor (Double) -> Void,
        onEnd: @escaping @MainActor (Result<Data, Error>) -> Void
    ) {
        cancel()
        let id = UUID()
        detectionDelay = nil
        let preference = UserDefaults.standard.integer(forKey: "speech.pause")
        silenceLimit = preference == -1 ? 0.48 : preference == 1 ? 1.10 : 0.68
        turn = id
        levelHandler = onLevel
        completion = onEnd
        activity = VoiceActivity()
        awaitingPermission = true
        startup = Task { @MainActor [weak self] in
            guard self?.turn == id else { return }
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard let self, self.turn == id, !Task.isCancelled else { return }
            guard allowed else {
                self.complete(.failure(CaptureError.permission))
                return
            }
            // Permission dialogs can make the Watch scene inactive. Never open
            // the recorder until the same screen is actually in front again.
            guard await WatchTurnAudio.waitForForeground(canRecord), self.turn == id else {
                if self.turn == id { self.complete(.failure(CaptureError.notReady)) }
                return
            }
            self.awaitingPermission = false
            await self.begin(id, canRecord: canRecord)
        }
    }

    func finish() {
        guard turn != nil else { return }
        guard let recorder else {
            complete(.failure(CaptureError.notReady))
            return
        }
        // stop() closes the container. Keep all audio from the very first frame.
        recorder.delegate = nil
        recorder.stop()
        readRecording()
    }

    func cancel() {
        turn = nil
        startup?.cancel()
        startup = nil
        awaitingPermission = false
        completion = nil
        levelHandler = nil
        metering?.cancel()
        metering = nil
        recorder?.delegate = nil
        if recorder?.isRecording == true { recorder?.stop() }
        recorder = nil
        delegate = nil
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
        audio.end()
    }

    private func begin(_ id: UUID, canRecord: @MainActor () -> Bool) async {
        do {
            try await audio.begin(.record) { [weak self] _ in
                guard let self, self.turn == id else { return }
                self.complete(.failure(CaptureError.interrupted))
            }
            guard turn == id, !Task.isCancelled else { return }
            guard canRecord() else { complete(.failure(CaptureError.notReady)); return }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(id.uuidString).appendingPathExtension("m4a")
            file = url
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 24_000
            ])
            self.recorder = recorder
            let events = RecordingEvents { [weak self] success in
                guard let self, self.turn == id else { return }
                if success {
                    self.readRecording()
                } else {
                    self.complete(.failure(CaptureError.encoding))
                }
            }
            delegate = events
            recorder.delegate = events
            recorder.isMeteringEnabled = true
            guard recorder.record(forDuration: 13), recorder.isRecording else {
                complete(.failure(CaptureError.unavailable))
                return
            }
            metering = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(40)) } catch { return }
                    guard let self, self.turn == id else { return }
                    self.sample()
                }
            }
            levelHandler?(0)
        } catch {
            if turn == id { complete(.failure(CaptureError.unavailable)) }
        }
    }

    private func sample() {
        guard let recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        let power = Double(recorder.averagePower(forChannel: 0))
        let time = recorder.currentTime
        activity.observe(power, at: time)
        if activity.heardSpeech && time - activity.lastVoice >= silenceLimit {
            detectionDelay = Int(((time - activity.lastVoice) * 1_000).rounded())
            finish()
        } else if !activity.heardSpeech && time >= 5.5 {
            complete(.failure(CaptureError.silence))
        } else {
            levelHandler?(min(1, max(0, (power + 55) / 45)))
        }
    }

    private func readRecording() {
        guard activity.heardSpeech else {
            complete(.failure(CaptureError.silence))
            return
        }
        guard let file, let bytes = try? Data(contentsOf: file), !bytes.isEmpty else {
            complete(.failure(CaptureError.encoding))
            return
        }
        guard bytes.count <= 52_000 else {
            complete(.failure(CaptureError.tooLarge))
            return
        }
        complete(.success(bytes))
    }

    private func complete(_ result: Result<Data, Error>) {
        let handler = completion
        cancel()
        handler?(result)
    }
}

private struct VoiceActivity {
    private(set) var heardSpeech = false
    private(set) var lastVoice: TimeInterval = 0
    private var floor = -58.0
    private var consecutive = 0

    mutating func observe(_ power: Double, at time: TimeInterval) {
        // A short onset rejects isolated taps. A lower release threshold keeps
        // quiet word endings, and detection never trims the recording.
        let threshold = min(-30, max(-48, floor + 11))
        if power >= threshold - (heardSpeech ? 5 : 0) {
            consecutive += 1
            if consecutive >= 3 { heardSpeech = true }
            if heardSpeech { lastVoice = time }
        } else {
            consecutive = 0
            floor += (max(-75, power) - floor) * 0.12
        }
    }
}

@MainActor
private final class RecordingEvents: NSObject, AVAudioRecorderDelegate {
    private let done: @MainActor (Bool) -> Void

    init(_ done: @escaping @MainActor (Bool) -> Void) {
        self.done = done
        super.init()
    }

    nonisolated func audioRecorderDidFinishRecording(
        _ recorder: AVAudioRecorder, successfully flag: Bool
    ) {
        Task { @MainActor [weak self] in self?.done(flag) }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(
        _ recorder: AVAudioRecorder, error: Error?
    ) {
        Task { @MainActor [weak self] in self?.done(false) }
    }
}

private enum CaptureError: LocalizedError {
    case permission, notReady, unavailable, interrupted, silence, encoding, tooLarge

    var errorDescription: String? {
        switch self {
        case .permission: "Bitte erlaube Lumi den Mikrofonzugriff in den Einstellungen."
        case .notReady: "Das Mikrofon war noch nicht bereit. Bitte versuche es erneut."
        case .unavailable: "Das Mikrofon ist gerade nicht verfügbar."
        case .interrupted: "Die Aufnahme wurde unterbrochen. Bitte sprich noch einmal."
        case .silence: "Ich habe nichts gehört. Bitte sprich noch einmal."
        case .encoding: "Die Aufnahme konnte nicht gespeichert werden."
        case .tooLarge: "Die Aufnahme ist zu groß. Bitte fasse dich etwas kürzer."
        }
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

    private var generation = UUID()
    private var observers: [NSObjectProtocol] = []
    // The session belongs to the whole process. Serialise asynchronous
    // activation so a late callback cannot deactivate the next conversation.
    private static var pending: (token: UUID, job: Task<Void, Error>)?
    private static var owner: UUID?

    static func waitForForeground(_ visible: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<50 {
            guard !Task.isCancelled else { return false }
            if visible() { return true }
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return false }
        }
        return !Task.isCancelled && visible()
    }

    private static func deactivate(_ token: UUID) {
        guard owner == token else { return }
        owner = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func begin(
        _ category: AVAudioSession.Category,
        mode: AVAudioSession.Mode = .default,
        options: AVAudioSession.CategoryOptions = [],
        interrupted: @escaping @MainActor @Sendable (Stop) -> Void
    ) async throws {
        try Task.checkCancellation()
        end()
        let attempt = generation
        let prior = Self.pending?.job
        let job = Task { @MainActor in
            if let prior { _ = await prior.result }
            try Task.checkCancellation()
            guard Self.pending?.token == attempt else { throw CancellationError() }
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(category, mode: mode, options: options)
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                session.activate(options: []) { @Sendable success, error in
                    if success { done.resume() }
                    else { done.resume(throwing: error ?? CaptureError.unavailable) }
                }
            }
            Self.owner = attempt
            guard !Task.isCancelled, Self.pending?.token == attempt else {
                Self.deactivate(attempt)
                throw CancellationError()
            }
        }
        Self.pending = (attempt, job)
        defer { if Self.pending?.token == attempt { Self.pending = nil } }
        try await job.value
        guard !Task.isCancelled, attempt == generation, Self.owner == attempt else {
            Self.deactivate(attempt)
            throw CancellationError()
        }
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
        let attempt = generation
        generation = UUID()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        if Self.pending?.token == attempt { Self.pending?.job.cancel() }
        Self.deactivate(attempt)
    }
}
