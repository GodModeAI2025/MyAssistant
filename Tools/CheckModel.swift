import Foundation

@main
struct CheckModel {
    enum CheckFailure: Error {
        case missingWeights, noProgress, noAnswer, acceptedOversizedInput, didNotCancel, unexpectedAnswer(String)
    }

    @MainActor static func main() async {
        do {
            try await exercise()
            if CommandLine.arguments.dropFirst().first == "--measure" {
                try await measureText()
            }
        } catch {
            print("Model check failed:", error)
            exit(1)
        }
    }

    @MainActor static func exercise() async throws {
        guard let weights = WatchWeights.file else { throw CheckFailure.missingWeights }
        try ModelPackage.current.verify(weights)
        print("Verified the package with the same streaming SHA-256 check as the watch")
        let model = WatchModel()
        var sawFirstToken = false
        let question = "Was ist die Hauptstadt von Frankreich?"
        let answer = try await model.answer(question, history: []) { event in
            if case .partial(let text) = event, !text.isEmpty { sawFirstToken = true }
        }
        guard sawFirstToken else { throw CheckFailure.noProgress }
        guard answer.localizedCaseInsensitiveContains("Paris") else { throw CheckFailure.unexpectedAnswer(answer) }
        print("WatchModel •", answer)
        let history = [RelayMessage(user: true, text: question), RelayMessage(user: false, text: answer)]
        let followUp = try await model.answer("Und von Italien?", history: history) { _ in }
        guard !followUp.isEmpty else { throw CheckFailure.noAnswer }
        print("Follow-up •", followUp)
        do {
            _ = try await model.answer(String(repeating: "Wiederholung ", count: 370), history: []) { _ in }
            throw CheckFailure.acceptedOversizedInput
        } catch let failure as RelayFailure {
            guard failure.message.contains("kürze") else { throw failure }
        }

        // Cancel this very task when the first token arrives, instead of racing a wall-clock delay.
        let running = Task {
            try await model.answer("Beschreibe den Frühling in einem Satz.", history: []) { event in
                if case .partial = event { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do {
            _ = try await running.value
            throw CheckFailure.didNotCancel
        } catch is CancellationError {
            print("Cancellation after first fragment OK")
        }
        await model.release()
        let afterRelease = try await model.answer("Nenne mir drei Farben.", history: []) { _ in }
        guard !afterRelease.isEmpty else { throw CheckFailure.noAnswer }
        print("Reload •", afterRelease)
        await model.release()

        // Exercise the Live prefetch path with a typed question only. A
        // duplicate preparation must leave the same model usable afterwards.
        async let first: Void = model.prepareForSpeech()
        async let second: Void = model.prepareForSpeech()
        _ = await (first, second)
        var reloaded = false
        let warm = try await model.answer(question, history: []) { event in
            if case .loading = event { reloaded = true }
        }
        guard warm.localizedCaseInsensitiveContains("Paris") else { throw CheckFailure.unexpectedAnswer(warm) }
        print("Live text after prefetch •", warm, reloaded ? "(cold fallback)" : "(model reused)")
        await model.release()
        print("Model check passed on macOS")
    }

    /// Alternate the order to reduce drift. Each row has a fresh actor. The
    /// process, library and filesystem cache are already warm in both groups.
    @MainActor static func measureText() async throws {
        func milliseconds(_ elapsed: Duration) -> String {
            let parts = elapsed.components
            let time = Double(parts.seconds) * 1000 + Double(parts.attoseconds) / 1e15
            return String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), time)
        }
        let question = "Was ist die Hauptstadt von Frankreich?"
        print("trial,prefetch,reused,prepare_ms,first_text_ms,complete_ms,overall_ms")
        for trial in 1...12 {
            for enabled in (trial.isMultiple(of: 2) ? [true, false] : [false, true]) {
                let model = WatchModel()
                let begin = ContinuousClock.now
                if enabled { await model.prepareForSpeech() }
                let submitted = ContinuousClock.now
                var loaded = false
                var first: Duration?
                let answer = try await model.answer(question, history: []) { event in
                    if case .loading = event { loaded = true }
                    if case .partial(let text) = event, !text.isEmpty, first == nil {
                        first = submitted.duration(to: .now)
                    }
                }
                let end = ContinuousClock.now
                await model.release()
                guard let first else { throw CheckFailure.noProgress }
                guard answer.localizedCaseInsensitiveContains("Paris") else {
                    throw CheckFailure.unexpectedAnswer(answer)
                }
                let values = [begin.duration(to: submitted), first, submitted.duration(to: end),
                              begin.duration(to: end)].map(milliseconds)
                print(([String(trial), String(enabled), String(!loaded)] + values).joined(separator: ","))
            }
        }
    }
}
