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
    private let dictation: [String: Locale]
    private let diagnose: RecognitionDiagnostic
    private var analysis: Task<Void, Never>?
    private let send: @MainActor (LivePacket.Event, String, BilingualTranscript?) -> Void
    private var recognition: LiveRecognition?
    private var replay = Data()
    private var committed = false
    private var stopped = false

    init(turn: UUID, language: String, interpreting: Bool, dictation: [String: Locale],
         diagnose: @escaping RecognitionDiagnostic,
         send: @escaping @MainActor (LivePacket.Event, String, BilingualTranscript?) -> Void) throws {
        self.turn = turn
        self.diagnose = diagnose
        self.dictation = dictation
        self.other = interpreting ? language : nil
        self.primary = interpreting ? "de-DE" : language
        self.send = send
        do {
            recognition = try LiveRecognition(language: primary,
                                              streaming: !interpreting, diagnose: diagnose) { [weak self] event, text, candidate in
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
        } catch {
            // The installed alternative consumes the whole sentence on commit.
            guard dictation[primary] != nil else { throw error }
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
        diagnose(.retrySpeech, nil)
        if let locale = dictation[primary] {
            analyze(locale) { [weak self] value in
                self?.finishPrimary(value == nil ? .empty : .recognized, value?.text ?? "", value)
            }
            return
        }
        do {
            let retry = try LiveRecognition(language: primary, streaming: false, diagnose: diagnose) { [weak self] event, text, candidate in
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
        let finish: @MainActor (RecognitionCandidate?) -> Void = { [weak self] candidate in
            guard let self, !self.stopped else { return }
            self.replay = Data()
            let pair = BilingualTranscript(otherLocale: other, german: german, foreign: candidate)
            if pair.valid { self.send(.interpreted, "", pair) }
            else { self.send(.empty, "", nil) }
        }
        do {
            let second = try LiveRecognition(language: other, streaming: false, diagnose: diagnose) { [weak self] event, text, candidate in
                guard let self, !self.stopped else { return }
                if event == .problem {
                    if let locale = self.dictation[other] { self.analyze(locale, finish: finish) }
                    else { self.send(.problem, text, nil) }
                } else if event == .recognized || event == .empty { finish(candidate) }
            }
            try runReplay(through: second)
        } catch {
            if let locale = dictation[other] { analyze(locale, finish: finish) }
            else { send(.problem, error.localizedDescription, nil) }
        }
    }

    private func analyze(_ locale: Locale, finish: @escaping @MainActor (RecognitionCandidate?) -> Void) {
        guard !stopped, committed, analysis == nil else { return }
        recognition?.cancel()
        recognition = nil
        diagnose(.dictation, nil)
        let sentence = replay
        analysis = Task { [weak self] in
            do {
                let value = try await DeviceDictation.recognize(.utterance(sentence), locale: locale)
                guard let self, !self.stopped, !Task.isCancelled else { return }
                self.analysis = nil
                finish(value)
            } catch {
                guard let self, !self.stopped, !Task.isCancelled else { return }
                self.analysis = nil
                self.replay = Data()
                self.diagnose(.speechCode, (error as NSError).code)
                let issue = (error as? RelayFailure)?.message ??
                    "Lokales Diktat (Code \((error as NSError).code)). Prüfe die Sprache in Lumi auf dem iPhone."
                self.send(.problem, issue, nil)
            }
        }
    }

    func cancel() {
        stopped = true
        analysis?.cancel()
        analysis = nil
        replay = Data()
        recognition?.cancel()
        recognition = nil
    }

    isolated deinit { cancel() }
}
