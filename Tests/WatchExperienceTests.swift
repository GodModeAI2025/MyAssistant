import Foundation
import Testing
@testable import LumiCore
@testable import LumiTransport

/// No device APIs. Use only reported locale names, text and synthetic times.
struct WatchExperienceTests {
    @Test func regionalSpeechPacksKeepTheWatchInterpreterAvailable() throws {
        let probe = LiveProbe()
        let status = LiveReadiness(for: probe, enabled: true, locales: ["de_DE", "en-US", "es-MX", "en-CA", "fr-FR"],
                                   model: false, openAI: false)
        #expect(status.answers(probe))
        #expect(status.locales == ["de-DE", "en-GB", "es-ES"])
        #expect(try Wire.unpack(LiveReadiness.self, Wire.pack(status)).locales == LivePacket.languages)
    }

    @Test func aSingleAvailableInputStillTranslatesInThatDirection() {
        #expect(InterpreterInput(other: "en-GB", installed: ["en-US", "de-AT"]) == .automatic)
        #expect(InterpreterInput(other: "en-GB", installed: ["de-CH", "es-ES"]) == .german)
        #expect(InterpreterInput(other: "es-ES", installed: ["es-MX"]) == .other)
        #expect(InterpreterInput(other: "es-ES", installed: ["fr-FR", "en-GB"]) == .missing)
        #expect(InterpreterInput(other: "de-DE", installed: ["de-DE"]) == .missing)
        #expect(InterpreterInput(other: "en-GB", installed: nil) == .automatic)
        #expect(OfflineLocale.candidates(for: "en-GB", installed: ["en_US", "fr-FR", "en-GB", "en-AU"]).first == "en-GB")
        #expect(OfflineLocale.candidates(for: "en-GB", installed: ["en_US", "es-MX", "en-AU"]).first == "en_US")
    }

    @Test func animationEndsInTheMovingRestPoseWithoutAJump() {
        for animal in Companion.allCases {
            for length in [0.68, 1.24, 2.98, 3.75, 4.8] {
                let samples = (0...200).map {
                    ReturnMotion(animal: animal, time: length * Double($0) / 200, duration: length)
                }
                #expect(samples[0].rest == 0)
                #expect(samples[130].rest == 0)
                #expect(samples[200].rest == 1)
                #expect(samples[199].rest > 0.99)
                #expect(samples[200].nod == 0 && samples[200].tail == 0)
                #expect(samples.map(\.rest) == samples.map(\.rest).sorted())
                #expect(samples.contains { $0.nod > 0.005 })
                #expect(samples.contains { abs($0.tail) > 1 } == (animal == .squirrel))
            }
        }
        let lengths = [Pose.read:81, .write:84, .build:93, .think:74, .joy:74, .count:74]
        for (pose, original) in lengths {
            #expect(pose.sampleCount == original + 16)
        }
    }
}
