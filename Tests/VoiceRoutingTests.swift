import Foundation
import Testing
@testable import LumiTransport

/// Pure string and control metadata. Never instantiate either speech engine.
struct VoiceRoutingTests {
    @Test func revisionsRequireExplicitConsent() {
        #expect(VoiceProfile.selected(style: "F1", accepted: nil) == nil)
        #expect(VoiceProfile.selected(style: "F1", accepted: "old") == nil)
        #expect(VoiceProfile.selected(style: "F1", accepted: VoiceProfile.revision) == "F1")
        #expect(VoiceProfile.selected(style: "../F1", accepted: VoiceProfile.revision) == nil)
        #expect(Set(VoiceProfile.styles).count == 10)
    }

    @Test func aRepliedPhraseBelongsToOneSessionAndOnePage() throws {
        let session = UUID()
        let request = VoiceRequest(session: session, style: "F2", text: "Ein Satz.", language: "de-DE", tempo: 0)
        #expect(request.valid)
        #expect(request.allowed(session: session, style: "F2"))
        #expect(!request.allowed(session: UUID(), style: "F2"))
        #expect(!request.allowed(session: session, style: nil))
        #expect(!request.allowed(session: session, style: "M1"))
        let data = try Wire.pack(request)
        #expect(try Wire.unpack(VoiceRequest.self, data).voiceID == request.voiceID)
        #expect((try? Wire.unpack(RelayCancel.self, data)) == nil)
        #expect((try? Wire.unpack(LivePacket.self, data)) == nil)
        #expect((try? Wire.unpack(LiveProbe.self, data)) == nil)
        #expect(request.next(1).valid && request.next(1).text.isEmpty)
        #expect(request.cancel.valid && request.cancel.text.isEmpty)
        #expect(!request.next(VoiceRequest.pageLimit).valid)
        #expect(!request.next(0).valid)
        #expect(!VoiceRequest(session: session, style: "F2", text: "Test", language: "xx", tempo: 0).valid)
        #expect(!VoiceRequest(session: session, style: "F2", text: "Test", language: "en-GB", tempo: 2).valid)
        #expect(!VoiceRequest(session: session, style: "F2", text: String(repeating: "x", count: 129),
                              language: "en-GB", tempo: 0).valid)
    }

    @Test func theTextBudgetIncludesUnicodeAndLanguageTags() throws {
        let source = "Ich grüße dich! Für 42 €? Über 3,5 Prozent. 10 %."
        let slices = VoiceText.segments(source, language: "de-DE")
        let joined = slices.joined(separator: " ").lowercased()
        #expect(joined.contains("zweiundvierzig euro"))
        #expect(joined.contains("drei komma fünf"))
        #expect(joined.contains("zehn prozent"))
        #expect(!joined.contains("42"))
        for locale in ["de-DE", "es-ES", "en-GB"] {
            let parts = VoiceText.segments(String(repeating: "Äpfel, " , count: 40) + "Iñaki! </de> 🐦", language: locale)
            #expect(parts.joined().components(separatedBy: "Äpfel").count == 41)
            #expect(parts.joined().contains("Iñaki"))
            #expect(!parts.joined().contains("<"))
            for part in parts {
                let input = try #require(VoiceText.tagged(part, language: locale))
                #expect(input.hasPrefix("<" + locale.prefix(2) + ">"))
                #expect(input.hasSuffix("</" + locale.prefix(2) + ">"))
                #expect(input.unicodeScalars.count <= 128)
            }
        }
        let long = String(repeating: "ü", count: 230)
        #expect(VoiceText.segments(long, language: "de-DE").joined() == long)
        #expect(VoiceText.segments("  🪶 ", language: "en-GB").isEmpty)
        #expect(VoiceText.tagged("Hola", language: "xx") == nil)
    }
}
