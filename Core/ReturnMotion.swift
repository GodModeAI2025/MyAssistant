import Foundation

/// Join an authored movement to the *current* idle clock. The quintic has
/// zero velocity and acceleration at both ends, including skipped last ticks.
struct ReturnMotion: Sendable {
    let rest: Double
    let nod: Double
    let tail: Double
    let angle: Double

    init(animal: Companion, time: Double, duration: Double, window: Double = 0.53) {
        let span = min(window, duration * 0.34)
        let remaining = duration - time
        guard span > 0, remaining > 0 else {
            (rest, nod, tail, angle) = (1, 0, 0, 0)
            return
        }
        let p = min(1, max(0, 1 - remaining / span))
        let wave = pow(sin(Double.pi * p), 2)
        rest = Self.ease(p)
        nod = wave * (animal == .bird ? 0.021 : 0.015)
        tail = animal == .squirrel ? -8 * wave * sin(1.6 * .pi * p) : 0
        angle = wave * (animal == .bird ? -3.1 : 2.2)
    }

    static func ease(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return min(1, max(0, x * x * x * (10 + x * (6 * x - 15))))
    }
}
