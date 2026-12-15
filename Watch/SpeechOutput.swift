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

    static func voiceName(language: String) -> String? {
        voice(for: language)?.name
    }

    struct Option: Identifiable {
        let id: String
        let name: String
        let detail: String
    }

    static func choices(_ language: String) -> [Option] {
        voices(language).map { voice in
            let quality = switch voice.quality {
            case .premium: "Premium"
            case .enhanced: "Erweitert"
            default: "Standard"
            }
            return Option(id: voice.identifier, name: voice.name, detail: "\(voice.language) · \(quality)")
        }
    }

    func speak(
        _ text: String,
        language: String,
        onWord: @escaping @MainActor (NSRange) -> Void,
        onEnd: @escaping @MainActor (Bool) -> Void
    ) {
        stop()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let voice = Self.voice(for: language) else {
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

    static func voice(for language: String) -> AVSpeechSynthesisVoice? {
        let available = voices(language)
        if let identifier = UserDefaults.standard.string(forKey: "speech.voice." + language),
           let selected = available.first(where: { $0.identifier == identifier }) { return selected }
        return available.first
    }

    private static func voices(_ language: String) -> [AVSpeechSynthesisVoice] {
        let tag = language.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
        let target = tag.lowercased()
        guard let base = target.split(separator: "-").first else { return [] }
        let preferred = AVSpeechSynthesisVoice(language: tag)
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().split(separator: "-").first == base &&
                !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        // Respect an explicitly requested regional accent before voice quality.
        return candidates.sorted { lhs, rhs in
            let leftMatches = lhs.language.lowercased() == target
            let rightMatches = rhs.language.lowercased() == target
            if leftMatches != rightMatches { return leftMatches }
            if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
            if lhs.identifier == preferred?.identifier { return rhs.identifier != lhs.identifier }
            if rhs.identifier == preferred?.identifier { return false }
            return lhs.identifier < rhs.identifier
        }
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
