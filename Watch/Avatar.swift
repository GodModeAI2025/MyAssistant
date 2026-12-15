import SwiftUI
import ImageIO

extension Color {
    static let coral = Color(red: 1, green: 0.73, blue: 0.56)
    static let lagoon = Color(red: 0.54, green: 0.93, blue: 0.9)
}

/// A bounded set of decoded layers. Never decode a complete sequence into RAM.
@MainActor
private final class FrameStore {
    static let shared = FrameStore()
    private let cache = NSCache<NSString, CGImage>()
    init() {
        cache.totalCostLimit = 8 * 1024 * 1024
        cache.countLimit = 16
    }
    func image(_ name: String, animal: Companion, shake: Bool) -> CGImage? {
        let directory = (shake ? "Shake/" : "Characters/") + animal.rawValue
        let key = (directory + "/" + name) as NSString
        if let frame = cache.object(forKey: key) { return frame }
        guard let url = Bundle.main.url(forResource: name, withExtension: shake ? "jpg" : "png", subdirectory: directory),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let frame = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        cache.setObject(frame, forKey: key, cost: frame.bytesPerRow * frame.height)
        return frame
    }
}

private struct Layer: View {
    let animal: Companion
    let name: String
    var shake = false

    var body: some View {
        if let frame = FrameStore.shared.image(name, animal: animal, shake: shake) {
            Image(decorative: frame, scale: 2)
                .resizable()
                .interpolation(.high)
                .accessibilityHidden(true)
        }
    }
}

struct CompanionPortrait: View {
    let animal: Companion

    var body: some View {
        Layer(animal: animal, name: "kind")
            .frame(width: 46, height: 46)
            .offset(y: 9)
            .frame(width: 29, height: 29)
            .background(.black)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}

/// Play the companion's existing frames once, then return to the stable control icon.
struct CompanionFeedback: View {
    let animal: Companion
    let active: Bool
    let pose: Pose
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var reacting = false
    @State private var chosenPose = Pose.idle
    @State private var frame = 0

    var body: some View {
        ZStack {
            if reacting {
                Layer(animal: animal, name: chosenPose.rawValue + String(frame))
                    .frame(width: 38, height: 38)
            } else {
                Image(systemName: symbol)
            }
        }
        .frame(width: 32, height: 34)
        .accessibilityHidden(true)
        .onChange(of: active) {
            frame = 0
            chosenPose = pose
            reacting = active && !reduced && phase == .active
        }
        .onChange(of: phase) { if phase != .active { reacting = false } }
        .onChange(of: reduced) { if reduced { reacting = false } }
        .onDisappear { reacting = false }
        .task(id: reacting) {
            guard reacting else { return }
            for index in 0..<12 {
                guard !Task.isCancelled else { return }
                frame = index
                do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
            }
            reacting = false
        }
    }
}

#if os(watchOS)
struct Avatar: View {
    let studio: Studio
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let running = studio.isRunning
        let still = reduced || studio.sheet != nil || (!running && !studio.isHome)
        let activeVoice = studio.cue?.pose == .speak
        let rate = studio.isHome ? 12.0 : (activeVoice ? 25.0 : 16.0)
        TimelineView(.animation(minimumInterval: 1 / rate, paused: still)) { tick in
            let time = studio.playTime(tick.date)
            let amplitude = studio.playingSound && running ? studio.player.amplitude(at: time) : 0
            let pose = studio.cue?.pose ?? .idle
            let clock = still ? 0 : tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1440)
            AnimalFrame(animal: studio.animal, pose: pose, duration: studio.cue?.seconds ?? 1,
                        time: time, clock: clock, amplitude: amplitude, still: still)
        }
        .allowsHitTesting(false)
    }
}

struct LiveCompanion: View {
    let talk: Conversation
    let animal: Companion
    let hidden: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let still = reduced || hidden || phase != .active || dimmed
        let rate = talk.pose == .speak ? 24.0 : (talk.pose.hasFrames ? 18.0 : 12.0)
        TimelineView(.animation(minimumInterval: 1 / rate, paused: still)) { tick in
            let elapsed = max(0, tick.date.timeIntervalSince(talk.motionStart))
            let clock = still ? 0 : tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1440)
            let busy = talk.phase == .thinking || talk.phase == .transcribing
            let work = busy && !still && talk.pose.hasFrames
                ? WorkingGesture(talk.pose, animal: animal, variant: talk.workVariant, elapsed: elapsed) : nil
            AnimalFrame(animal: animal, pose: work?.pose ?? talk.pose,
                        duration: work?.duration ?? 1.3, time: work?.time ?? elapsed,
                        clock: clock, amplitude: talk.mouth(at: tick.date), still: still)
        }
        .allowsHitTesting(false)
    }
}

#endif

struct AnimalFrame: View {
    let animal: Companion
    let pose: Pose
    let duration: Double
    let time: Double
    let clock: Double
    let amplitude: Double
    let still: Bool

    var body: some View {
        GeometryReader { geo in
            let edge = min(geo.size.height * 0.96, geo.size.width * 0.89)
            let floor = geo.size.height - edge * 0.06
            let hop = pose == .joy && !still ? 0.031 * edge * exp(-pow((time - 0.38) / 0.15, 2)) : 0
            let sag = still ? 0 : 0.004 * edge * sin(clock * 2.45) - hop
            let bob = still ? 0 : sin(clock * 2.76) * 0.006 + sin(clock * 1.94) * 0.003
            Perch(y: floor + sag, drop: edge * 0.091 + sag, listening: pose == .listen)
            ZStack {
                if pose.hasFrames {
                    let frame = still ? (pose == .joy ? 5 : 10) : Int(min(11, max(0, time / duration * 12)))
                    Layer(animal: animal, name: pose.rawValue + String(frame))
                } else {
                    if animal == .squirrel {
                        Layer(animal: animal, name: "tail")
                            .rotationEffect(.degrees(tail), anchor: UnitPoint(x: 0.61, y: 0.79))
                    }
                    Layer(animal: animal, name: "body")
                        .scaleEffect(x: 1 - bob * 0.4, y: 1 + bob, anchor: .bottom)
                    Layer(animal: animal, name: face)
                        .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.44))
                        .offset(x: edge * sin(angle * .pi / 180) * 0.022, y: edge * (nod - bob * 0.61))
                }
            }
            .frame(width: edge, height: edge)
            .position(x: geo.size.width / 2, y: floor + sag - edge * 0.446)
        }
    }

    private var face: String {
        if still { return "mouth0" }
        let cycle = glanceTime.truncatingRemainder(dividingBy: 8.67)
        let secondBlink = sin(glanceTime * 0.18) > 0 ? abs(cycle - 6.17) : .infinity
        let light = min(abs(cycle - 1.89), abs(cycle - 5.84), secondBlink)
        if light < 0.061 { return "blink" }
        if light < 0.112 { return "drowsy" }
        if pose == .speak { return "mouth" + String(Int((min(1, max(0, amplitude)) * 7).rounded())) }
        if pose == .listen { return time < 0.55 ? "left" : "kind" }
        let looksRight = sin(glanceTime * 0.23) > 0
        if (2.34...3.23).contains(cycle) { return looksRight ? "right" : "left" }
        if (6.45...7.76).contains(cycle) { return looksRight ? "kind" : "right" }
        return "mouth0"
    }

    private var glanceTime: Double {
        let rhythm = animal == .squirrel ? 1.13 : 0.97
        return clock * rhythm + 0.86 * sin(clock * 0.27) + 0.38 * sin(clock * 0.41)
    }

    private var angle: Double {
        if still { return pose == .listen ? 10 : 0 }
        let idle = 3.5 * sin(clock * 1.77) + 2.2 * sin(clock * 2.32)
        if pose == .listen { return 12 + idle + 5.5 * sin(time * 2.03) }
        if pose == .speak { return -4 + idle + amplitude * 2.4 }
        let curious = pow(max(0, sin(glanceTime * 1.17)), 7)
        return idle + 8.4 * curious * sin(glanceTime * 0.43)
    }

    private var nod: Double {
        if still { return 0 }
        if pose == .listen { return 0.028 * pow(max(0, sin(time * 5.5 - 2.6)), 6) }
        return (pose == .speak ? 0.016 * amplitude : 0) + 0.004 * sin(clock * 3.75)
    }

    private var tail: Double {
        if still { return 1 }
        return 3 + 4.2 * sin(clock * 2.54) + 2.7 * sin(clock * 3.27) + 7 * pow(max(0, sin(clock * 1.64)), 12) - angle * 0.22
    }
}

private struct Perch: View {
    let y: CGFloat
    let drop: CGFloat
    let listening: Bool
    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: -1, y: y-drop))
            path.addQuadCurve(to: CGPoint(x: size.width*0.5, y: y), control: CGPoint(x: size.width*0.25, y: y))
            path.addQuadCurve(to: CGPoint(x: size.width+1, y: y-drop), control: CGPoint(x: size.width*0.75, y: y))
            context.stroke(path, with: .color(Color(white: 0.20)), lineWidth: 3.6)
            context.translateBy(x: 0, y: -0.75)
            let tint = listening ? Color.lagoon : Color(red: 0.61, green: 0.73, blue: 0.8)
            context.stroke(path, with: .linearGradient(Gradient(colors: [tint,.gray,.black,.gray,tint]),
                       startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 1.15)
        }
    }
}

#if os(watchOS)
struct ShakeScene: View {
    let studio: Studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/15, paused: !studio.isRunning)) { tick in
            let time = studio.playTime(tick.date)
            ShakeMoment(animal: studio.animal, time: time, reduced: reduced)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schüttelanimation")
    }
}
#endif

struct ShakeMoment: View {
    nonisolated static let bounds = [0.0, 4.8, 9.2, 14.1, 19.2]
    let animal: Companion
    let time: Double
    let reduced: Bool

    var body: some View {
        let scene = min(3, Self.bounds.lastIndex(where: { $0 <= time }) ?? 0)
        let still = [1.73, 6.92, 11.74, 17.48][scene]
        let frame = Int(min(230, max(0, (reduced ? still : time) * 12)))
        let captions = ["Ich seh das jetzt anders.", "Hatschi!", "Fertig?", time < 16 ? "Moment!" : "Noch mal!"]
        let show = (1.8...3.32).contains(time) || (7.5...8.48).contains(time) || (11.4...12.62).contains(time) ||
                   (14.83...15.82).contains(time) || (17.15...18.53).contains(time)
        ZStack {
            Layer(animal: animal, name: String(format: "%03d", frame), shake: true)
            Text(show ? captions[scene] : "")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.lagoon)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: scene == 2 ? .top : .bottom)
                .padding(.horizontal, 12)
                .padding(.top, 44).padding(.bottom, 15)
        }
    }
}

/// The wire stays in screen coordinates. Both feet land at its lowest point.
struct ActingCompanion: View {
    let animal: Companion
    let feeling: Feeling
    let start: Date
    let variant: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var settled = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduced || settled || phase != .active)) { tick in
            let time = settled ? Expression.duration : max(0, min(Expression.duration, tick.date.timeIntervalSince(start)))
            let motion = Expression(feeling: feeling, animal: animal, seconds: time, variant: variant, reduced: reduced)
            GeometryReader { geo in
                let side = min(geo.size.width * 0.86, geo.size.height * 0.90)
                let floor = geo.size.height - 0.06 * side
                let wire = floor - side * motion.hop * 0.42
                Perch(y: wire, drop: side * 0.09 + wire - floor, listening: false)
                ZStack {
                    ZStack {
                        if animal == .squirrel {
                            Layer(animal: animal, name: "tail")
                                .rotationEffect(.degrees(motion.tail), anchor: UnitPoint(x: 0.61, y: 0.79))
                        }
                        Layer(animal: animal, name: "body")
                        Layer(animal: animal, name: motion.face)
                            .rotationEffect(.degrees(motion.angle), anchor: UnitPoint(x: 0.5, y: 0.44))
                            .offset(y: side * motion.nod)
                    }
                    .scaleEffect(x: 1 + motion.squash * 0.45, y: 1 - motion.squash, anchor: .bottom)
                    .rotationEffect(.degrees(motion.lean), anchor: .bottom)
                    .offset(y: -side * motion.hop)
                    ExpressionAccents(feeling: feeling, animal: animal, seconds: time, variant: variant, reduced: reduced)
                }
                .frame(width: side, height: side)
                .position(x: geo.size.width * 0.5, y: floor - side * 0.446)
            }
        }
        .task(id: start) {
            settled = false
            do { try await Task.sleep(for: .seconds(Expression.duration)) } catch { return }
            settled = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(animal.name) · \(feeling.title)")
    }
}

struct FeelingMenu: View {
    let animal: Companion
    var body: some View {
        List {
            Section("Tätigkeiten") {
                ForEach(Act.allCases) { act in
                    NavigationLink {
                        ActScene(animal: animal, performance: .activity(act))
                    } label: {
                        Label(act.name, systemImage: act.icon)
                    }
                }
            }
            Section("Gefühle") {
                ForEach(Feeling.allCases) { mood in
                    NavigationLink {
                        ActScene(animal: animal, performance: .mood(mood))
                    } label: {
                        Label(mood.title, systemImage: mood.icon)
                    }
                }
            }
            Section("Schütteln") {
                ForEach(ShakeSegment.allCases) { segment in
                    NavigationLink(segment.title) {
                        ActScene(animal: animal, performance: .shake(segment))
                    }
                }
            }
        }
        .navigationTitle("Animationen")
    }
}
