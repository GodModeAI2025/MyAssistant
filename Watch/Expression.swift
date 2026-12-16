import SwiftUI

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
