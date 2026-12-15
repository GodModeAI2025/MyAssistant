import Foundation

@main
struct CheckModel {
    enum CheckFailure: Error {
        case missingWeights, noProgress, noAnswer, acceptedOversizedInput, didNotCancel, unexpectedAnswer(String)
    }

    @MainActor static func main() async {
        do {
            try await exercise()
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
        print("Model check passed on macOS")
    }
}
