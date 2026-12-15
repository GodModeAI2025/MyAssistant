import SwiftUI
import ImageIO

extension Color {
    static let coral = Color(red: 1, green: 0.73, blue: 0.56)
    static let lagoon = Color(red: 0.54, green: 0.93, blue: 0.9)
}

/// Keep the moving parts of only one companion warm. A layer swap never calls
/// ImageIO in SwiftUI's drawing path, even on first launch or after a purge.
private actor Layers {
    static let shared = Layers()
    private var animal: Companion?
    private var images = [String: CGImage]()

    func image(_ name: String, for companion: Companion) -> CGImage? {
        if companion != animal {
            animal = companion
            images.removeAll(keepingCapacity: true)
        }
        if let frame = images[name] { return frame }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png",
                                        subdirectory: "Characters/" + companion.rawValue),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let frame = MotionClip.decode(source) else { return nil }
        images[name] = frame
        return frame
    }

    func warm(_ companion: Companion) async {
        let expressions = ["body", "mouth0", "kind", "drowsy", "blink", "left", "right"]
        let names = expressions + (companion == .squirrel ? ["tail"] : []) + (1...7).map { "mouth\($0)" }
        for name in names {
            if Task.isCancelled { return }
            _ = image(name, for: companion)
            await Task.yield()
        }
    }
}

private struct Artwork: View {
    let image: CGImage

    var body: some View {
        Image(decorative: image, scale: 2)
            .resizable()
            .interpolation(.medium)
            .accessibilityHidden(true)
    }
}

/// Shake drawings include the moving wire. In a short or wide stage, carry
/// the same wire to both edges without widening the animal or losing its feet.
private struct ShakeArtwork: View {
    let image: CGImage

    var body: some View {
        GeometryReader { geo in
            let aspect = CGFloat(image.width) / CGFloat(image.height)
            let width = min(geo.size.width, geo.size.height * aspect)
            let side = (geo.size.width - width) / 2
            ZStack {
                if side > 0.25 {
                    HStack(spacing: 0) {
                        edge(at: 0, width: side + 0.5)
                        Spacer(minLength: 0)
                        edge(at: image.width - 1, width: side + 0.5)
                    }
                }
                Artwork(image: image).frame(width: width)
            }
            .frame(width: geo.size.width, height: width / aspect)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }

    @ViewBuilder private func edge(at x: Int, width: CGFloat) -> some View {
        if let column = image.cropping(to: CGRect(x: x, y: 0, width: 1, height: image.height)) {
            Artwork(image: column).frame(width: width)
        }
    }
}

private struct Layer: View {
    let animal: Companion
    let name: String
    @State private var displayed: (Companion, CGImage)?

    var body: some View {
        ZStack {
            if let displayed, displayed.0 == animal { Artwork(image: displayed.1) }
        }
        .task(id: animal.rawValue + name) {
            guard let image = await Layers.shared.image(name, for: animal), !Task.isCancelled else { return }
            displayed = (animal, image)
        }
    }
}

/// Keep the last good drawing visible while its successor is being prepared.
private struct MotionLayer: View {
    let sample: MotionSample
    @State private var stream: MotionBuffer?
    #if DEBUG && targetEnvironment(simulator)
    @State private var probe = DrawingProbe()
    #endif

    var body: some View {
        ZStack {
            if let image = stream?.image {
                if sample.track.pose == .shake { ShakeArtwork(image: image) }
                else { Artwork(image: image) }
            } else if sample.track.pose != .shake {
                RestingLayers(animal: sample.track.animal)
            }
        }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: sample.index) { old, new in
            if new < old { probe.finish(sample.track) }
        }
        .onChange(of: stream?.image.map { ObjectIdentifier($0) }) {
            if stream?.image != nil { probe.record() }
        }
        .onDisappear { probe.finish(sample.track) }
        #endif
        .onAppear {
            let buffer = MotionBuffer()
            stream = buffer
            buffer.seek(sample)
        }
        .onChange(of: sample) { stream?.seek(sample) }
        .onDisappear {
            stream?.stop()
            stream = nil
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Counts distinct images observed by SwiftUI, not hardware display refreshes.
private final class DrawingProbe {
    private static let enabled = ProcessInfo.processInfo.environment["LUMI_MOTION_TRACE"] == "1"
    private var times: [TimeInterval] = []

    func record() {
        guard Self.enabled, times.count < 1200 else { return }
        times.append(Date.timeIntervalSinceReferenceDate)
    }

    func finish(_ track: MotionTrack) { finish(track.animal, track.pose.rawValue) }

    func finish(_ animal: Companion, _ scene: String) {
        guard Self.enabled else { return }
        let samples = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }.sorted()
        let p95 = samples.isEmpty ? 0 : Int(samples[samples.count * 95 / 100].rounded())
        let worst = Int((samples.last ?? 0).rounded())
        let count = times.count
        let span = Int(((times.last ?? 0) - (times.first ?? 0)) * 1000)
        let hitches = samples.filter { $0 > 55 }.count
        let line = "LumiMotion \(animal.rawValue) \(scene) draws=\(count) spanMs=\(span) p95Ms=\(p95) maxMs=\(worst) gapsOver55ms=\(hitches)"
        NSLog("%@", line)
        times.removeAll()
    }
}
#endif

private struct RestingLayers: View {
    let animal: Companion
    var face = "mouth0"
    var angle = 0.0
    var nod = 0.0
    var bob = 0.0
    var tail = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if animal == .squirrel {
                    Layer(animal: animal, name: "tail")
                        .rotationEffect(.degrees(tail), anchor: UnitPoint(x: 0.61, y: 0.79))
                }
                Layer(animal: animal, name: "body")
                    .scaleEffect(x: 1 - bob * 0.4, y: 1 + bob, anchor: .bottom)
                Layer(animal: animal, name: face)
                    .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.44))
                    .offset(x: geo.size.width * sin(angle * .pi / 180) * 0.022,
                            y: geo.size.height * (nod - bob * 0.61))
            }
        }
    }
}

enum CompanionTiming {
    /// On iPhone the display drives the rig. Cap idle work on the Watch.
    #if os(iOS)
    static let active: Double? = nil
    static let resting: Double? = nil
    #else
    static let active = 1.0 / 60
    static let resting = 1.0 / 30
    #endif
    private static let origin = Date.now.addingTimeInterval(-17)
    static func clock(_ date: Date) -> Double { date.timeIntervalSince(origin) }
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

/// One elapsed-time performance. Do not accumulate delay with one timer per frame.
struct CompanionFeedback: View {
    let animal: Companion
    let active: Bool
    let pose: Pose
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var start: Date?
    @State private var chosenPose = Pose.idle

    var body: some View {
        ZStack {
            if let start, chosenPose.hasFrames {
                TimelineView(.animation(minimumInterval: CompanionTiming.resting)) { tick in
                    let sample = MotionSample(animal: animal, pose: chosenPose,
                                              time: tick.date.timeIntervalSince(start), duration: 1.08)
                    MotionLayer(sample: sample)
                        .frame(width: 38, height: 38)
                }
            } else {
                Image(systemName: symbol)
            }
        }
        .frame(width: 32, height: 34)
        .accessibilityHidden(true)
        .onChange(of: active) {
            chosenPose = pose
            start = active && !reduced && phase == .active ? .now : nil
        }
        .onChange(of: phase) { if phase != .active { start = nil } }
        .onChange(of: reduced) { if reduced { start = nil } }
        .onDisappear { start = nil }
        .task(id: start) {
            guard start != nil else { return }
            do { try await Task.sleep(for: .seconds(1.08)) } catch { return }
            start = nil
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
        let interval = studio.isHome ? CompanionTiming.resting : CompanionTiming.active
        TimelineView(.animation(minimumInterval: interval, paused: still)) { tick in
            let time = studio.playTime(tick.date)
            let amplitude = studio.playingSound && running ? studio.player.amplitude(at: time) : 0
            let pose = studio.cue?.pose ?? .idle
            let clock = still ? 0 : CompanionTiming.clock(tick.date)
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
        TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: still)) { tick in
            let elapsed = max(0, tick.date.timeIntervalSince(talk.motionStart))
            let clock = still ? 0 : CompanionTiming.clock(tick.date)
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

struct StageReaction {
    let feeling: Feeling
    let seconds: Double
    let variant: Int
    var previous: Expression?
}

struct AnimalFrame: View {
    let animal: Companion
    let pose: Pose
    let duration: Double
    let time: Double
    let clock: Double
    let amplitude: Double
    let still: Bool
    var reaction: StageReaction?
    #if DEBUG && targetEnvironment(simulator) && os(iOS)
    @State private var probe = DrawingProbe()
    #endif

    private var expression: Expression? {
        guard let reaction else { return nil }
        let pose = Expression(feeling: reaction.feeling, animal: animal,
                              seconds: reaction.seconds, variant: reaction.variant, reduced: still)
        return still ? pose : pose.entering(from: reaction.previous, seconds: reaction.seconds)
    }

    var body: some View {
        let motion = expression
        GeometryReader { geo in
            let edge = min(geo.size.height * 0.96, geo.size.width * 0.89)
            let floor = geo.size.height - edge * 0.06
            let hop = pose == .joy && !still ? 0.031 * edge * exp(-pow((time / duration - 0.26) / 0.11, 2)) : 0
            let sag = still ? 0 : 0.004 * edge * sin(clock * 2.45) - hop
            let bob = still ? 0 : sin(clock * 2.76) * 0.006 + sin(clock * 1.94) * 0.003
            let wire = floor + sag - edge * (motion?.hop ?? 0) * 0.42
            Perch(y: wire, drop: edge * 0.091 + wire - floor, listening: pose == .listen)
            ZStack {
                if pose.hasFrames {
                    let stillTime = duration * (pose == .joy ? 0.28 : 0.82)
                    let sample = MotionSample(animal: animal, pose: pose, time: still ? stillTime : time,
                                              duration: duration, fixed: still)
                    MotionLayer(sample: sample)
                        .id(sample.track.pose)
                        .transition(.opacity)
                } else {
                    acting(motion, edge: edge, bob: bob)
                        .transition(.opacity)
                    if let reaction {
                        ExpressionAccents(feeling: reaction.feeling, animal: animal,
                                          seconds: reaction.seconds, variant: reaction.variant, reduced: still)
                    }
                }
            }
            .animation(still ? nil : .easeInOut(duration: 0.12), value: pose)
            .frame(width: edge, height: edge)
            .position(x: geo.size.width / 2, y: floor + sag - edge * 0.446)
        }
        .task(id: animal, priority: .utility) { if !still { await Layers.shared.warm(animal) } }
        #if DEBUG && targetEnvironment(simulator) && os(iOS)
        .onChange(of: clock) { if !pose.hasFrames && !still { probe.record() } }
        .onChange(of: reaction?.feeling) { old, _ in probe.finish(animal, old?.rawValue ?? "idle") }
        .onDisappear { if !pose.hasFrames { probe.finish(animal, reaction?.feeling.rawValue ?? "idle") } }
        #endif
    }

    private func acting(_ motion: Expression?, edge: Double, bob: Double) -> some View {
        let squash = motion?.squash ?? 0
        return RestingLayers(animal: animal, face: motion?.face ?? face,
                             angle: angle + (motion?.angle ?? 0), nod: nod + (motion?.nod ?? 0),
                             bob: bob, tail: tail + (motion?.tail ?? 0))
            .scaleEffect(x: 1 + squash * 0.45, y: 1 - squash, anchor: .bottom)
            .rotationEffect(.degrees(motion?.lean ?? 0), anchor: .bottom)
            .offset(y: -edge * (motion?.hop ?? 0))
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
        TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: !studio.isRunning || reduced)) { tick in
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
        let sample = MotionSample(animal: animal, pose: .shake, time: reduced ? still : time,
                                  duration: 19.2, fixed: reduced)
        let captions = ["Ich seh das jetzt anders.", "Hatschi!", "Fertig?", time < 16 ? "Moment!" : "Noch mal!"]
        let show = (1.8...3.32).contains(time) || (7.5...8.48).contains(time) || (11.4...12.62).contains(time) ||
                   (14.83...15.82).contains(time) || (17.15...18.53).contains(time)
        ZStack {
            MotionLayer(sample: sample)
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
        TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: reduced || settled || phase != .active)) { tick in
            let time = settled ? Expression.duration : max(0, min(Expression.duration, tick.date.timeIntervalSince(start)))
            AnimalFrame(animal: animal, pose: .idle, duration: Expression.duration, time: time,
                        clock: CompanionTiming.clock(tick.date), amplitude: 0, still: reduced,
                        reaction: StageReaction(feeling: feeling, seconds: time, variant: variant))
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
