import Foundation
import Testing
@testable import LumiCore
@testable import LumiTransport

/// Finalized text, packet metadata and pure lifecycle decisions only.
struct InterpreterTests {
    private func source(_ text: String, _ language: TravelLanguage = .english) -> BilingualTranscript.Source? {
        let pair = BilingualTranscript.typed(text, other: language.localeID)
        return pair.source { language.knownPhrase($0, fromGerman: $1) != nil }
    }

    @Test func onePairEvenWhenTheSamePersonContinues() {
        let sequence = [
            "Where is the station?", "And how do I get there?",
            "Gehen Sie hier links.", "Dann nehmen Sie die zweite Straße rechts.",
            "Thank you!", "Goodbye", "Gern geschehen!"
        ]
        let actual = sequence.map { source($0) }
        #expect(actual == [.foreign, .foreign, .german, .german, .foreign, .foreign, .german])
    }

    @Test func everydayShortMessages() {
        for text in ["Danke!", "Hallo", "Guten Morgen", "Bitte", "Ja", "Nein", "Gute Nacht!"] {
            #expect(source(text) == .german, "\(text)")
        }
        for text in ["Hello", "Thanks", "Good morning", "Yes", "No", "Please"] {
            #expect(source(text) == .foreign, "\(text)")
        }
        for text in ["¡Hola!", "¿Dónde está el tren?", "Gracias", "¿Cuánto cuesta?"] {
            #expect(source(text, .spanish) == .foreign, "\(text)")
        }
    }

    @Test func ambiguousOrUnrelatedTextRequiresOneTimeChoice() {
        for text in ["OK", "Hotel", "Taxi?", "Pat", "London", "42", "👍", "Merci beaucoup", "Bonjour monsieur"] {
            #expect(source(text) == nil, "\(text)")
        }
        #expect(source("Hotel", .spanish) == nil)
        #expect(source("Hello", .spanish) == nil)
        #expect(source("Hallo", .spanish) == .german)
    }

    @Test(arguments: TravelLanguage.allCases)
    func allBuiltInPhrasesReturnTheOppositeText(_ language: TravelLanguage) {
        for item in TravelLine.all {
            let other = item.text(in: language)
            for original in [item.german, other] {
                let german = original == item.german
                let choice = source(original, language)
                #expect(choice == (german ? .german : .foreign), "\(original)")
                let translated = language.knownPhrase(original, fromGerman: choice == .german)
                #expect(translated?.translated == (german ? other : item.german))
            }
        }
    }

    @Test func competingFinalTextsUseEvidenceAndCanDeclineToGuess() {
        let english = BilingualTranscript(otherLocale: "en-GB",
            german: RecognitionCandidate("Wer ist der", confidence: 0.18),
            foreign: RecognitionCandidate("Where is the station?", confidence: 0.94))
        #expect(english.source { _, _ in false } == .foreign)
        #expect(english[.foreign] == "Where is the station?")
        let german = BilingualTranscript(otherLocale: "en-GB",
            german: RecognitionCandidate("Wie spät ist es jetzt?", confidence: 0.90),
            foreign: RecognitionCandidate("We are here", confidence: 0.25))
        #expect(german.source { _, _ in false } == .german)
        let tie = BilingualTranscript(otherLocale: "en-GB", german: RecognitionCandidate("Guten Morgen"),
                                      foreign: RecognitionCandidate("Good morning"))
        #expect(tie.source { _, _ in false } == nil)
        #expect(tie[.german] == "Guten Morgen" && tie[.foreign] == "Good morning")
        let onlyEnglish = BilingualTranscript(otherLocale: "en-GB", german: nil, foreign: RecognitionCandidate("How much is it?"))
        #expect(onlyEnglish.source { _, _ in false } == .foreign)
    }

    @Test func interpretationHasItsOwnLocalWireFormat() throws {
        let id = UUID()
        let turn = UUID()
        let pair = BilingualTranscript.typed("Guten Morgen", other: "en-GB")
        let start = LivePacket(id, .interpret, text: "en-GB")
        let result = LivePacket(id, .interpreted, turn: turn, pair: pair)
        #expect(start.valid && !start.addressedToWatch)
        #expect(result.valid && result.addressedToWatch)
        #expect(LiveRoute.local.allows(start) && LiveRoute.local.allows(result))
        #expect(!LiveRoute.openAI.allows(start) && !LiveRoute.openAI.allows(result))
        #expect(try Wire.unpack(LivePacket.self, Wire.pack(result)).pair == pair)
        #expect(try Wire.unpack(RelayReply.self, Wire.pack(RelayReply(id: turn, pair: pair))).pair == pair)
        #expect(!LivePacket(id, .interpret, text: "de-DE").valid)
        #expect(!LivePacket(id, .interpreted, pair: pair).valid)
        #expect(!LivePacket(id, .interpreted, turn: turn, text: "Hallo", pair: pair).valid)
        #expect(!LivePacket(id, .recognized, turn: turn, text: "Hallo", pair: pair).valid)
        #expect(!RelayRequest(kind: .interpret, text: "Hallo", target: "en-GB", cloud: true).valid)
    }

    @Test func rejectsInvalidCandidates() {
        for candidate in [RecognitionCandidate(" "), RecognitionCandidate("test", confidence: -1), RecognitionCandidate("test", confidence: 1.1),
                          RecognitionCandidate(String(repeating: "a", count: 1201))] {
            #expect(!BilingualTranscript(otherLocale: "en-GB", german: candidate, foreign: nil).valid)
        }
        #expect(!BilingualTranscript(otherLocale: "en-GB", german: nil, foreign: nil).valid)
        #expect(!BilingualTranscript.typed("Hallo", other: "fr-FR").valid)
    }

    @Test func pausePreferenceWorksWithoutAMonolingualDraft() {
        #expect(LivePhrasing.interpreterPause(preference: -1) == 360)
        #expect(LivePhrasing.interpreterPause(preference: 0) == 520)
        #expect(LivePhrasing.interpreterPause(preference: 1) == 920)
        #expect(LivePhrasing.interpreterPause(preference: 99) == 520)
    }

    @Test func translatorDoesNotTreatOrdinaryWordsAsCommands() {
        #expect(!LivePhrasing.endsInterpretation("Stop"))
        #expect(!LivePhrasing.endsInterpretation("Schluss!"))
        #expect(LivePhrasing.endsInterpretation("Lumi, stopp!"))
        #expect(LivePhrasing.endsInterpretation("Lumi stop."))
    }

    @Test func localLiveCanSkipTheEchoFilter() {
        var filtered = LiveInputMode(route: .local, preferEcho: true)
        #expect(filtered.useEcho)
        #expect(filtered.retryWithoutEcho() == true)
        #expect(!filtered.useEcho)
        #expect(filtered.retryWithoutEcho() == false)
        var simple = LiveInputMode(route: .local, preferEcho: false)
        #expect(!simple.useEcho)
        #expect(simple.retryWithoutEcho() == false)
        var remote = LiveInputMode(route: .openAI, preferEcho: false)
        #expect(remote.useEcho)
        #expect(remote.retryWithoutEcho() == false)
    }

    @Test func dimmingIsNotDismissal() {
        #expect(LiveVisibility.resolve(active: true, dimmed: false, background: false) == .awake)
        #expect(LiveVisibility.resolve(active: true, dimmed: true, background: false) == .lowered)
        #expect(LiveVisibility.resolve(active: false, dimmed: false, background: false) == .lowered)
        #expect(LiveVisibility.resolve(active: false, dimmed: true, background: true) == .background)
        for route in [LiveRoute.local, .openAI] {
            for consent in [false, true] {
                for connected in [false, true] {
                    #expect(!LiveVisibility.background.permits(route, optedIn: consent, connected: connected))
                    #expect(LiveVisibility.lowered.permits(route, optedIn: consent, connected: connected)
                            == (route == .local && consent && connected))
                }
            }
        }
    }

    @Test func localOptInOnlyExtendsLocalInactivity() {
        #expect(LiveRoute.local.maximumDuration == .seconds(3600))
        #expect(LiveRoute.openAI.maximumDuration == .seconds(600))
        #expect(LiveRoute.local.silenceLimit(longer: false) == .seconds(30))
        #expect(LiveRoute.local.silenceLimit(longer: true) == .seconds(120))
        #expect(LiveRoute.openAI.silenceLimit(longer: true) == .seconds(30))
    }
}
