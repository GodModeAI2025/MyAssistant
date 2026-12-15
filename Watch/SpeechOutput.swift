import AVFoundation
import Foundation

@MainActor
final class SpeechOutput {
    private let audio = WatchTurnAudio()
    private var startup: Task<Void, Never>?
    private var turn: UUID?
    private var engine: AVSpeechSynthesizer?
    private var delegate: SpeechEvents?
    private var timeout: Task<Void, Never>?
    private var completion: (@MainActor (Bool) -> Void)?

    isolated deinit { stop() }

    func speak(
        _ text: String,
        language: String,
        onWord: @escaping @MainActor (NSRange) -> Void,
        onEnd: @escaping @MainActor (Bool) -> Void
    ) {
        stop()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let voice = SpeechVoices.voice(for: language) else {
            onEnd(false)
            return
        }

        let id = UUID()
        turn = id
        completion = onEnd
        startup = Task { [weak self] in
            guard let self, self.turn == id else { return }
            do {
                try await self.audio.begin(.playback) { [weak self] _ in
                    self?.complete(id, success: false)
                }
                guard self.turn == id, !Task.isCancelled else { return }
                self.play(text, voice: voice, id: id, onWord: onWord)
            } catch {
                self.complete(id, success: false)
            }
        }
    }

    private func play(_ text: String, voice: AVSpeechSynthesisVoice, id: UUID,
                      onWord: @escaping @MainActor (NSRange) -> Void) {
        // Keep the original UTF-16 offsets, including whitespace, for the view.
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        let tempo = UserDefaults.standard.integer(forKey: "speech.tempo")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * (tempo == -1 ? 0.88 : tempo == 1 ? 1.10 : 1)
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0
        let events = SpeechEvents(
            word: { [weak self] range in
                guard self?.turn == id else { return }
                onWord(range)
            },
            done: { [weak self] success in
                self?.complete(id, success: success)
            }
        )
        // A cancelled utterance cannot reach the delegate of the next turn.
        let engine = AVSpeechSynthesizer()
        self.engine = engine
        delegate = events
        engine.usesApplicationAudioSession = true
        engine.delegate = events
        let limit = max(10.0, 5 + 0.45 * Double(text.utf16.count))
        timeout = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(limit)) } catch { return }
            self?.complete(id, success: false)
        }
        engine.speak(utterance)
    }

    func stop() {
        turn = nil
        startup?.cancel()
        startup = nil
        completion = nil
        timeout?.cancel()
        timeout = nil
        engine?.delegate = nil
        delegate = nil
        engine?.stopSpeaking(at: .immediate)
        engine = nil
        audio.end()
    }

    private func complete(_ id: UUID, success: Bool) {
        guard turn == id else { return }
        let handler = completion
        stop()
        handler?(success)
    }
}

@MainActor
private final class SpeechEvents: NSObject, AVSpeechSynthesizerDelegate {
    private let word: @MainActor (NSRange) -> Void
    private let done: @MainActor (Bool) -> Void

    init(word: @escaping @MainActor (NSRange) -> Void, done: @escaping @MainActor (Bool) -> Void) {
        self.word = word
        self.done = done
        super.init()
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in self?.word(characterRange) }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in self?.done(true) }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in self?.done(false) }
    }
}
