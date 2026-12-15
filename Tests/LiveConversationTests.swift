import Foundation
import Testing
@testable import LumiCore
@testable import LumiTransport

/// Control events and typed sentences only. No microphone, sound, model or service.
struct LiveConversationTests {
    @Test func readinessIsASeparateRequestWithNoConversation() throws {
        let probe = LiveProbe()
        let bytes = try Wire.pack(probe)
        #expect(try Wire.unpack(LiveProbe.self, bytes).checkID == probe.checkID)
        #expect(throws: (any Error).self) { try Wire.unpack(LivePacket.self, bytes) }
        #expect(throws: (any Error).self) { try Wire.unpack(RelayCancel.self, bytes) }
        #expect(throws: (any Error).self) { try Wire.unpack(RelayRequest.self, bytes) }
        let result = LiveReadiness(for: probe, enabled: true, locales: ["en-GB", "en-GB", "x", "de-DE"],
                                   model: true, openAI: false)
        let receipt = try Wire.unpack(LiveReadiness.self, Wire.pack(result))
        #expect(receipt.answers(probe))
        #expect(!receipt.answers(LiveProbe()))
        #expect(receipt.locales == ["de-DE", "en-GB"])
        #expect(receipt.model && !receipt.openAI)
    }

    @Test func disabledRelayDoesNotExposeDeviceCapabilities() throws {
        let probe = LiveProbe()
        let disabled = LiveReadiness(for: probe, enabled: false, locales: LivePacket.languages,
                                     model: true, openAI: true)
        #expect(disabled.answers(probe))
        #expect(disabled.locales.isEmpty)
        #expect(!disabled.model && !disabled.openAI)
        let corrupted = try JSONSerialization.data(withJSONObject: [
            "probeID": probe.checkID.uuidString, "protocolVersion": LiveProbe.version,
            "enabled": false, "locales": ["de-DE"], "model": true, "openAI": false
        ])
        #expect(try !JSONDecoder().decode(LiveReadiness.self, from: corrupted).answers(probe))
    }

    @Test(arguments: [-1, 0, 1])
    func pauseRespectsTheSpeaker(_ preference: Int) {
        let normal = LivePhrasing.pauseMilliseconds("Wie geht es dir", preference: preference)
        let short = LivePhrasing.pauseMilliseconds("Wie geht es dir?", preference: preference)
        let longer = LivePhrasing.pauseMilliseconds("Ich würde gerne ähm", preference: preference)
        #expect(short < normal)
        #expect(normal < longer)
        #expect(LivePhrasing.pauseMilliseconds("und dann,", preference: preference) > normal)
        #expect(LivePhrasing.pauseMilliseconds("because", preference: preference) > normal)
        #expect(LivePhrasing.pauseMilliseconds("una", preference: preference) > normal)
    }

    @Test(arguments: ["Stopp!", "Lumi, stopp.", "Lumi, beende das Gespräch.", "Tschüss, Lumi!", "Stop listening."])
    func deliberateStop(_ phrase: String) {
        #expect(LivePhrasing.endsSession(phrase))
    }

    @Test(arguments: ["Wann kommt der nächste Stopp?", "Was heißt Stopp?", "Bitte nicht das Gespräch beenden", "Was kommt nach Schluss?", ""])
    func noAccidentalStop(_ phrase: String) {
        #expect(!LivePhrasing.endsSession(phrase))
    }

    @Test func spokenNumbersAreOnlyNormalizedForMath() {
        var cards = Cards()
        var assistant = WatchAssistant()
        #expect(assistant.answer("Was sind fünfzehn Prozent von achtzig?", cards: &cards)?.text == "Das ergibt 12.")
        #expect(assistant.answer("Und mal drei?", cards: &cards)?.text == "Das ergibt 36.")
        #expect(assistant.answer("Und geteilt durch vier?", cards: &cards)?.text == "Das ergibt 9.")
        #expect(assistant.answer("Wie spät ist es mal wieder?", cards: &cards) == nil)
        _ = assistant.answer("Pack zwei Paar Socken ein", cards: &cards)
        #expect(cards.packing.first?.lowercased() == "zwei paar socken")
    }

    @Test func oldOrDuplicatePacketsCannotStartAnotherTurn() throws {
        let id = UUID()
        var sequence = LiveSequence(id)
        let packet = LivePacket(id, .local, text: "de-DE")
        let bytes = try Wire.pack(packet)
        #expect(try Wire.unpack(LivePacket.self, bytes).event == .local)
        #expect(throws: (any Error).self) { try Wire.unpack(RelayCancel.self, bytes) }
        #expect(sequence.receive(LivePacket(UUID(), .close)) == .stale)
        #expect(sequence.receive(packet) == .accept)
        #expect(sequence.receive(packet) == .stale)
        var future = LivePacket(id, .ping)
        future.sequence = 2
        #expect(sequence.receive(future) == .gap)
        #expect(sequence.next == 1)
        future.sequence = 1
        #expect(sequence.receive(future) == .accept)
    }

    @Test func localAndCloudAreSeparateSessions() {
        let id = UUID()
        let cloud = LivePacket(id, .openAI, text: "bird")
        #expect(cloud.valid && !cloud.addressedToWatch)
        #expect(!LiveRoute.local.allows(cloud))
        #expect(!LiveRoute.local.allows(LivePacket(id, .output)))
        #expect(!LiveRoute.openAI.allows(LivePacket(id, .recognized, turn: UUID(), text: "Test")))
        #expect(!LivePacket(id, .openAI, text: "custom-model").valid)
        #expect(!LivePacket(id, .local, text: "invalid").valid)
        #expect(!LivePacket(id, .commit).valid)
        #expect(!LivePacket(id, .close, text: "private").valid)
        #expect(!LivePacket(id, .interrupt, milliseconds: -1).valid)
        #expect(!LivePacket(id, .partial, turn: UUID(), text: String(repeating: "a", count: 1201)).valid)
    }

    @Test func interruptionClampsTimeToTheMatchingResponse() {
        var reply = LiveResponse(id: "r1")
        let accepted = reply.noteOutput(item: "first", index: 0, frames: 24_000)
        let otherItem = reply.noteOutput(item: "second", index: 0, frames: 24_000)
        let otherPart = reply.noteOutput(item: "first", index: 1, frames: 120)
        #expect(accepted)
        #expect(!otherItem)
        #expect(!otherPart)
        #expect(reply.audibleMilliseconds(24_000) == 1_000)
        #expect(reply.audibleMilliseconds(-8) == 0)
        #expect(reply.audibleMilliseconds(641) == 641)
        reply.complete = true
        let late = reply.noteOutput(item: "first", index: 0, frames: 12)
        #expect(!late)
    }

    @Test func interruptBeforeResponseSuppressesLateRepliesUntilTheNextUtterance() {
        var input = LiveRemoteInput()
        #expect(!input.acceptsResponse)
        input.onset(muted: false)
        #expect(input.acceptsResponse)
        input.discard()
        #expect(!input.acceptsResponse)
        input.onset(muted: true)
        #expect(!input.acceptsResponse)
        input.onset(muted: false)
        #expect(input.acceptsResponse)
        #expect(!LivePacket(UUID(), .interrupt).valid)
    }

    @Test func voiceConfigurationHasNoHistoryOrActions() throws {
        let value = try RealtimeEvents.configure(animal: "squirrel")
        let root = try #require(JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any])
        #expect(root["type"] as? String == "session.update")
        let session = try #require(root["session"] as? [String: Any])
        #expect((session["instructions"] as? String)?.contains("Eichhörnchen") == true)
        #expect((session["tools"] as? [Any])?.isEmpty == true)
        #expect(session["history"] == nil)
        let config = try #require(session["audio"] as? [String: Any])
        let input = try #require(config["input"] as? [String: Any])
        let detector = try #require(input["turn_detection"] as? [String: Any])
        #expect(detector["type"] as? String == "semantic_vad")
        #expect(detector["interrupt_response"] as? Bool == true)
    }

    @Test func captionsKeepTheFirstAndLastWordsWithoutSendingEveryCharacter() {
        let start = ContinuousClock.now
        var feed = LiveCaptions()
        #expect(feed.update(delta: "Dein", now: start) == "Dein")
        #expect(feed.update(delta: " erster", now: start + .milliseconds(30)) == nil)
        #expect(feed.update(delta: " Satz", now: start + .milliseconds(160)) == "Dein erster Satz")
        #expect(feed.update(delta: ".", now: start + .milliseconds(200)) == nil)
        #expect(feed.update(final: true, now: start + .milliseconds(206)) == "Dein erster Satz.")
        #expect(feed.update(transcript: "Ein Satz.", final: true) == "Ein Satz.")
        #expect(feed.update(final: true) == nil)
    }

    @Test func cancellationAndTruncationAreOrdered() throws {
        var response = LiveResponse(id: "old")
        let next = try RealtimeEvents.interruption(response, milliseconds: 300, autoCancelled: false)
        #expect(next.count == 1 && next[0].contains("response.cancel"))
        _ = response.noteOutput(item: "current", index: 0, frames: 48000)
        let manual = try RealtimeEvents.interruption(response, milliseconds: 424, autoCancelled: false)
        #expect(manual.count == 2 && manual[0].contains("response.cancel"))
        let automatic = try RealtimeEvents.interruption(response, milliseconds: 424, autoCancelled: true)
        #expect(automatic.count == 1)
        let tail = try #require(automatic.first)
        let trim = try #require(JSONSerialization.jsonObject(with: Data(tail.utf8)) as? [String: Any])
        #expect(trim["type"] as? String == "conversation.item.truncate")
        #expect(trim["item_id"] as? String == "current")
        #expect(trim["audio_end_ms"] as? Int == 424)
        response.complete = true
        let queued = try RealtimeEvents.interruption(response, milliseconds: 63, autoCancelled: false)
        #expect(queued.count == 1 && queued[0].contains("conversation.item.truncate"))
    }
}
