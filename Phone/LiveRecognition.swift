import AVFoundation
import Foundation
import Speech

/// Keep service errors separate from an ordinary turn without words. The
/// underlying system error can contain private text. Only expose its number.
struct RecognitionIssue: Sendable {
    let noWords: Bool
    let code: Int

    nonisolated init(_ error: Error) {
        let value = error as NSError
        code = value.code
        noWords = value.domain == "kAFAssistantErrorDomain" && value.code == 1110
    }

    func description(for language: String) -> String {
        let name = PhoneLanguage(rawValue: language)?.name ?? language
        return "iPhone-Spracherkennung (Code \(code)). Prüfe \(name) unter „Lumi Live“ auf dem iPhone."
    }
}

extension RecognitionCandidate {
    nonisolated static func finalResult(_ result: SFSpeechRecognitionResult?) -> Self? {
        guard let result, result.isFinal else { return nil }
        let best = result.bestTranscription
        let text = best.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let scores = best.segments.map { Double($0.confidence) }
        let mean = scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count)
        return Self(text, confidence: mean)
    }
}

/// A recognizer exists for exactly one user utterance. No temporary file and
/// no fallback to Apple's server-based dictation.
@MainActor
final class LiveRecognition {
    /// A recognition task may finalize before the watch even detects a pause.
    /// The owner retries with the complete utterance, never a partial command.
    struct EarlyFinal: LocalizedError {
        var errorDescription: String? { "Die Erkennung endete zu früh. Bitte sprich den Satz erneut." }
    }
    private let recognizer: SFSpeechRecognizer
    private let language: String
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var recognition: SFSpeechRecognitionTask?
    private var deadline: Task<Void, Never>?
    private var final: RecognitionCandidate?
    private var draft = ""
    private var received = 0
    private var afterFinal = 0
    private var ended = false
    private var stopped = false
    private let send: @MainActor (LivePacket.Event, String, RecognitionCandidate?) -> Void

    init(language: String, streaming: Bool,
         send: @escaping @MainActor (LivePacket.Event, String, RecognitionCandidate?) -> Void) throws {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)),
              recognizer.locale.language.languageCode == Locale(identifier: language).language.languageCode,
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw RelayFailure("Erlaube die lokale Spracherkennung für \(language) auf deinem iPhone.")
        }
        self.recognizer = recognizer
        self.language = language
        self.send = send
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = streaming
        request.taskHint = .dictation
        if streaming { request.contextualStrings = ["Lumi", "Packliste", "Ladekabel"] }
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let finished = result?.isFinal == true
            let candidate = RecognitionCandidate.finalResult(result)
            let issue = error.map(RecognitionIssue.init)
            let missing = result == nil
            DispatchQueue.main.async {
                self?.receive(text, finished: finished, error: issue, missing: missing, candidate: candidate)
            }
        }
        expire(after: 32)
    }

    func append(_ bytes: Data) throws {
        guard !ended, !stopped, bytes.count.isMultiple(of: 2), !bytes.isEmpty,
              bytes.count <= 24_000, received + bytes.count <= 32_000 * 26 else {
            throw RelayFailure("Bitte stelle eine kürzere Frage.")
        }
        // If the OS finalized a phrase early, wait for the watch to confirm
        // the end. Never execute commands based only on a partial result.
        if final != nil {
            afterFinal += bytes.count
            // A short trailing gap can already be in transit at finalization.
            // If more than 320 ms followed the result, it may be a correction.
            guard afterFinal <= 32 * 320 else {
                throw EarlyFinal()
            }
            return
        }
        let frames = AVAudioFrameCount(bytes.count / 2)
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                         channels: 1, interleaved: true),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let pointer = buffer.int16ChannelData?[0] else {
            throw RelayFailure("Das iPhone konnte die Spracheingabe nicht vorbereiten.")
        }
        buffer.frameLength = frames
        bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: pointer, count: bytes.count))
        received += bytes.count
        request.append(buffer)
    }

    func commit() {
        guard !ended, !stopped else { return }
        ended = true
        if let final { deliver(final); return }
        request.endAudio()
        expire(after: 5)
    }

    private func expire(after seconds: Int) {
        deadline?.cancel()
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.finish(.problem, "Die Spracherkennung dauert zu lange. Bitte starte erneut.")
        }
    }

    private func receive(_ text: String, finished: Bool, error: RecognitionIssue?, missing: Bool,
                         candidate: RecognitionCandidate?) {
        guard !stopped, final == nil else { return }
        if text.count > 1200 {
            finish(.problem, "Bitte stelle eine kürzere Frage.")
        } else if finished {
            guard let candidate else { finish(.empty, ""); return }
            final = candidate
            if ended { deliver(candidate) }
        } else if let error {
            if error.noWords, draft.isEmpty { finish(.empty, "") }
            else { finish(.problem, error.description(for: language)) }
        } else if missing {
            finish(.empty, "")
        } else if !text.isEmpty && text != draft {
            draft = text
            send(.partial, text, nil)
        }
    }

    private func deliver(_ candidate: RecognitionCandidate) {
        finish(.recognized, candidate.text, candidate)
    }

    private func finish(_ event: LivePacket.Event, _ text: String, _ candidate: RecognitionCandidate? = nil) {
        guard !stopped else { return }
        cancel()
        send(event, text, candidate)
    }

    func cancel() {
        guard !stopped else { return }
        stopped = true
        deadline?.cancel()
        deadline = nil
        recognition?.cancel()
        recognition = nil
    }

    isolated deinit { cancel() }
}
