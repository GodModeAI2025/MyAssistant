import Foundation

/// A normal call streams one locale. Interpreting checks exactly the same
/// utterance in both locales, serially, so it needs only one active recognizer.
/// The replay buffer is bounded to one turn and never written to disk.
@MainActor
final class LiveUtterance {
    let turn: UUID
    private let other: String?
    private let primary: String
    private var retried = false
    private let send: @MainActor (LivePacket.Event, String, BilingualTranscript?) -> Void
    private var recognition: LiveRecognition?
    private var replay = Data()
    private var committed = false
    private var stopped = false

    init(turn: UUID, language: String, interpreting: Bool,
         send: @escaping @MainActor (LivePacket.Event, String, BilingualTranscript?) -> Void) throws {
        self.turn = turn
        self.other = interpreting ? language : nil
        self.primary = interpreting ? "de-DE" : language
        self.send = send
        recognition = try LiveRecognition(language: primary,
                                          streaming: !interpreting) { [weak self] event, text, candidate in
            guard let self, !self.stopped else { return }
            if event == .partial { self.send(event, text, nil); return }
            self.recognition = nil
            // Do not finalize a command or discard a turn while the user is
            // still talking. Keep a single bounded retry for early failures.
            guard self.committed else { return }
            if event == .problem && !self.retried {
                self.retryCompleteSentence()
            } else {
                self.finishPrimary(event, text, candidate)
            }
        }
    }

    func append(_ bytes: Data) throws {
        guard !committed, !stopped else { throw RelayFailure("Dieser Satz ist bereits beendet.") }
        guard replay.count + bytes.count <= 32_000 * 26 else {
            throw RelayFailure("Bitte sprich in kürzeren Sätzen.")
        }
        replay.append(bytes)
        do {
            try recognition?.append(bytes)
        } catch is LiveRecognition.EarlyFinal {
            // Discard the truncated result, retain the bounded input. The first
            // pass will be repeated on the complete utterance after commit.
            recognition?.cancel()
            recognition = nil
        }
    }

    func commit() {
        guard !stopped, !committed else { return }
        committed = true
        if let recognition {
            recognition.commit()
        } else {
            retryCompleteSentence()
        }
    }

    private func retryCompleteSentence() {
        guard committed, !retried, !stopped else { return }
        retried = true
        do {
            let retry = try LiveRecognition(language: primary, streaming: false) { [weak self] event, text, candidate in
                guard let self, !self.stopped else { return }
                self.finishPrimary(event, text, candidate)
            }
            try runReplay(through: retry)
        } catch { send(.problem, error.localizedDescription, nil) }
    }

    private func finishPrimary(_ event: LivePacket.Event, _ text: String, _ candidate: RecognitionCandidate?) {
        guard !stopped, committed, event != .partial else { return }
        if event == .problem || other == nil {
            replay = Data()
            send(event, text, nil)
        } else if event == .recognized || event == .empty {
            recognizeOther(german: candidate)
        }
    }

    private func runReplay(through task: LiveRecognition) throws {
        recognition = task
        for offset in stride(from: 0, to: replay.count, by: 16_000) {
            try task.append(replay.subdata(in: offset..<min(offset + 16_000, replay.count)))
        }
        task.commit()
    }

    private func recognizeOther(german: RecognitionCandidate?) {
        guard let other, committed, !stopped else { return }
        defer { replay = Data() }
        do {
            let second = try LiveRecognition(language: other, streaming: false) { [weak self] event, text, candidate in
                guard let self, !self.stopped else { return }
                if event == .problem { self.send(.problem, text, nil); return }
                guard event == .recognized || event == .empty else { return }
                let pair = BilingualTranscript(otherLocale: other, german: german, foreign: candidate)
                if pair.valid { self.send(.interpreted, "", pair) }
                else { self.send(.empty, "", nil) }
            }
            try runReplay(through: second)
        } catch {
            send(.problem, error.localizedDescription, nil)
        }
    }

    func cancel() {
        stopped = true
        replay = Data()
        recognition?.cancel()
        recognition = nil
    }

    isolated deinit { cancel() }
}
