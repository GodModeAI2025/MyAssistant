import Foundation
import Testing
@testable import LumiCore

struct MotionTransitionTests {
    private static let all = Act.allCases.map(Performance.activity) +
        Feeling.allCases.map(Performance.mood) + ShakeSegment.allCases.map(Performance.shake)

    private func cue(_ act: Performance, _ seconds: Double, take: Int = 0) -> MotionCue {
        MotionCue(performance: act, time: seconds, variant: take)
    }

    /// Check the visible state before and at the handoff, not just the end
    /// value. Same-state restarts and every interruption are intentional.
    @Test(arguments: Companion.allCases)
    func everySourceCanMoveDirectlyToEveryDestination(_ animal: Companion) {
        #expect(Self.all.count == 21)
        var transitions = 0
        for origin in Self.all {
            for target in Self.all {
                let path = MotionTransition()
                let source = cue(origin, origin.duration * 0.47)
                let before = path.frame(source, animal: animal, clock: 10)
                let start = path.frame(cue(target, 0), animal: animal, clock: 10)
                #expect(start.body == before.body)
                #expect(start.drawings == before.drawings)
                let mid = path.frame(cue(target, 0.12), animal: animal, clock: 10.12)
                #expect(mid.currentWeight > 0 && mid.currentWeight < 1)
                #expect(mid.totalWeight > 0.99999 && mid.totalWeight < 1.00001)
                let displayed = mid.drawings.reduce(mid.rigCoverage) { $0 + $1.coverage }
                #expect(abs(displayed - 1) < 0.000001)
                let end = path.frame(cue(target, 0.5), animal: animal, clock: 10.5)
                let only = MotionTransition().frame(cue(target, 0.5), animal: animal, clock: 10.5)
                #expect(end.body == only.body && end.currentWeight == 1)
                #expect(end.drawings.map(\.sample) == only.drawings.map(\.sample))
                transitions += 1
            }
        }
        #expect(transitions == 441)
    }

    @Test(arguments: Companion.allCases)
    func interruptionsStartAtTheVisiblePoseAndNeverAccumulateViews(_ animal: Companion) {
        let path = MotionTransition()
        var t = 20.0
        var state = path.frame(cue(.mood(.happy), 0.84), animal: animal, clock: t)
        for act in Self.all.reversed() {
            let switchFrame = path.frame(cue(act, 0, take: 2), animal: animal, clock: t)
            #expect(abs(switchFrame.body.angle - state.body.angle) < 0.02)
            #expect(abs(switchFrame.body.hop - state.body.hop) < 0.0002)
            t += 0.085
            state = path.frame(cue(act, 0.085, take: 2), animal: animal, clock: t)
            #expect(state.drawings.count <= 4 && state.layerCount <= 4)
            #expect(abs(1 - state.totalWeight) < 0.00001)
        }
        let direct = path.frame(cue(.activity(.listen), 0.3), animal: animal, clock: t + 0.01, reduced: true)
        #expect(direct.layerCount == 1 && direct.currentWeight == 1)
    }

    @Test(arguments: Companion.allCases)
    func aFifthConsecutiveTargetCannotDropAVisibleDrawingInOneFrame(_ animal: Companion) {
        let run = MotionTransition()
        let order: [Act] = [.read, .count, .write, .build, .joy, .think, .read, .build]
        var now = 15.0
        var state = run.frame(cue(.activity(.joy), 0.84), animal: animal, clock: now)
        for act in order {
            let switchFrame = run.frame(cue(.activity(act), 0), animal: animal, clock: now)
            #expect(switchFrame.drawings == state.drawings)
            #expect(switchFrame.body == state.body)
            for i in 1...6 {
                let elapsed = Double(i) / 60
                state = run.frame(cue(.activity(act), elapsed), animal: animal, clock: now + elapsed)
                #expect(state.layerCount <= 4 && state.drawings.count <= 4)
                #expect(abs(1 - state.totalWeight) < 0.00001)
            }
            now += 0.1
        }
        let end = run.frame(cue(.activity(.build), 0.43), animal: animal, clock: now + 0.33)
        #expect(end.drawings.count == 1 && end.drawings.first?.sample.track.pose == .build)
    }

    @Test(arguments: Companion.allCases)
    func allPerformancesSettleOnTheSameLivePerch(_ animal: Companion) {
        for act in Self.all {
            let end = MotionTransition().frame(cue(act, act.duration), animal: animal, clock: 21.7)
            let idle = MotionTransition().frame(cue(.activity(.idle), 1), animal: animal, clock: 21.7)
            #expect(end.body == idle.body)
            #expect(end.drawings.isEmpty)
        }
    }

    @Test(arguments: Companion.allCases)
    func shakeAndTaskRespectFrontToBackOrderInBothDirections(_ animal: Companion) {
        for reverse in [true, false] {
            let from: Performance = reverse ? .shake(.flip) : .activity(.write)
            let to: Performance = reverse ? .activity(.write) : .shake(.flip)
            let path = MotionTransition()
            _ = path.frame(cue(from, 1.18), animal: animal, clock: 10)
            _ = path.frame(cue(to, 0), animal: animal, clock: 10)
            let mid = path.frame(cue(to, 0.195), animal: animal, clock: 10.195)
            #expect(mid.drawings.map(\.sample.track.pose) == (reverse ? [.shake, .write] : [.write, .shake]))
            #expect(abs((mid.drawings.last?.coverage ?? 0) - 0.5) < 0.000001)
            #expect(mid.drawings.first?.sample.window.count == 1)
            #expect(mid.drawings.last?.sample.window.count == MotionSample.capacity)
        }
    }

    @Test(arguments: Companion.allCases)
    func transparentPropsFadeEvenOutsideTheNewSilhouette(_ animal: Companion) {
        let path = MotionTransition()
        _ = path.frame(cue(.activity(.read), 1.53), animal: animal, clock: 10)
        _ = path.frame(cue(.activity(.build), 0), animal: animal, clock: 10)
        let half = path.frame(cue(.activity(.build), 0.155), animal: animal, clock: 10.155)
        // The book extends beyond the blocks. At a transparent destination pixel
        // source-over with the old pose still opaque would leave the book intact.
        #expect(half.drawings.count == 2)
        #expect(half.drawings.allSatisfy { abs($0.coverage - 0.5) < 0.000001 })
        let changed = path.frame(cue(.shake(.sneeze), 0), animal: animal, clock: 10.155)
        #expect(changed.drawings == half.drawings)
        var previous = 0.5
        for i in 1...23 {
            let time = Double(i) / 60
            let sample = path.frame(cue(.shake(.sneeze), time), animal: animal, clock: 10.155 + time)
            let book = sample.drawings.first { $0.sample.track.pose == .read }?.coverage ?? 0
            #expect(book <= previous + 0.000001)
            previous = book
        }
        #expect(previous < 0.001)
    }

    @Test func aRapidSwitchOutOfARealListeningPoseNeverRestartsFromIdle() {
        let path = MotionTransition()
        let source = MotionCue(pose: .listen, duration: 1.3, time: 4.82)
        let before = path.frame(source, animal: .bird, clock: 11)
        let speak = MotionCue(pose: .speak, duration: 1.3, time: 0, amplitude: 0.84)
        let start = path.frame(speak, animal: .bird, clock: 11)
        #expect(start.body.listening == 1 && start.body == before.body)
        let mid = path.frame(speak, animal: .bird, clock: 11.11)
        #expect(mid.body.listening > 0 && mid.body.listening < 1)
        let again = path.frame(cue(.mood(.curious), 0), animal: .bird, clock: 11.11)
        #expect(again.body == mid.body)
    }
}
