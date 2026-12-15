import Foundation
import Testing
@testable import LumiTransport

/// Control frames and hand-written text only. No recognition or audio objects.
@MainActor
struct LocalLiveReplyTests {
    private let id = UUID()
    private let turn = UUID()

    @Test func aPhoneHangupCannotStopALaterOrRemoteCall() throws {
        for reason in [LocalLiveStop.Reason.disabled, .hangUp, .permission] {
            let data = try Wire.pack(LocalLiveStop(stoppedLocalID: id, reason: reason))
            let stop = try Wire.unpack(LocalLiveStop.self, data)
            #expect(stop.applies(to: id, route: .local))
            #expect(!stop.applies(to: nil, route: .local))
            #expect(!stop.applies(to: UUID(), route: .local))
            #expect(!stop.applies(to: id, route: .openAI))
            #expect((try? Wire.unpack(RelayReply.self, data)) == nil)
            #expect((try? Wire.unpack(LivePacket.self, data)) == nil)
        }
    }

    private func read(_ bytes: Data, for request: LivePacket) throws -> LivePacket? {
        try LocalLiveReply.unpack(bytes, id: request.liveID, sequence: request.sequence,
                                  request: request.event, turn: request.turn)
    }

    @Test func liveCheckCannotCarryUserContentOrUseTheCloud() throws {
        let control = LivePacket(id, .check)
        #expect(control.valid && LiveRoute.local.allows(control))
        #expect(!LiveRoute.openAI.allows(control))
        #expect(!LivePacket(id, .check, text: "Test").valid)
        #expect(!LivePacket(id, .check, turn: turn).valid)
        let reply = LocalLiveReply.pack(for: control, event: .ready)
        #expect(try read(reply, for: control)?.event == .ready)
    }

    @Test func startupRequiresExplicitReadyFromTheSameRequest() throws {
        for event in [LivePacket.Event.local, .interpret] {
            let start = LivePacket(id, event, text: event == .local ? "de-DE" : "en-GB")
            let ack = LocalLiveReply.pack(for: start, event: .ready)
            #expect(try read(ack, for: start)?.event == .ready)
            #expect(throws: RelayFailure.self) { try read(Data([1]), for: start) }
            #expect(throws: RelayFailure.self) { try read(ack, for: LivePacket(UUID(), event, text: start.text)) }
            let problem = LocalLiveReply.pack(for: start, event: .problem, text: "Keine Freigabe")
            #expect(try read(problem, for: start)?.text == "Keine Freigabe")
        }
    }

    @Test func repliesCannotBeUsedForAnotherTurnOrAnUnrelatedMessage() throws {
        var request = LivePacket(id, .commit, turn: turn)
        request.sequence = 4
        let result = LocalLiveReply.pack(for: request, event: .recognized, text: "Was ist zwei mal drei?")
        #expect(try read(result, for: request)?.text == "Was ist zwei mal drei?")
        var wrong = LivePacket(id, .commit, turn: UUID())
        wrong.sequence = 4
        #expect(throws: RelayFailure.self) { try read(result, for: wrong) }
        request.sequence += 1
        #expect(throws: RelayFailure.self) { try read(result, for: request) }
        let draft = LocalLiveReply.pack(for: request, event: .partial, text: "Was ist zwei")
        #expect(throws: RelayFailure.self) { try read(draft, for: request) }
        let cloud = LocalLiveReply.pack(for: request, event: .caption, text: "Test")
        #expect(throws: RelayFailure.self) { try read(cloud, for: request) }
    }

    @Test(arguments: [true, false])
    func commitDeliversOneFinalEvenIfThePhoneFinishesFirst(_ phoneFirst: Bool) throws {
        let reply = LocalTurnReply(turn: turn)
        let request = LivePacket(id, .commit, turn: turn)
        var answers: [Data] = []
        reply.update(.partial, "Bau", nil)
        if phoneFirst { reply.update(.recognized, "Baue ein Haus.", nil) }
        reply.commit(request) { answers.append($0) }
        if !phoneFirst { #expect(answers.isEmpty) }
        reply.update(.recognized, "Baue ein Haus.", nil)
        reply.update(.recognized, "Spätere Änderung", nil)
        reply.cancel()
        #expect(answers.count == 1)
        let answer = try #require(answers.first)
        #expect(try read(answer, for: request)?.text == "Baue ein Haus.")
        #expect(!reply.accepting && reply.resolved)
    }

    @Test func cancellingAWaitingTurnReturnsNoCommand() throws {
        let request = LivePacket(id, .commit, turn: turn)
        let reply = LocalTurnReply(turn: turn)
        var answers: [Data] = []
        reply.update(.partial, "Pack ein", nil)
        reply.commit(request) { answers.append($0) }
        reply.cancel()
        reply.update(.recognized, "Pack ein Buch", nil)
        let answer = try #require(answers.first)
        #expect(answers.count == 1)
        #expect(try read(answer, for: request)?.event == .empty)
    }

    @Test func revocationStopsAnOutstandingReply() throws {
        let request = LivePacket(id, .commit, turn: turn)
        let reply = LocalTurnReply(turn: turn)
        var answer: Data?
        reply.commit(request) { answer = $0 }
        reply.cancel(problem: "Zugriff beendet")
        let bytes = try #require(answer)
        #expect(try read(bytes, for: request)?.event == .problem)
        #expect(try read(bytes, for: request)?.text == "Zugriff beendet")
        #expect(try read(Data([1]), for: LivePacket(id, .ping)) == nil)
    }
}
