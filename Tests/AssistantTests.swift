import Foundation
import Testing
@testable import LumiCore

struct AssistantTests {
    private var assistant = WatchAssistant()
    private var cards = Cards()

    @Test(arguments: [
        ("Was ist 15 Prozent von 80?", "12"),
        ("Was sind 18 mal 7?", "126"),
        ("Rechne 0,25 + 0,75", "1"),
        ("12 geteilt durch 5", "2,4"),
        ("-6 × -4", "24"),
        ("2 minus 3", "-1")
    ])
    mutating func calculations(input: String, result: String) {
        let reply = assistant.answer(input, cards: &cards)
        #expect(reply?.text == "Das ergibt \(result).")
        #expect(reply?.pose == .count)
    }

    @Test mutating func followUpCalculation() {
        _ = assistant.answer("Was ist 15 Prozent von 80?", cards: &cards)
        let next = assistant.answer("Und mal 3?", cards: &cards)
        #expect(next?.text == "Das ergibt 36.")
        let divided = assistant.answer("Und durch 0", cards: &cards)
        #expect(divided?.text == "Durch null kann ich nicht teilen.")
        let orphan = assistant.answer("Und mal 2?", cards: &cards)
        #expect(orphan == nil)
        _ = assistant.answer("3 + 4", cards: &cards)
        _ = assistant.answer("Hallo", cards: &cards)
        let afterGreeting = assistant.answer("Und mal 2?", cards: &cards)
        #expect(afterGreeting == nil)
    }

    @Test mutating func packingAndStorage() throws {
        _ = assistant.answer("Setz Pass und Ladekabel auf meine Packliste für London.", cards: &cards)
        _ = assistant.answer("Und den Adapter.", cards: &cards)
        _ = assistant.answer("Und den adapter.", cards: &cards)
        #expect(cards.packing == ["Pass", "Ladekabel", "Adapter"])
        for _ in 0..<2 { _ = assistant.answer("Ich habe den Pass eingepackt.", cards: &cards) }
        #expect(cards.checked == ["Pass"])
        let renamed = cards.rename("Pass", to: "Reisepass")
        #expect(renamed)
        #expect(cards.checked == ["Reisepass"])
        let duplicate = cards.rename("Adapter", to: "ladekabel")
        #expect(!duplicate)
        let roundTrip = try JSONDecoder().decode(Cards.self, from: JSONEncoder().encode(cards))
        #expect(roundTrip == cards)
        cards.remove("Reisepass")
        #expect(cards.checked.isEmpty)
    }

    @Test(arguments: ["Pack Kopfhörer ein?", "Pack die Jacke ein?  ", "Pack keine Kopfhörer ein.", "Pack die Jacke nicht ein.",
                      "Ist der Pass eingepackt?", "Schreib nichts auf meine Packliste.", "Was ist die Hauptstadt von Frankreich?"])
    mutating func preventAccidentalMutations(input: String) {
        cards.append(["Pass"])
        let before = cards
        _ = assistant.answer(input, cards: &cards)
        #expect(cards == before)
    }

    @Test(arguments: TravelLanguage.allCases)
    func twoWayPhrases(_ language: TravelLanguage) {
        let pairs = TravelTopic.allCases.flatMap { language.phrases(for: $0, fromGerman: true) }
        #expect(pairs.count == 31)
        for pair in pairs {
            let forward = language.knownPhrase("  " + pair.source.uppercased() + "  ", fromGerman: true)
            let reverse = language.knownPhrase(pair.translated, fromGerman: false)
            #expect(forward?.translated == pair.translated)
            #expect(reverse?.translated == pair.source)
        }
        #expect(language.knownPhrase("Was ist 1 plus 2?", fromGerman: true) == nil)
    }

    @Test mutating func localAndOpenQuestions() {
        let first = assistant.answer("Hallo", cards: &cards)
        let second = assistant.answer("Hallo!", cards: &cards)
        #expect(first?.text != second?.text)
        for question in ["Warum ist der Himmel blau?", "Nenne mir drei Farben.", "Wie heißen die Planeten?"] {
            let value = assistant.answer(question, cards: &cards)
            #expect(value == nil)
        }
    }

    @Test(arguments: Companion.allCases)
    mutating func characterAndSmallTalk(_ animal: Companion) {
        let name = assistant.answer("Hey Lumi, wer bist du?", cards: &cards, animal: animal)
        #expect(name?.text.contains("Lumi") == true)
        #expect(name?.text.contains(animal.name) == true)
        let first = assistant.answer("Wie geht’s dir?", cards: &cards, animal: animal)
        let second = assistant.answer("Wie geht es dir?", cards: &cards, animal: animal)
        #expect(first?.text != second?.text)
        #expect(first?.pose == .joy)
        #expect(second?.pose == .joy)
        let question = assistant.answer("Wie geht es dir in einem Roman?", cards: &cards, animal: animal)
        #expect(question == nil)
    }

    @Test mutating func directAddressPreservesCommands() {
        let answer = assistant.answer("Lumi, was ist 3 mal 7?", cards: &cards)
        #expect(answer?.text == "Das ergibt 21.")
        _ = assistant.answer("Hey Lumi, pack bitte keine Socken ein.", cards: &cards)
        #expect(cards.packing.isEmpty)
    }
}
