import Foundation

/// A timed act and a live pose use the same presentation. Only a timed act
/// releases the jaw or listening angle on its own.
struct MotionCue: Sendable {
    let pose: Pose
    let performance: Performance?
    let duration: Double
    var time: Double
    let amplitude: Double
    let variant: Int
    let timed: Bool
    var homeShake = false

    init(pose: Pose, duration: Double, time: Double, amplitude: Double = 0, timed: Bool = false) {
        self.pose = pose
        self.duration = max(0.01, duration)
        self.time = max(0, time)
        self.amplitude = min(1, max(0, amplitude))
        self.performance = nil
        self.variant = 0
        self.timed = timed
    }

    init(performance: Performance, time: Double, variant: Int = 0) {
        self.performance = performance
        self.variant = variant
        self.timed = true
        duration = performance.duration
        self.time = max(0, min(time, duration))
        switch performance {
        case .activity(let act): pose = act.pose
        case .mood: pose = .idle
        case .shake: pose = .shake
        }
        amplitude = pose == .speak ? abs(sin(16 * time)) * max(0, sin(4 * time + 0.3)) : 0
    }

    var feeling: Feeling? {
        if case .mood(let value) = performance { return value }
        return nil
    }

    var shakeTime: Double {
        let start: Double
        if case .shake(let segment) = performance { start = segment.start }
        else { start = 0 }
        return start + min(time, duration - 0.001)
    }

    var shakeScene: Int {
        min(3, ShakeSegment.bounds.lastIndex(where: { $0 <= shakeTime }) ?? 0)
    }

    func continues(_ last: MotionCue) -> Bool {
        pose == last.pose && performance == last.performance && variant == last.variant &&
            homeShake == last.homeShake && timed == last.timed && time + 0.045 >= last.time
    }

    func landing(_ animal: Companion, reduced: Bool) -> ReturnMotion? {
        guard !reduced else { return nil }
        let window: Double
        if pose.hasFrames {
            window = max(0.13, duration * Double(Pose.exitCount - 5) / Double(pose.sampleCount))
        } else if pose == .shake { window = 0.59 }
        else if feeling != nil { window = 0.62 }
        else if timed && (pose == .listen || pose == .speak) { window = 0.53 }
        else { return nil }
        return ReturnMotion(animal: animal, time: time, duration: duration, window: window)
    }

    func picture(_ animal: Companion, reduced: Bool, retiring: Bool = false) -> MotionSample? {
        if pose == .shake {
            let still = [1.73, 6.92, 11.74, 17.48][shakeScene]
            return MotionSample(animal: animal, pose: .shake, time: reduced ? still : shakeTime,
                                duration: 19.2, fixed: reduced || retiring)
        }
        guard pose.hasFrames else { return nil }
        let still = duration * (pose == .joy ? 0.28 : 0.60)
        return MotionSample(animal: animal, pose: pose, time: reduced ? still : time, duration: duration, fixed: reduced || retiring)
    }

    /// The idle rhythm belongs to the stage, not to an individual clip.
    func body(_ animal: Companion, clock: Double, reduced: Bool) -> BodyPose {
        let landing = landing(animal, reduced: reduced)
        let release = landing?.rest ?? 0
        if release >= 1 {
            return MotionCue(pose: .idle, duration: 1, time: 0).body(animal, clock: clock, reduced: reduced)
        }
        let expression = feeling.map { Expression(feeling: $0, animal: animal, seconds: time,
                                                  variant: variant, reduced: reduced) }
        let t = reduced ? 0 : clock
        let engagement = reduced ? 1 : (1 - release)
        let listen = pose == .listen ? engagement : 0
        let speak = pose == .speak && !reduced ? engagement : 0
        let rhythm = animal == .squirrel ? 1.13 : 0.97
        let glance = t * rhythm + 0.86 * sin(t * 0.27) + 0.38 * sin(t * 0.41)
        let drift = 3.5 * sin(t * 1.77) + 2.2 * sin(t * 2.32)
        let curious = 8.4 * pow(max(0, sin(glance * 1.17)), 7) * sin(glance * 0.43)
        let listeningTilt = reduced ? 10 : 12 + 5.5 * sin(time * 2.03)
        let neutral = drift + curious * (1 - listen - speak)
        let angle = neutral + listeningTilt * listen + (-4 + amplitude * 2.4) * speak
        let tail = reduced ? 1 : 3 + 4.2 * sin(t * 2.54) + 2.7 * sin(t * 3.27) +
            7 * pow(max(0, sin(t * 1.64)), 12) - angle * 0.22
        let nod = 0.004 * sin(t * 3.75) * (1 - listen) + 0.016 * amplitude * speak +
            (reduced ? 0 : listen * 0.028 * pow(max(0, sin(time * 5.5 - 2.6)), 6))
        let lifted = !reduced && pose == .joy ? 0.031 * exp(-pow((time / duration - 0.26) / 0.11, 2)) : 0
        let eyes = idleFace(glance, reduced: reduced, listen: listen, speak: speak)
        let face = release > 0.88 ? eyes : expression?.face ?? eyes
        let open = face.hasPrefix("mouth") ? Double(face.dropFirst(5)) ?? 0 : 0
        return BodyPose(
            face: face,
            form: SIMD8(angle + (expression?.angle ?? 0) + (landing?.angle ?? 0),
                        nod + (expression?.nod ?? 0) + (landing?.nod ?? 0),
                        tail + (expression?.tail ?? 0) + (landing?.tail ?? 0),
                        expression?.hop ?? 0, expression?.lean ?? 0, expression?.squash ?? 0,
                        sin(t * 2.76) * 0.006 + sin(t * 1.94) * 0.003, 0.004 * sin(t * 2.45) - lifted),
            detail: SIMD2(open, listen))
    }

    private func idleFace(_ timeOfDay: Double, reduced: Bool, listen: Double, speak: Double) -> String {
        if reduced { return "mouth0" }
        let cycle = timeOfDay.truncatingRemainder(dividingBy: 8.67)
        let second = sin(timeOfDay * 0.18) > 0 ? abs(cycle - 6.17) : .infinity
        let blink = min(abs(cycle - 1.89), abs(cycle - 5.84), second)
        if blink < 0.061 { return "blink" }
        if blink < 0.112 { return "drowsy" }
        if speak > 0.05 { return "mouth" + String(Int((amplitude * 7 * speak).rounded())) }
        if listen > 0.1 { return time < 0.55 ? "left" : "kind" }
        let right = sin(timeOfDay * 0.23) > 0
        if (2.34...3.23).contains(cycle) { return right ? "right" : "left" }
        if (6.45...7.76).contains(cycle) { return right ? "kind" : "right" }
        return "mouth0"
    }
}
