import AVFoundation
import Foundation

@MainActor
final class VoiceCapture {
    private(set) var detectionDelay: Int?
    private let audio = WatchTurnAudio()
    private(set) var awaitingPermission = false
    private var startup: Task<Void, Never>?
    private var turn: UUID?
    private var deadline: Task<Void, Never>?
    private var opening: DeviceStartup<Void>?
    private var input: SentenceRecorder?
    private var completion: (@MainActor (Result<Data, Error>) -> Void)?

    isolated deinit { cancel() }

    func start(
        canRecord: @escaping @MainActor () -> Bool,
        onStep: @escaping @MainActor (String) -> Void,
        onLevel: @escaping @MainActor (Double) -> Void,
        onEnd: @escaping @MainActor (Result<Data, Error>) -> Void
    ) {
        cancel()
        let id = UUID()
        detectionDelay = nil
        let preference = UserDefaults.standard.integer(forKey: "speech.pause")
        let silenceLimit = preference == -1 ? 0.48 : preference == 1 ? 1.10 : 0.68
        turn = id
        completion = onEnd
        awaitingPermission = true
        onStep("Freigabe prüfen")
        startup = Task { @MainActor [weak self] in
            guard self?.turn == id else { return }
            let allowed: Bool
            do { allowed = try await MicrophonePermission.request() }
            catch {
                if self?.turn == id { self?.complete(.failure(CaptureError.permissionTimeout)) }
                return
            }
            guard let self, self.turn == id, !Task.isCancelled else { return }
            guard allowed else { self.complete(.failure(CaptureError.permission)); return }
            guard await WatchTurnAudio.waitForForeground(canRecord), self.turn == id else {
                if self.turn == id { self.complete(.failure(CaptureError.notReady)) }
                return
            }
            self.awaitingPermission = false
            onStep("Tonweg öffnen")
            do {
                try await self.audio.begin(.record) { [weak self] _ in
                    guard let self, self.turn == id else { return }
                    self.complete(.failure(CaptureError.interrupted))
                }
                guard self.turn == id, !Task.isCancelled else { return }
                guard canRecord() else { self.complete(.failure(CaptureError.notReady)); return }
                onStep("Mikrofon starten")
                let request = DeviceStartup<Void>()
                let recorder = SentenceRecorder(id: id, silenceLimit: silenceLimit) { [weak self] event in
                    guard let self, self.turn == id else { return }
                    switch event {
                    case .level(let value): onLevel(value)
                    case .finished(let result, let delay):
                        self.detectionDelay = delay
                        self.complete(result)
                    }
                }
                self.input = recorder
                self.opening = request
                try await request.run(timeout: .seconds(4)) { done in
                    try recorder.start(request)
                    done(.success(()))
                }
                guard self.turn == id, !Task.isCancelled else { return }
                guard canRecord() else { self.complete(.failure(CaptureError.notReady)); return }
                self.startup = nil
                onLevel(0)
                DeviceLane.queue.async { recorder.observe() }
                self.deadline = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(16)) } catch { return }
                    guard let self, self.turn == id else { return }
                    self.complete(.failure(CaptureError.stalled))
                }
            } catch {
                guard self.turn == id, !Task.isCancelled else { return }
                if error is StartupTimeout {
                    self.complete(.failure(self.input == nil ? CaptureError.routeTimeout : CaptureError.startTimeout))
                } else {
                    self.complete(.failure(error as? CaptureError ?? .unavailable))
                }
            }
        }
    }

    func finish() {
        guard let input else { return }
        DeviceLane.queue.async { input.finish() }
    }

    func cancel() {
        turn = nil
        startup?.cancel()
        startup = nil
        opening?.cancel()
        opening = nil
        deadline?.cancel()
        deadline = nil
        awaitingPermission = false
        completion = nil
        if let input { DeviceLane.queue.async { input.close() } }
        input = nil
        audio.end()
    }

    private func complete(_ result: Result<Data, Error>) {
        let handler = completion
        cancel()
        handler?(result)
    }
}

/// One instance per sentence. The recorder, file and timer are confined to
/// DeviceLane.queue. Only a value or a completed result crosses to the UI.
private final class SentenceRecorder: NSObject, AVAudioRecorderDelegate, @unchecked Sendable {
    enum Event: Sendable {
        case level(Double)
        case finished(Result<Data, Error>, Int?)
    }

    private let id: UUID
    private let silenceLimit: Double
    private let notify: @MainActor @Sendable (Event) -> Void
    private var recorder: AVAudioRecorder?
    private var file: URL?
    private var timer: DispatchSourceTimer?
    private var activity = VoiceActivity()
    private var closed = false

    init(id: UUID, silenceLimit: Double, notify: @escaping @MainActor @Sendable (Event) -> Void) {
        self.id = id
        self.silenceLimit = silenceLimit
        self.notify = notify
    }

    func start(_ request: DeviceStartup<Void>) throws {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard !closed, !request.cancelled else { throw CancellationError() }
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
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        guard !request.cancelled else { close(); throw CancellationError() }
        guard recorder.record(forDuration: 13), recorder.isRecording else {
            close()
            throw CaptureError.unavailable
        }
        if request.cancelled { close(); throw CancellationError() }
    }

    func observe() {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard !closed, timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: DeviceLane.queue)
        self.timer = timer
        timer.schedule(deadline: .now() + .milliseconds(40), repeating: .milliseconds(40))
        timer.setEventHandler { [weak self] in self?.sample() }
        timer.resume()
    }

    private func sample() {
        guard !closed, let recorder else { return }
        guard recorder.isRecording else { finish(); return }
        recorder.updateMeters()
        let power = Double(recorder.averagePower(forChannel: 0))
        let time = recorder.currentTime
        guard time.isFinite, power.isFinite else { return }
        activity.observe(power, at: time)
        if activity.heardSpeech && time - activity.lastVoice >= silenceLimit {
            finish(delay: Int(((time - activity.lastVoice) * 1_000).rounded()))
        } else if !activity.heardSpeech && time >= 5.5 {
            deliver(.failure(CaptureError.silence))
        } else {
            let value = min(1, max(0, (power + 55) / 45))
            Task { @MainActor [notify] in notify(.level(value)) }
        }
    }

    func finish(delay: Int? = nil) {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard !closed, let recorder else { return }
        recorder.delegate = nil
        recorder.stop()
        self.recorder = nil
        guard activity.heardSpeech else { deliver(.failure(CaptureError.silence)); return }
        guard let file, let bytes = try? Data(contentsOf: file), !bytes.isEmpty else {
            deliver(.failure(CaptureError.encoding))
            return
        }
        guard bytes.count <= 52_000 else { deliver(.failure(CaptureError.tooLarge)); return }
        deliver(.success(bytes), delay: delay)
    }

    private func deliver(_ result: Result<Data, Error>, delay: Int? = nil) {
        guard !closed else { return }
        close()
        Task { @MainActor [notify] in notify(.finished(result, delay)) }
    }

    func close() {
        dispatchPrecondition(condition: .onQueue(DeviceLane.queue))
        guard !closed else { return }
        closed = true
        timer?.cancel()
        timer = nil
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        if let file { try? FileManager.default.removeItem(at: file) }
        file = nil
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        DeviceLane.queue.async { [weak self] in
            if flag { self?.finish() }
            else { self?.deliver(.failure(CaptureError.encoding)) }
        }
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        DeviceLane.queue.async { [weak self] in self?.deliver(.failure(CaptureError.encoding)) }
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

private enum CaptureError: LocalizedError {
    case permissionTimeout, routeTimeout, startTimeout, stalled
    case permission, notReady, unavailable, interrupted, silence, encoding, tooLarge

    var errorDescription: String? {
        switch self {
        case .permissionTimeout: "Freigabe ausstehend. Prüfe den Mikrofonzugriff für Lumi."
        case .routeTimeout: "Tonweg nicht bereit. Beende andere Gespräche und versuche es erneut."
        case .startTimeout: "Mikrofonstart zu langsam. Bitte versuche es erneut."
        case .stalled: "Aufnahme angehalten. Bitte sprich noch einmal."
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
