import Foundation
import Testing
@testable import LumiCore
@testable import LumiTransport

/// Control transitions and printed text only. No device frameworks or services.
struct PhoneDialogTests {
    private func started() -> PhoneDialog {
        var flow = PhoneDialog()
        let id = UUID()
        #expect(flow.begin(id) == true)
        #expect(flow.authorized(id) == true)
        flow.ready(id)
        return flow
    }

    @Test func restartingBeforeTheFirstTurnPreservesConsentAndCannotInterruptSpeech() throws {
        var flow = started()
        let id = try #require(flow.session)
        #expect(flow.reopenInput(UUID()) == false)
        #expect(flow.reopenInput(id) == true)
        #expect(flow.phase == .starting && flow.session == id)
        #expect(flow.reopenInput(id) == false)
        flow.ready(id)
        #expect(flow.toggleMute() == false)
        #expect(flow.reopenInput(id) == false)
        #expect(flow.toggleMute() == false)
        #expect(flow.beginTurn(UUID()) == true)
        #expect(flow.reopenInput(id) == false)
        flow.end()
        #expect(flow.reopenInput(id) == false)
    }

    @Test func consentAppliesOnlyToTheSameVisibleSession() {
        let one = UUID(), two = UUID()
        var flow = PhoneDialog()
        #expect(flow.beginTurn(one) == false)
        #expect(flow.begin(one) == true)
        #expect(flow.begin(two) == false)
        #expect(flow.authorized(two) == false)
        flow.end()
        #expect(flow.begin(two) == true)
        #expect(flow.authorized(one) == false)
        #expect(flow.authorized(two) == true)
        flow.ready(one)
        #expect(flow.phase == .starting)
        #expect(flow.beginTurn(UUID()) == false)
        flow.ready(two)
        #expect(flow.phase == .listening)
    }

    @Test func earlierTextCannotStartOrCompleteANewAnswer() {
        var flow = started()
        let one = UUID(), two = UUID()
        #expect(flow.beginTurn(one) == true)
        #expect(flow.answer(one) == false)
        #expect(flow.commit(one) == true)
        #expect(flow.commit(one) == false)
        #expect(flow.answer(one) == true)
        flow.speaking(one)
        flow.remember(one, question: "Eins?", answer: "Eins.")
        #expect(flow.beginTurn(two) == true)
        #expect(flow.resume(one, completed: true) == false)
        flow.speaking(one)
        #expect(flow.phase == .hearing && flow.history.isEmpty)
        #expect(flow.commit(two) == true)
        #expect(flow.answer(two) == true)
        flow.remember(two, question: "Zwei?", answer: "Zwei.")
        #expect(flow.resume(two, completed: true) == true)
        #expect(flow.history.map(\.text) == ["Zwei?", "Zwei."])
        flow.end()
        #expect(flow.history.isEmpty && flow.turn == nil && !flow.active)
    }

    @Test func historyContainsOnlyTheLastThreeCompletePairs() {
        var flow = started()
        for index in 1...4 {
            let turn = UUID()
            #expect(flow.beginTurn(turn) == true)
            #expect(flow.commit(turn) == true)
            #expect(flow.answer(turn) == true)
            flow.remember(turn, question: "Q\(index)", answer: "A\(index)")
            #expect(flow.resume(turn, completed: true) == true)
        }
        #expect(flow.history.map(\.text) == ["Q2", "A2", "Q3", "A3", "Q4", "A4"])
    }

    @Test func pauseDiscardsOnlyAnUnconfirmedContribution() {
        var flow = started()
        let first = UUID()
        #expect(flow.beginTurn(first) == true)
        #expect(flow.toggleMute() == true)
        #expect(flow.muted && flow.turn == nil)
        #expect(flow.commit(first) == false)
        #expect(flow.beginTurn(UUID()) == false)
        #expect(flow.toggleMute() == false)
        let second = UUID()
        #expect(flow.beginTurn(second) == true)
        #expect(flow.commit(second) == true)
        #expect(flow.toggleMute() == true)
        #expect(flow.answer(second) == false)
        #expect(flow.muted)
    }

    @Test func aLanguageChoiceWaitsForAnExplicitDecision() {
        var flow = started()
        let id = UUID()
        #expect(flow.beginTurn(id) == true)
        #expect(flow.commit(id) == true)
        #expect(flow.chooseLanguage(id) == true)
        #expect(flow.beginTurn(UUID()) == false)
        #expect(flow.toggleMute() == false)
        #expect(!flow.muted)
        #expect(flow.answer(UUID()) == false)
        #expect(flow.answer(id) == true)
        #expect(flow.chooseLanguage(id) == false)
        #expect(flow.resume(id, completed: true) == true)
        #expect(flow.history.isEmpty)
    }

    @Test func aStreamedOpeningAndFinalTextNeverRepeat() throws {
        var text = SpokenResponse()
        #expect(text.start("Hallo!") == true)
        #expect(text.start("Noch einmal.") == false)
        #expect(text.next() == "Hallo!")
        try text.finish("Hallo! Schön, dass du da bist.")
        #expect(text.next() == nil && !text.drained)
        text.rendered()
        #expect(text.next() == "Schön, dass du da bist.")
        text.rendered()
        #expect(text.next() == nil && text.drained)
    }

    @Test func revisionIsNeverMixedWithAnEarlierSentence() throws {
        var text = SpokenResponse()
        #expect(text.start("Es sind zwölf.") == true)
        #expect(throws: RelayFailure.self) { try text.finish("Es sind dreizehn.") }
        var same = SpokenResponse()
        #expect(same.start("Hallo!") == true)
        #expect(same.next() == "Hallo!")
        same.rendered()
        try same.finish("Hallo!")
        #expect(same.drained && same.next() == nil)
    }

    @Test(arguments: Companion.allCases)
    func directAnswersDoNotRequireAWatchOrAModel(_ animal: Companion) {
        var assistant = PhoneAssistant()
        #expect(assistant.answer("Wer bist du?", animal: animal)?.text.contains("iPhone") == true)
        #expect(assistant.answer("Was sind fünfzehn Prozent von achtzig?", animal: animal)?.text.contains("12") == true)
        #expect(assistant.answer("Und mal drei?", animal: animal)?.text.contains("36") == true)
        #expect(assistant.answer("Und geteilt durch vier?", animal: animal)?.text.contains("9") == true)
        #expect(assistant.answer("Pack Schuhe ein", animal: animal)?.text.contains("Watch") == true)
        #expect(assistant.answer("Und Shampoo?", animal: animal) == nil)
    }
}
