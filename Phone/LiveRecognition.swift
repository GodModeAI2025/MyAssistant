import AVFoundation
import Foundation
import Speech

/// A recognizer exists for exactly one user utterance. No temporary file and
/// no fallback to Apple's server-based dictation.
@MainActor
final class LiveRecognition {
    let turn: UUID
    let language: String
    private let recognizer: SFSpeechRecognizer
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var recognition: SFSpeechRecognitionTask?
    private var deadline: Task<Void, Never>?
    private var final: String?
    private var draft = ""
    private var received = 0
    private var afterFinal = 0
    private var ended = false
    private var stopped = false
    private let send: @MainActor (LivePacket.Event, String) -> Void

    init(turn: UUID, language: String, send: @escaping @MainActor (LivePacket.Event, String) -> Void) throws {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw RelayFailure("Erlaube die lokale Spracherkennung für \(language) auf deinem iPhone.")
        }
        self.turn = turn
        self.recognizer = recognizer
        self.language = language
        self.send = send
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.contextualStrings = ["Lumi", "Packliste", "Ladekabel"]
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let finished = result?.isFinal == true
            let failed = error != nil || result == nil
            DispatchQueue.main.async {
                self?.receive(text, finished: finished, failed: failed)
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
                throw RelayFailure("Die Erkennung endete zu früh. Der Satz wurde verworfen. Bitte starte erneut.")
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

    private func receive(_ text: String, finished: Bool, failed: Bool) {
        guard !stopped, final == nil else { return }
        if text.count > 1200 {
            finish(.problem, "Bitte stelle eine kürzere Frage.")
        } else if finished {
            final = text
            if ended { deliver(text) }
        } else if failed {
            // An empty phrase is often a cough or a tap. It isn't a command.
            if draft.isEmpty { finish(.empty, "") }
            else { finish(.problem, "Die lokale Spracherkennung wurde unterbrochen.") }
        } else if !text.isEmpty && text != draft {
            draft = text
            send(.partial, text)
        }
    }

    private func deliver(_ text: String) {
        finish(text.isEmpty ? .empty : .recognized, text)
    }

    private func finish(_ event: LivePacket.Event, _ text: String) {
        guard !stopped else { return }
        cancel()
        send(event, text)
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
