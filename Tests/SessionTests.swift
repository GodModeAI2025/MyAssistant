import Foundation
import Testing
@testable import LumiCore

struct SessionTests {
    var session = Session()
    let dialogue = LocalDialogue()

    @Test mutating func `Timer and playback completion consume a cue only once`() {
        session.start(.talk, from: dialogue)
        let token = session.generation
        let accepted = session.advance(token)
        let duplicate = session.advance(token, success: false)
        #expect(accepted)
        #expect(!duplicate)
        #expect(session.status == .running)
        #expect(session.index == 1)
        #expect(session.current?.pose == .think)
    }

    @Test mutating func `Pause and replay keep the cue but invalidate its completion`() {
        session.start(.english, from: dialogue)
        let token = session.generation
        let cue = session.current
        session.pause()
        let whilePaused = session.advance(session.generation)
        #expect(!whilePaused)
        #expect(session.status == .paused)
        session.replay()
        let delayed = session.advance(token)
        #expect(!delayed)
        #expect(session.status == .running)
        #expect(session.current == cue)
    }

    @Test(arguments: [true, false])
    mutating func `Stopping and restarting ignore late events`(success: Bool) {
        session.start(.london, from: dialogue)
        let token = session.generation
        session.reset()
        let stopped = session.advance(token, success: success)
        #expect(!stopped)
        #expect(session.status == .home)
        #expect(session.current == nil)
        session.start(.spanish, from: dialogue)
        let restarted = session.advance(token, success: success)
        #expect(!restarted)
        #expect(session.status == .running)
        #expect(session.current?.sound == "es0")
    }

    @Test mutating func `An interrupted answer can be retried without skipping a phrase`() {
        session.start(.english, from: dialogue)
        session.advance(session.generation)
        let token = session.generation
        session.advance(token, success: false)
        #expect(session.status == .failed)
        #expect(session.current?.sound == "en1")
        session.replay()
        session.advance(token)
        #expect(session.current?.sound == "en1")
        session.advance(session.generation)
        #expect(session.current?.sound == "en2")
    }

    @Test mutating func `An empty source cannot start or replay a cue`() {
        struct Empty: DialogueSource {
            func cues(for example: Example) -> [Cue] { [] }
        }
        session.start(.talk, from: Empty())
        session.replay()
        #expect(session.status == .failed)
        #expect(session.current == nil)
        #expect(!session.canContinue)
    }

    @Test mutating func `Interrupting the packing answer preserves two entries and adds one adapter`() throws {
        var cards = Cards()
        session.start(.london, from: dialogue)
        session.advance(session.generation)
        session.advance(session.generation)
        let answer = try #require(session.current)
        #expect(answer.sound == "pack")
        cards.append(answer.additions)
        #expect(cards.packing == ["Pass", "Ladekabel"])
        cards.check("Pass")

        let token = session.generation
        session.advance(token) // The user cuts off the spoken question.
        session.advance(token, success: false) // Late audio callback.
        #expect(session.current?.text == "Und den Adapter.")
        session.advance(session.generation)
        #expect(session.current?.pose == .write)
        session.advance(session.generation)
        let reply = try #require(session.current)
        #expect(reply.sound == "adapter")
        cards.append(reply.additions)
        session.replay()
        cards.append(try #require(session.current).additions)
        #expect(cards.packing == ["Pass", "Ladekabel", "Adapter"])
        #expect(cards.checked == ["Pass"])
        cards.check("Pass")
        cards.check("Unbekannt")
        #expect(cards.checked.isEmpty)
    }

    @Test mutating func `A finished example stays finished until replay`() {
        session.start(.greeting, from: dialogue)
        session.advance(session.generation)
        let extra = session.advance(session.generation)
        #expect(!extra)
        #expect(session.status == .finished)
        #expect(!session.canContinue)
        #expect(session.progress == 1)
        session.replay()
        #expect(session.status == .running)
        #expect(session.current?.pose == .joy)
    }
}

struct ShakeDetectorTests {
    var detector = ShakeDetector()

    @Test(arguments: [[2.6, 0, 0], [0, 2.6, 0], [0, 0, 2.6], [1.5, 1.5, 1.5]])
    mutating func `Two reversals trigger once then require a fresh sequence`(axis: [Double]) {
        let times = [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 3.3, 3.4, 3.5]
        let fires = times.indices.filter { i in
            let sign = i.isMultiple(of: 2) ? 1.0 : -1.0
            return detector.sample(at: times[i], x: sign * axis[0], y: sign * axis[1], z: sign * axis[2])
        }
        #expect(fires == [2, 8])
    }

    @Test(arguments: [
        [2.8, 2.8, 2.8], [2.8, 0, 0], [2.1, -2.1, 2.1]
    ])
    mutating func `Steady movement isolated impulses and small motions are ignored`(samples: [Double]) {
        let hits = samples.indices.map { detector.sample(at: Double($0) * 0.1, x: samples[$0], y: 0, z: 0) }
        #expect(!hits.contains(true))
    }

    @Test(arguments: [0.03, 0.4])
    mutating func `Reversals outside the timing window are ignored`(interval: Double) {
        let result = [3.0, -3.0, 3.0].enumerated().map {
            detector.sample(at: Double($0.offset) * interval, x: $0.element, y: 0, z: 0)
        }
        #expect(!result.contains(true))
    }
}
