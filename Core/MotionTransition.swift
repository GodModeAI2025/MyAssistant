import Foundation

/// Continuous channels for the same articulated figure, including the point
/// on the wire where its feet are planted. Values are fractions of the rig.
struct BodyPose: Equatable, Sendable {
    let face: String
    let form: SIMD8<Double>
    let detail: SIMD2<Double>
    var angle: Double { form[0] }
    var nod: Double { form[1] }
    var tail: Double { form[2] }
    var hop: Double { form[3] }
    var lean: Double { form[4] }
    var squash: Double { form[5] }
    var bob: Double { form[6] }
    var sag: Double { form[7] }
    var listening: Double { detail[1] }

    func moving(to goal: Self, weight: Double, carry: SIMD8<Double>) -> Self {
        guard weight > 0 else { return self }
        guard weight < 1 else { return goal }
        let mix = detail + (goal.detail - detail) * weight
        var next = weight < 0.5 ? face : goal.face
        if mix[0] >= 0.5 || next.hasPrefix("mouth") {
            next = "mouth" + String(Int(min(7, max(0, mix[0])).rounded()))
        }
        return Self(face: next, form: form + (goal.form - form) * weight + carry, detail: mix)
    }
}

struct MotionDrawing: Identifiable, Equatable, Sendable {
    let id: Int
    let sample: MotionSample
    let coverage: Double
    let cue: MotionCue
    let retreat: Double

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.sample == rhs.sample && lhs.coverage == rhs.coverage && lhs.retreat == rhs.retreat
    }
}

struct MotionBlend: Identifiable, Sendable {
    let id: Int
    var cue: MotionCue
    var weight: Double
    var retreat: Double
}

struct MotionPresentation: Sendable {
    let body: BodyPose
    let layers: [MotionBlend]
    let drawings: [MotionDrawing]
    let rigCoverage: Double
    let currentWeight: Double
    var layerCount: Int { layers.count }
    var totalWeight: Double { layers.reduce(0) { $0 + $1.weight } }
}

/// One instance per visible stage. Sampling is synchronous, local to the
/// display timeline. There is no queue of animations or delayed completion
/// that could start an obsolete action after an interruption.
final class MotionTransition {
    private var last: (animal: Companion, cue: MotionCue, clock: Double, frame: MotionPresentation)?
    private var velocity = SIMD8<Double>.zero
    private var carry = SIMD8<Double>.zero
    private var source: BodyPose?
    private var leaving: [MotionBlend] = []
    private var began = 0.0
    private var length = 0.0
    private var serial = 0

    func frame(_ cue: MotionCue, animal: Companion, clock: Double, reduced: Bool = false) -> MotionPresentation {
        let dt = clock - (last?.clock ?? clock)
        if reduced || dt < -0.01 || dt > 1 || last?.animal != animal {
            last = nil
            clear()
        }
        if let previous = last, !cue.continues(previous.cue) {
            // Retarget from the actual presentation, including a half-finished
            // turn, a moving tail and a prop that has not been put away yet.
            source = previous.frame.body
            carry = velocity
            leaving = previous.frame.layers
            began = clock
            length = cue.pose == .speak || cue.pose == .listen ? 0.22 :
                (cue.pose == .shake || previous.cue.pose == .shake ? 0.39 : 0.31)
            serial &+= 1
        }
        let t = length == 0 ? 1 : min(1, max(0, (clock - began) / length))
        let mix = ReturnMotion.ease(t)
        let target = cue.body(animal, clock: clock, reduced: reduced)
        let momentum = carry * (length * t * pow(1 - t, 3))
        let body = source?.moving(to: target, weight: mix, carry: momentum) ?? target
        var layers = [MotionBlend]()
        // A fifth rapid interruption must retain exactly the same first frame.
        // Free one slot over three display ticks. The body already turns towards
        // the new goal during this interval, and the total duration is unchanged.
        let crowded = leaving.count > 3
        let retire = crowded ? leaving.indices.min { leaving[$0].weight < leaving[$1].weight } : nil
        let exit = crowded ? ReturnMotion.ease((clock - began) / 0.05) : 0
        let plateMix = crowded ? ReturnMotion.ease((clock - began - 0.05) / (length - 0.05)) : mix
        let removed = retire.map { leaving[$0].weight * exit } ?? 0
        if plateMix < 1 {
            for (index, origin) in leaving.enumerated() {
                if index == retire && exit >= 1 { continue }
                var old = origin
                if index == retire { old.weight *= 1 - exit }
                old.weight *= (1 - plateMix) / (1 - removed)
                // Decelerate the outgoing drawing without seeking to a remote
                // end frame, even when the pen is mid-stroke.
                let advance = length * (1 - pow(1 - t, 4)) / 4
                old.cue.time = min(origin.cue.time + advance, max(origin.cue.time, origin.cue.duration))
                old.retreat += (1 - old.retreat) * mix
                layers.append(old)
            }
        } else if source != nil {
            clear()
        }
        if plateMix > 0 { layers.append(MotionBlend(id: serial, cue: cue, weight: plateMix, retreat: 0)) }

        // Transparent props extend beyond the next silhouette. Every drawing
        // needs its own absolute contribution, including those back pixels.
        // The view adds premultiplied colours in an isolated group.
        var remaining = 1.0
        var drawings = [MotionDrawing]()
        for layer in layers where layer.cue.pose.hasFrames || layer.cue.pose == .shake {
            let returned = layer.cue.landing(animal, reduced: reduced)?.rest ?? 0
            let amount = layer.weight * (1 - returned)
            guard amount > 0.00001,
                  let sample = layer.cue.picture(animal, reduced: reduced, retiring: layer.retreat > 0) else { continue }
            drawings.append(MotionDrawing(id: layer.id, sample: sample, coverage: amount,
                                          cue: layer.cue, retreat: layer.retreat))
            remaining -= amount
        }
        let result = MotionPresentation(body: body, layers: layers, drawings: drawings,
                                        rigCoverage: max(0, remaining), currentWeight: mix)
        if let last, dt > 0.001 {
            // Bound residual speed independently for head, tail, feet and wire.
            let limits = SIMD8<Double>(60, 0.14, 108, 0.18, 30, 0.13, 0.03, 0.07)
            velocity = (body.form - last.frame.body.form) / dt
            for i in 0..<8 { velocity[i] = min(limits[i], max(-limits[i], velocity[i])) }
        }
        last = (animal, cue, clock, result)
        return result
    }

    private func clear() {
        source = nil
        leaving.removeAll(keepingCapacity: true)
        carry = .zero
        length = 0
        velocity = .zero
    }
}
