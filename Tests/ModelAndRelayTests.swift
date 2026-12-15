import Foundation
import Testing
@testable import LumiCore
@testable import LumiTransport

struct ModelTextTests {
    @Test(arguments: [
        "Die Himmel ist der Himmel, die ich eine Himmel, die ich eine Himmel",
        "ja ja ja ja", "Eine Welt, eine Welt, eine Welt!", "Warum ist der Himmel blau?",
        "   ", "<|assistant|> Antwort", "<think>Analyse", "Lumi:"
    ])
    func rejectLoopsMarkupAndEchoes(_ text: String) {
        var buffer = ReplyText(question: "Warum ist der Himmel blau?")
        let result = buffer.receive(text, final: true)
        #expect(result == .unusable)
    }

    @Test func oneWordAnswer() {
        var buffer = ReplyText(question: "Was ist die Hauptstadt von Frankreich?")
        let partial = buffer.receive("Lumi: Par")
        let final = buffer.receive("is", final: true)
        #expect(partial == .partial("Par"))
        #expect(final == .sentence("Paris"))
    }

    @Test(arguments: ["Natürlich!", "Klar.", "Sehr gern!", "Gerne.", "Na klar!"])
    func waitForTheActualAnswer(_ prelude: String) {
        var buffer = ReplyText(question: "Was kann ich basteln?")
        #expect(buffer.receive(prelude) == .partial(""))
        #expect(buffer.receive(" Falte einen **Kranich**.") == .partial("Falte einen Kranich."))
        #expect(buffer.receive(" Danach") == .sentence("Falte einen Kranich."))
        var incomplete = ReplyText(question: "Was kann ich basteln?")
        #expect(incomplete.receive(prelude, final: true) == .unusable)
    }

    @Test func preserveMeaningfulShortAnswers() {
        var buffer = ReplyText(question: "Kann man heute lesen?")
        #expect(buffer.receive("Ja.", final: true) == .sentence("Ja."))
        var bold = ReplyText(question: "Wie heißt die Stadt?")
        #expect(bold.receive("**Hamburg**.", final: true) == .sentence("Hamburg."))
    }

    @Test func preserveAbbreviationsAndDecimals() {
        var buffer = ReplyText(question: "Wie weit?")
        let partial = buffer.receive("Es sind ca. 3.")
        let final = buffer.receive("5 Kilometer. Eine weitere Erklärung")
        #expect(partial == .partial("Es sind ca. 3."))
        #expect(final == .sentence("Es sind ca. 3.5 Kilometer."))
    }
}

struct TransferTests {
    @Test func draftRoundTrip() throws {
        let draft = WatchDraft(id: UUID(), text: "Grüße aus Köln 🐿️")
        let received = try Wire.unpack(WatchDraft.self, Wire.pack(draft))
        let receipt = DraftReceipt(id: received.id, accepted: true)
        let ack = try Wire.unpack(DraftReceipt.self, Wire.pack(receipt))
        #expect(received.text == draft.text)
        #expect(ack.id == draft.id && ack.accepted)
    }

    @Test func translationExcludesChatAndCloud() {
        let previous = [RelayMessage(user: true, text: "Hallo")]
        #expect(RelayRequest(kind: .translate, text: "Hallo", target: "en-GB").valid)
        #expect(!RelayRequest(kind: .translate, text: "Hallo", target: "en-GB", history: previous).valid)
        #expect(!RelayRequest(kind: .translate, text: "Hallo", target: "en-GB", cloud: true).valid)
        #expect(!RelayRequest(kind: .translate, text: "Hallo").valid)
        #expect(!RelayRequest(kind: .translate, text: "Hallo", target: "xx").valid)
    }

    @Test func rejectMalformedAndOversizedMessages() {
        #expect(!RelayRequest(kind: .chat, text: "").valid)
        #expect(!RelayRequest(kind: .chat, text: String(repeating: "ü", count: 1201)).valid)
        let large = WatchDraft(id: UUID(), text: String(repeating: "a", count: 65_000))
        #expect(throws: RelayFailure.self) { try Wire.pack(large) }
        #expect(throws: RelayFailure.self) { try Wire.unpack(RelayReply.self, Data(count: 60_001)) }
        #expect(throws: (any Error).self) { try Wire.unpack(RelayReply.self, Data([3, 5])) }
    }
}
