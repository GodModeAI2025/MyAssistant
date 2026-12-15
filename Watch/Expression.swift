import SwiftUI

enum Feeling: String, CaseIterable, Identifiable {
    case happy, curious, surprised, angry, disgusted, sad, shy, tired

    var id: String { rawValue }

    var title: String {
        switch self {
        case .happy: String(localized: "Freude")
        case .curious: String(localized: "Neugier")
        case .surprised: String(localized: "Überraschung")
        case .angry: String(localized: "Wut")
        case .disgusted: String(localized: "Abneigung")
        case .sad: String(localized: "Traurigkeit")
        case .shy: String(localized: "Schüchternheit")
        case .tired: String(localized: "Müdigkeit")
        }
    }

    var icon: String {
        switch self {
        case .happy: "heart.fill"
        case .curious: "questionmark.bubble.fill"
        case .surprised: "sparkles"
        case .angry: "flame.fill"
        case .disgusted: "wind"
        case .sad: "drop.fill"
        case .shy: "eye.slash.fill"
        case .tired: "moon.zzz.fill"
        }
    }

    /// Only match a complete request to perform. Never infer the speaker's mood.
    static func requested(by text: String) -> Feeling? {
        var words = text.lowercased().split { $0.isWhitespace || $0.isPunctuation }
        words.removeAll { $0 == "bitte" || $0 == "mal" }
        if words.first == "hey" { words.removeFirst() }
        if words.first == "lumi" { words.removeFirst() }
        if words.count >= 2, words[0] == "kannst", words[1] == "du" {
            words.removeFirst(2)
            let verbs: [Substring] = ["zeigen", "schauen", "gucken", "spielen"]
            guard let verb = words.popLast(), verbs.contains(verb)
            else { return nil }
            words.insert(verb, at: 0)
        }
        guard let mood = words.popLast() else { return nil }
        guard let command = words.first else { return nil }
        switch command {
        case "zeig", "zeige", "zeigen", "spiel", "spiele", "spielen":
            words.removeFirst()
            if words.first == "mir" { words.removeFirst() }
            if words.first == "deine" || words.first == "deinen" { words.removeFirst() }
        case "schau", "schaue", "schauen", "guck", "gucke", "gucken", "sei":
            words.removeFirst()
        default:
            return nil
        }
        guard words.isEmpty else { return nil }
        switch mood {
        case "freude", "fröhlich", "froh", "glücklich", "fröhlichkeit", "freudig": return .happy
        case "neugier", "neugierig", "neugierde": return .curious
        case "überraschung", "überrascht", "erstaunt", "staunen": return .surprised
        case "wut", "wütend", "ärger", "ärgerlich", "sauer", "zornig": return .angry
        case "abneigung", "hass", "ekel", "angewidert", "angeekelt": return .disgusted
        case "traurigkeit", "traurig", "trauer", "betrübt": return .sad
        case "schüchternheit", "schüchtern", "verlegen", "verlegenheit": return .shy
        case "müdigkeit", "müde", "schläfrig", "verschlafen": return .tired
        default: return nil
        }
    }
}

/// One shared, deterministic clock for the head, body, tail and drawn accents.
private struct Beat {
    let t: Double
    let side: Double
    let take: Int
    let squirrel: Bool

    init(_ animal: Companion, _ seconds: Double, _ variant: Int, _ reduced: Bool) {
        squirrel = animal == .squirrel
        take = (variant % 3 + 3) % 3
        side = take == 1 ? 1 : -1
        let time = max(0, min(seconds, Expression.duration))
        let offset = (squirrel ? 0.065 : 0) + (take == 1 ? -0.10 : take == 2 ? 0.09 : 0)
        t = reduced ? 0.9 : time + offset * sin(.pi * time / Expression.duration)
    }

    func rise(_ a: Double, _ b: Double) -> Double {
        let x = min(1, max(0, (t - a) / (b - a)))
        return x * x * (3 - 2 * x)
    }

    func hold(_ start: Double, _ peak: Double, _ release: Double, _ end: Double) -> Double {
        rise(start, peak) * (1 - rise(release, end))
    }

    func pulse(_ start: Double, _ peak: Double, _ end: Double) -> Double {
        hold(start, peak, peak, end)
    }

    func jump(_ start: Double, _ end: Double) -> Double {
        let x = min(1, max(0, (t - start) / (end - start)))
        return x * (1 - x) * 4
    }
}

struct Expression {
    static let duration = 3.2
    private(set) var face = "mouth0"
    private(set) var angle = 0.0
    private(set) var nod = 0.0
    private(set) var tail = 0.0
    private(set) var hop = 0.0
    private(set) var lean = 0.0
    private(set) var squash = 0.0

    /// A repeated tap starts from the actual pose, even midway through a jump.
    func entering(from previous: Self?, seconds: Double) -> Self {
        guard let previous, seconds < 0.18 else { return self }
        let x = max(0, seconds / 0.18)
        let weight = x * x * (3 - 2 * x)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * weight }
        var result = self
        result.angle = mix(previous.angle, angle)
        result.nod = mix(previous.nod, nod)
        result.tail = mix(previous.tail, tail)
        result.hop = mix(previous.hop, hop)
        result.lean = mix(previous.lean, lean)
        result.squash = mix(previous.squash, squash)
        if weight < 0.48 { result.face = previous.face }
        return result
    }

    init(feeling: Feeling, animal: Companion, seconds: Double, variant: Int, reduced: Bool) {
        let b = Beat(animal, seconds, variant, reduced)
        let t = b.t
        guard t > 0, t < Self.duration else { return }
        let look = b.side < 0 ? "left" : "right"
        let away = b.side < 0 ? "right" : "left"
        let prep = b.pulse(0, 0.21, 0.39)
        let pose = b.hold(0.24, 0.63, 2.26, 3.15)
        let echo = b.pulse(1.32, 1.77, 2.41)
        let extra = b.take == 2 ? b.pulse(2.07, 2.29, 2.64) : 0
        let flutter = b.hold(0.4, 0.65, 1.91, 2.75) * sin(11 * (t - 0.46))
        let blink = (0.13..<0.26).contains(t) || (2.64..<2.77).contains(t)
        var flick = 0.0

        switch feeling {
        case .happy:
            let first = b.jump(0.31, b.squirrel ? 0.67 : 0.76)
            let second = b.jump(1.35, 1.71)
            hop = first * 0.055 + second * (b.take == 1 ? 0.042 : 0.027)
            let landing = b.pulse(0.62, 0.78, 1.02) + b.pulse(1.66, 1.77, 2)
            squash = 0.044 * prep + 0.032 * landing - 0.026 * first + 0.021 * b.pulse(1.09, 1.26, 1.39)
            lean = 3.5 * (pose - 1.8 * echo)
            angle = 9 * pose - 15 * echo - 4 * prep + 4 * extra
            nod = 0.022 * landing - 0.009 * pose + 0.005 * flutter
            flick = 8 * flutter + 5 * first - 6 * echo
            let smile = b.hold(0.25, 0.47, 0.68, 1.13) + b.hold(1.21, 1.5, 1.71, 2.13)
            face = smile > 0.07 ? "mouth" + String(Int((smile * 6).rounded())) : "kind"
        case .curious:
            let tilt = b.hold(0.31, 0.58, 1.23, 1.65)
            let peek = b.hold(1.3, 1.67, 2.04, 2.66)
            angle = 15 * tilt - 12 * peek - 4 * prep + 6 * extra
            lean = 4.4 * tilt - 3.7 * peek
            nod = 0.014 * prep - 0.016 * tilt + 0.019 * echo - 0.01 * extra
            squash = 0.014 * prep - 0.02 * tilt + 0.01 * peek
            flick = 8 * b.pulse(0.51, 0.79, 1.34) - 7 * b.pulse(1.59, 1.88, 2.62)
            face = t < 1.28 ? look : t < 1.45 ? "blink" : t < 2.26 ? away : "kind"
        case .surprised:
            let recoil = b.pulse(0.26, 0.48, 1.29)
            let settle = b.pulse(0.67, 0.81, 1.08)
            hop = 0.059 * b.jump(0.29, 0.73)
            squash = 0.045 * prep - 0.037 * recoil + 0.046 * settle - 0.013 * echo
            angle = -10 * recoil + 9 * echo + 4 * extra
            nod = 0.017 * prep - 0.027 * recoil + 0.021 * settle - 0.012 * echo
            lean = -5.7 * recoil + 3.9 * echo
            flick = -10 * recoil + 9 * settle + 4 * flutter
            let gasp = b.hold(0.26, 0.4, 0.98, 1.52) + 0.52 * echo
            face = gasp > 0.06 ? "mouth" + String(Int((min(1, gasp) * 7).rounded())) : look
        case .angry:
            let huff = b.pulse(0.28, 0.52, 1.12) + b.pulse(1.26, 1.53, 2.13) + 0.7 * extra
            angle = 6 * pose + 3 * huff + 2.2 * flutter
            lean = 2.6 * pose + 2.9 * huff - 2 * prep
            nod = 0.013 * pose + 0.021 * huff - 0.01 * prep
            squash = 0.021 * pose + 0.022 * huff - 0.01 * prep
            flick = 10 * flutter - 4 * huff
            face = huff > 0.87 ? "blink" : t < 2.1 ? "drowsy" : look
        case .disgusted:
            // A theatrical recoil from an imaginary smell off to the side.
            let shudder = b.hold(0.65, 0.83, 1.33, 1.74) * sin(t * 17)
            angle = -11 * pose + 4.5 * shudder + 6 * echo - 3 * extra
            lean = 2 * prep - 5.3 * pose - 1.7 * echo
            nod = -0.015 * pose + 0.021 * echo + 0.004 * shudder
            squash = 0.017 * pose + 0.016 * echo
            flick = -7 * pose + 3 * shudder + 7 * echo
            face = t < 0.48 ? look : t < 1.41 ? "drowsy" : t < 1.68 ? "blink" : away
        case .sad:
            let droop = b.hold(0.24, 1.15, 2.41, 3.19)
            let sigh = b.pulse(1.03, 1.46, 1.91)
            angle = 8.6 * droop - 3.2 * sigh
            nod = 0.029 * droop - 0.011 * sigh + 0.005 * extra
            lean = 2.3 * droop
            squash = 0.032 * droop - 0.014 * sigh
            flick = 7 * droop - 3 * sigh
            face = t < 0.66 ? "kind" : t < 1.51 ? "drowsy" : t < 1.86 ? "blink" : "kind"
        case .shy:
            let hide = b.hold(0.23, 0.8, 1.3, 1.86) + 0.73 * b.pulse(1.96, 2.26, 2.88)
            angle = -11 * hide + 10 * echo + 3 * extra
            nod = 0.028 * hide - 0.01 * echo
            lean = -3.4 * hide + 2.3 * echo
            squash = 0.03 * hide - 0.008 * echo
            flick = -8 * hide + 5 * echo + 2 * flutter
            face = t < 0.71 ? away : t < 1.22 ? "blink" : t < 1.85 ? look : "kind"
        case .tired:
            let yawn = b.hold(0.31, 0.68, 0.83, 1.19)
            let sleep = b.hold(0.84, 1.69, 2.35, 3.17)
            let startle = b.pulse(1.78, 1.94, 2.28)
            angle = -5 * yawn + 13 * sleep - 8 * startle
            nod = -0.017 * yawn + 0.031 * sleep - 0.021 * startle
            lean = 3.7 * sleep - 2.4 * startle
            squash = -0.017 * yawn + 0.036 * sleep - 0.018 * startle
            flick = 5 * sleep - 7 * startle
            face = yawn > 0.1 ? "mouth" + String(Int((5 * yawn).rounded())) : "drowsy"
            if sleep > 0.46 && startle < 0.7 { face = "blink" }
        }

        if t < 0.12 || t >= 2.98 { face = "mouth0" }
        else if blink { face = "blink" }
        else if t >= 2.77 { face = "kind" }

        if b.squirrel {
            // The lighter body leads. The tail catches the landing a beat later.
            let rebound = b.pulse(0.71, 0.89, 1.21) - b.pulse(1.77, 1.97, 2.3)
            tail = min(14, max(-11, 3 * pose + b.side * (flick - lean * 0.6) + rebound * 3))
            lean *= 1.13
            angle *= 0.83
            hop *= 0.91
        } else {
            angle += 2.2 * (b.pulse(0.42, 0.57, 0.84) - b.pulse(1.55, 1.71, 2))
        }
        let strength = b.take == 1 ? 0.91 : b.take == 2 ? 1.05 : 1
        angle *= b.side * strength
        lean = min(8, max(-8, b.side * lean * strength))
        nod = min(0.04, max(-0.04, nod * strength))
        squash = min(0.05, max(-0.05, squash))
        hop = reduced ? 0 : min(0.06, max(0, hop))
    }
}

/// Overlay at the size of the untransformed animal square. The parent owns time.
struct ExpressionAccents: View {
    let feeling: Feeling
    let animal: Companion
    let seconds: Double
    let variant: Int
    let reduced: Bool

    var body: some View {
        let b = Beat(animal, seconds, variant, reduced)
        Canvas { context, size in
            let visible = b.hold(0.28, 0.6, 2.25, 2.85)
            guard visible > 0 else { return }
            let unit = min(size.width, size.height) / 100
            let x = b.squirrel ? 36.0 : 39.0
            let lift = b.rise(0.37, 2.47)
            let drift = b.pulse(1.37, 1.77, 2.17)
            let scale = 0.72 + 0.28 * visible + 0.14 * b.pulse(0.32, 0.53, 0.79) + 0.08 * drift
            var y = 24.0 - 9 * lift
            switch feeling {
            case .sad: y = 33 + 18 * b.rise(1.04, 2.56)
            case .shy: y = 39 - 4 * drift
            case .surprised: y -= 3
            case .tired: y += 6
            default: break
            }
            context.translateBy(x: size.width / 2, y: (size.height - unit * 100) / 2)
            context.scaleBy(x: unit, y: unit)
            context.translateBy(x: b.side * x, y: y)
            context.scaleBy(x: scale, y: scale)
            context.opacity = visible
            Self.draw(feeling, in: context, beat: b)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func draw(_ feeling: Feeling, in canvas: GraphicsContext, beat b: Beat) {
        var ink = canvas
        let peach = Color(red: 1, green: 0.73, blue: 0.54)
        let rose = Color(red: 1, green: 0.31, blue: 0.41)
        let mint = Color(red: 0.58, green: 1, blue: 0.88)
        let ice = Color(red: 0.78, green: 0.96, blue: 1)
        let gold = Color(red: 1, green: 0.82, blue: 0.33)
        let flick = b.pulse(0.55, 0.88, 1.26) + b.pulse(1.41, 1.93, 2.34)

        func stroke(_ path: Path, _ color: Color, _ width: CGFloat) {
            ink.stroke(path, with: .color(color), style: StrokeStyle(
                lineWidth: width, lineCap: .round, lineJoin: .round
            ))
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Color) {
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            ink.fill(Path(ellipseIn: rect), with: .color(color))
        }
        func jewel(_ path: Path, _ light: Color, _ dark: Color) {
            let fill = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [light, dark]), startPoint: CGPoint(x: -3, y: -7),
                endPoint: CGPoint(x: 2, y: 7)
            )
            ink.fill(path, with: fill)
            stroke(path, .white.opacity(0.55), 0.55)
        }
        func sparkle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ tint: Color) {
            var star = Path()
            let center = CGPoint(x: x, y: y)
            star.move(to: CGPoint(x: x, y: y - radius))
            star.addQuadCurve(to: CGPoint(x: x + radius * 0.83, y: y), control: center)
            star.addQuadCurve(to: CGPoint(x: x, y: y + radius), control: center)
            star.addQuadCurve(to: CGPoint(x: x - radius * 0.83, y: y), control: center)
            star.addQuadCurve(to: CGPoint(x: x, y: y - radius), control: center)
            ink.fill(star, with: .color(tint))
        }

        switch feeling {
        case .happy:
            ink.rotate(by: .degrees(b.side * (10 + 7 * flick)))
            var heart = Path()
            heart.move(to: CGPoint(x: 0, y: 7))
            heart.addCurve(to: CGPoint(x: -7, y: -3), control1: CGPoint(x: -2, y: 5), control2: CGPoint(x: -7, y: 2))
            heart.addCurve(to: CGPoint(x: 0, y: -4), control1: CGPoint(x: -7, y: -7), control2: CGPoint(x: -2, y: -8))
            heart.addCurve(to: CGPoint(x: 7, y: -3), control1: CGPoint(x: 2, y: -8), control2: CGPoint(x: 7, y: -7))
            heart.addCurve(to: CGPoint(x: 0, y: 7), control1: CGPoint(x: 7, y: 2), control2: CGPoint(x: 2, y: 5))
            jewel(heart, peach, rose)
            dot(-3.9, -3.4, 1.15, .white.opacity(0.85))
            sparkle(-b.side * 8, -8, 1.3 + flick * 2, gold)

        case .curious:
            ink.rotate(by: .degrees(b.side * (13 - 21 * b.rise(1.19, 1.64))))
            var hook = Path()
            hook.move(to: CGPoint(x: -4, y: -3.8))
            hook.addCurve(to: CGPoint(x: 4, y: -4.4), control1: CGPoint(x: -4, y: -9), control2: CGPoint(x: 4, y: -9))
            hook.addCurve(to: CGPoint(x: 0, y: 2), control1: CGPoint(x: 4, y: -1), control2: CGPoint(x: 0, y: -1))
            stroke(hook, mint, 2.65)
            dot(0, 6.35, 1.6, mint)
            sparkle(-b.side * 7.7, -7, 0.8 + flick * 2.1, ice)

        case .surprised:
            ink.rotate(by: .degrees(12 * b.side))
            sparkle(0, 0, 8.3, gold)
            sparkle(0, 0, 4.7, .white)
            sparkle(-b.side * 8, -7, 2.6 + 1.5 * flick, peach)
            sparkle(b.side * 6, 8, 1.1 + 1.8 * flick, ice)

        case .angry:
            ink.rotate(by: .degrees(b.side * (7 + 7 * flick)))
            var puff = Path()
            puff.move(to: CGPoint(x: -6, y: -1.6))
            puff.addQuadCurve(to: CGPoint(x: -1.6, y: -6), control: CGPoint(x: -1.5, y: -1.5))
            for _ in 0..<4 {
                stroke(puff, rose, 2.35)
                ink.rotate(by: .degrees(90))
            }
            dot(-b.side * 6.7, -8 - 1.8 * flick, 1.4, peach)
            dot(-b.side * 3, -11 - 2 * flick, 0.95, ice.opacity(0.8))

        case .disgusted:
            // Two drifting wisps supply the source of the recoil.
            for index in 0..<2 {
                let x: CGFloat = index == 0 ? -3.2 : 3.2
                let wave: CGFloat = index == 0 ? 1 : -1
                let y = wave * CGFloat(1.7 + flick * 1.5)
                var curl = Path()
                curl.move(to: CGPoint(x: x, y: y + 5.5))
                curl.addCurve(to: CGPoint(x: x, y: y - 5.5), control1: CGPoint(x: x + 5, y: y + 1),
                              control2: CGPoint(x: x - 5, y: y - 1))
                stroke(curl, index == 0 ? mint : Color(red: 0.8, green: 0.9, blue: 0.53), 2)
            }

        case .sad:
            var tear = Path()
            tear.move(to: CGPoint(x: 0, y: -7))
            tear.addCurve(to: CGPoint(x: 0, y: 6.5), control1: CGPoint(x: -1, y: -4), control2: CGPoint(x: -10, y: 5.6))
            tear.addCurve(to: CGPoint(x: 0, y: -7), control1: CGPoint(x: 10, y: 5.6), control2: CGPoint(x: 1, y: -4))
            jewel(tear, ice, Color(red: 0.18, green: 0.57, blue: 1))
            dot(-1.65, 1.5, 1.15, .white)

        case .shy:
            for index in -1...1 {
                let x = CGFloat(index) * 4
                let height: CGFloat = index == 0 ? 4.1 : 2.8
                var hatch = Path()
                hatch.move(to: CGPoint(x: x - 1.1, y: height))
                hatch.addLine(to: CGPoint(x: x + 1.1, y: -height))
                stroke(hatch, index == 0 ? rose : peach, 2.05)
            }
            sparkle(-b.side * 5, -9, 1.3 + 1.7 * flick, peach)

        case .tired:
            let radius: CGFloat = 5.1 + 1.6 * flick
            let bubble = Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
            jewel(bubble, ice.opacity(0.75), Color.indigo.opacity(0.45))
            stroke(bubble, ice.opacity(0.8), 0.9)
            dot(-2, -2.35, 1.2, .white)
            dot(-b.side * 5.5, 7.7, 1.7, ice.opacity(0.84))
            dot(-b.side * 9.5, 10.1, 0.9, mint)
        }
    }
}
