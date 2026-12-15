import AVFAudio
import Foundation
import Observation

/// Short, bundled clips. The watch chooses the current output route.
@MainActor @Observable
final class Playback: NSObject, AVAudioPlayerDelegate {
    private let session = AVAudioSession.sharedInstance()
    private let levels: [String: [Double]]
    private var envelope: [Double] = []
    private var player: AVAudioPlayer?
    private var activating = false
    private var active = false
    private var completion: (@MainActor (Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var generation = 0
    private var cutoff: Task<Void, Never>?
    private var clipLength: Double?

    override init() {
        let path = Bundle.main.url(forResource: "levels", withExtension: "json", subdirectory: "Audio")
        let data = path.flatMap { try? Data(contentsOf: $0) }
        levels = data.flatMap { try? JSONDecoder().decode([String: [Double]].self, from: $0) } ?? [:]
        super.init()
    }

    isolated deinit { stop() }

    var position: TimeInterval { player?.currentTime ?? 0 }

    /// Interpolate between the centres of consecutive 25 ms windows in levels.json.
    func amplitude(at seconds: TimeInterval) -> Double {
        guard seconds >= 0, seconds * 40 < Double(envelope.count) else { return 0 }
        let offset = max(0, seconds * 40 - 0.5)
        let i = Int(offset)
        let next = i + 1 < envelope.count ? envelope[i + 1] : 0
        return envelope[i] + (next - envelope[i]) * (offset - Double(i))
    }

    func play(_ clip: String, from offset: TimeInterval = 0, length: Double? = nil, onEnd: @escaping @MainActor (Bool) -> Void) {
        discardClip()
        completion = onEnd
        let (name, directory) = switch clip {
        case "bird/shake": ("shake", "Shake/bird")
        case "squirrel/shake": ("shake", "Shake/squirrel")
        default: (clip, "Audio")
        }
        guard !name.contains("/"),
              let url = Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: directory)
        else { finish(false); return }

        do {
            let sound = try AVAudioPlayer(contentsOf: url)
            sound.delegate = self
            player = sound
            clipLength = length
            sound.currentTime = offset
            envelope = levels[clip] ?? []
            observeSession(for: generation)
            if active {
                startPlayback()
            } else if !activating {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                activating = true
                // Activation belongs to the audio session. A fast replacement uses the
                // same in-flight activation but only the latest clip may actually play.
                session.activate(options: []) { @Sendable [weak self] success, _ in
                    Task { @MainActor in
                        guard let self else {
                            if success { try? AVAudioSession.sharedInstance().setActive(false) }
                            return
                        }
                        self.activating = false
                        self.active = success
                        self.startPlayback()
                    }
                }
            }
        } catch {
            finish(false)
        }
    }

    private func startPlayback() {
        guard active, let player, player.play() else { finish(false); return }
        if let length = clipLength {
            let token = generation
            cutoff = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(length)) } catch { return }
                guard let self, self.generation == token else { return }
                self.finish(true)
            }
        }
    }

    func stop() {
        discardClip()
        if active {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
    }

    private func discardClip() {
        generation &+= 1
        cutoff?.cancel()
        cutoff = nil
        clipLength = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        completion = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        envelope = []
    }

    private func finish(_ success: Bool) {
        let callback = completion
        stop()
        callback?(success)
    }

    func audioPlayerDidFinishPlaying(_ sound: AVAudioPlayer, successfully flag: Bool) {
        if sound === player { finish(flag) }
    }

    func audioPlayerDecodeErrorDidOccur(_ sound: AVAudioPlayer, error: Error?) {
        if sound === player { finish(false) }
    }

    private func observeSession(for id: Int) {
        let names = [
            AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
            AVAudioSession.mediaServicesWereLostNotification, AVAudioSession.mediaServicesWereResetNotification
        ]
        for name in names {
            let observer = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
                [weak self] note in
                if name == AVAudioSession.interruptionNotification {
                    let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                    guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
                } else if name == AVAudioSession.routeChangeNotification {
                    let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                    guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
                }
                Task { @MainActor [weak self] in
                    guard let self, self.generation == id else { return }
                    self.finish(false)
                }
            }
            observers.append(observer)
        }
    }
}
