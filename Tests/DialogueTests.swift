import Foundation
import Testing
@testable import LumiCore

struct DialogueTests {
    let source = LocalDialogue()

    @Test(arguments: Example.allCases)
    func `Every bundled example can play to completion`(example: Example) throws {
        let cues = source.cues(for: example)
        try #require(!cues.isEmpty)
        var session = Session()
        session.start(example, from: source)
        for cue in cues {
            #expect(session.status == .running)
            #expect(session.current == cue)
            #expect(cue.seconds.isFinite && cue.seconds > 0)
            let accepted = session.advance(session.generation)
            #expect(accepted)
        }
        #expect(session.status == .finished)
        #expect(session.progress == 1)
    }

    @Test(arguments: [Example.english, .spanish])
    func `Guests speak German and waiters reply in the selected language`(example: Example) throws {
        let spanish = example == .spanish
        let language = spanish ? "ES" : "EN"
        let lines = [
            "Für mich bitte eine Paella und ein Glas Wasser.",
            spanish ? "Quisiera una paella y un vaso de agua, por favor." : "I’d like the paella and a glass of water, please.",
            spanish ? "¿Quiere el agua con gas o sin gas?" : "Would you like your water still or sparkling?",
            spanish ? "Möchten Sie das Wasser mit oder ohne Kohlensäure?" : "Möchten Sie stilles Wasser oder Sprudelwasser?",
            "Ohne Kohlensäure, bitte. Danke.",
            spanish ? "Sin gas, por favor. Gracias." : "Still, please. Thank you."
        ]
        let cues = source.cues(for: example)
        try #require(cues.count == 6)
        #expect(cues.map(\.text) == lines)
        for i in [0, 2, 4] {
            let input = cues[i]
            let output = cues[i + 1]
            let direction = i == 2 ? "\(language) → DE" : "DE → \(language)"
            #expect(input.pose == .listen)
            #expect(input.phrase == nil)
            #expect(input.sound == language.lowercased() + String(i))
            #expect(output.pose == .speak)
            #expect(output.title == direction)
            #expect(output.sound == language.lowercased() + String(i + 1))
            let pair = try #require(output.phrase)
            #expect(pair.source == lines[i])
            #expect(pair.translated == lines[i + 1])
            #expect(pair.direction == direction)
            #expect(pair.clip == output.sound)
        }
    }

    @Test func `Language cards survive storage and clearing the packing list`() throws {
        let english = try #require(source.cues(for: .english).compactMap(\.phrase).first)
        let spanish = try #require(source.cues(for: .spanish).compactMap(\.phrase).first)
        var cards = Cards()
        cards.append(["Pass"])
        cards.check("Pass")
        cards.toggle(english)
        cards.toggle(spanish)
        let data = try JSONEncoder().encode(cards)
        var restored = try JSONDecoder().decode(Cards.self, from: data)
        #expect(restored == cards)
        restored.clearList()
        #expect(restored.packing.isEmpty)
        #expect(restored.checked.isEmpty)
        #expect(restored.saved == [english, spanish])
        restored.toggle(english)
        #expect(restored.saved == [spanish])
        restored.toggle(spanish)
        #expect(restored.saved.isEmpty)
    }

    @Test func `Presentation coaching offers distinct follow-ups`() {
        #expect(source.cues(for: .talk).last?.sound == "prompt")
        #expect(source.cues(for: .practice).last?.sound == "practice")
        #expect(source.cues(for: .tell).last?.sound == "tell")
    }

    @Test func `The treehouse exercises each animated activity in order`() {
        let activities = source.cues(for: .house).map(\.pose).filter(\.hasFrames)
        #expect(activities == [.read, .think, .count, .build, .write, .joy])
    }
}
