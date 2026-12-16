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
    @State private var moving = DrawingProbe()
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
            if new < old {
                probe.finish(sample.track)
                moving.finish(sample.track.animal, "active-" + sample.track.pose.rawValue)
            }
        }
        .onChange(of: stream?.image.map { ObjectIdentifier($0) }) {
            if stream?.image != nil {
                probe.record()
                // Deceleration intentionally holds outgoing pictures longer.
                if !sample.fixed { moving.record() }
            }
        }
        .onDisappear {
            probe.finish(sample.track)
            moving.finish(sample.track.animal, "active-" + sample.track.pose.rawValue)
        }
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
final class DrawingProbe {
    private static let enabled = ProcessInfo.processInfo.environment["LUMI_MOTION_TRACE"] == "1"
    private var times: [TimeInterval] = []

    func record() {
        guard Self.enabled, times.count < 3600 else { return }
        times.append(Date.timeIntervalSinceReferenceDate)
    }

    func finish(_ track: MotionTrack) { finish(track.animal, track.pose.rawValue) }

    func finish(_ animal: Companion, _ scene: String) {
        guard Self.enabled, !times.isEmpty else { return }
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

    private func homeCue(_ pose: Pose, time: Double, amplitude: Double) -> MotionCue {
        var cue = MotionCue(pose: pose, duration: studio.cue?.seconds ?? 1, time: time,
                            amplitude: amplitude, timed: true)
        if pose == .shake {
            cue = MotionCue(pose: pose, duration: studio.shakeEnd, time: time, timed: true)
            cue.homeShake = true
        }
        return cue
    }

    var body: some View {
        let running = studio.isRunning
        let still = reduced || studio.sheet != nil || (!running && !studio.isHome)
        let interval = studio.isHome ? CompanionTiming.resting : CompanionTiming.active
        TimelineView(.animation(minimumInterval: interval, paused: still)) { tick in
            let time = studio.playTime(tick.date)
            let amplitude = studio.playingSound && running ? studio.player.amplitude(at: time) : 0
            let pose = studio.cue?.pose ?? .idle
            let clock = still ? 0 : CompanionTiming.clock(tick.date)
            let cue = homeCue(pose, time: time, amplitude: amplitude)
            AnimalFrame(animal: studio.animal, cue: cue, clock: clock, still: still)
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
            let work = busy && talk.performance == nil && !still && talk.pose.hasFrames
                ? WorkingGesture(talk.pose, animal: animal, variant: talk.workVariant, elapsed: elapsed) : nil
            AnimalFrame(animal: animal, pose: work?.pose ?? talk.pose,
                        duration: work?.duration ?? 1.3, time: work?.time ?? elapsed,
                        clock: clock, amplitude: talk.mouth(at: tick.date), still: still,
                        performance: talk.performance, variant: talk.variant)
        }
        .allowsHitTesting(false)
    }
}

#endif

/// A single, stable view identity for scripted performances, conversation,
/// emotional reactions, waiting and the quiet moments between them.
struct AnimalFrame: View {
    let animal: Companion
    let cue: MotionCue
    let clock: Double
    let still: Bool
    @State private var transition = MotionTransition()
    #if DEBUG && targetEnvironment(simulator) && os(iOS)
    @State private var probe = DrawingProbe()
    #endif

    init(animal: Companion, cue: MotionCue, clock: Double, still: Bool) {
        self.animal = animal
        self.cue = cue
        self.clock = clock
        self.still = still
    }

    init(animal: Companion, pose: Pose, duration: Double, time: Double, clock: Double,
         amplitude: Double, still: Bool, performance: Performance? = nil, variant: Int = 0) {
        let cue = performance.map { MotionCue(performance: $0, time: time, variant: variant) }
            ?? MotionCue(pose: pose, duration: duration, time: time, amplitude: amplitude)
        self.init(animal: animal, cue: cue, clock: clock, still: still)
    }

    var body: some View {
        let frame = transition.frame(cue, animal: animal, clock: clock, reduced: still)
        let rig = frame.body
        GeometryReader { geo in
            let edge = min(geo.size.height * 0.96, geo.size.width * 0.89)
            let floor = geo.size.height - edge * 0.06
            let sag = edge * rig.sag
            let wire = floor + sag - edge * rig.hop * 0.42
            let center = floor + sag - edge * 0.446
            Perch(y: wire, drop: edge * 0.091 + wire - floor, listening: rig.listening)
            // Combine the rig and the transparent drawings independently of
            // the perch. A departing prop must fade even where the target is clear.
            ZStack {
                if frame.rigCoverage > 0.00001 {
                    RestingLayers(animal: animal, face: rig.face, angle: rig.angle, nod: rig.nod,
                                  bob: rig.bob, tail: rig.tail)
                        .scaleEffect(x: 1 + rig.squash * 0.45, y: 1 - rig.squash, anchor: .bottom)
                        .rotationEffect(.degrees(rig.lean), anchor: .bottom)
                        .offset(y: -edge * rig.hop)
                        .frame(width: edge, height: edge)
                        .position(x: geo.size.width / 2, y: center)
                        .opacity(frame.rigCoverage)
                }
                ForEach(frame.drawings) { drawing in
                    Group {
                        if drawing.sample.track.pose == .shake {
                            ReturningShake(drawing: drawing, edge: edge, wire: wire, reduced: still)
                        } else {
                            MotionLayer(sample: drawing.sample)
                                .frame(width: edge, height: edge)
                                .position(x: geo.size.width / 2, y: center)
                        }
                    }
                    .opacity(drawing.coverage)
                    .blendMode(drawing.coverage < 1 ? .plusLighter : .normal)
                }
            }
            .compositingGroup()
            ForEach(frame.layers) { layer in
                if let feeling = layer.cue.feeling {
                    ExpressionAccents(feeling: feeling, animal: animal, seconds: layer.cue.time,
                                      variant: layer.cue.variant, reduced: still)
                        .frame(width: edge, height: edge)
                        .position(x: geo.size.width / 2, y: center)
                        .opacity(layer.weight)
                }
            }
        }
        // Never stack implicit SwiftUI fades on top of sampled joint positions.
        .transaction { $0.animation = nil }
        .task(id: animal, priority: .utility) { if !still { await Layers.shared.warm(animal) } }
        #if DEBUG && targetEnvironment(simulator) && os(iOS)
        .onChange(of: cue.feeling?.rawValue ?? cue.pose.rawValue) { previous, _ in
            probe.finish(animal, previous)
        }
        .onChange(of: clock) {
            if !cue.pose.hasFrames && cue.pose != .shake && !still { probe.record() }
        }
        .onDisappear { probe.finish(animal, cue.feeling?.rawValue ?? cue.pose.rawValue) }
        #endif
    }
}

private struct Perch: View {
    let y: CGFloat
    let drop: CGFloat
    let listening: Double
    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: -1, y: y-drop))
            path.addQuadCurve(to: CGPoint(x: size.width*0.5, y: y), control: CGPoint(x: size.width*0.25, y: y))
            path.addQuadCurve(to: CGPoint(x: size.width+1, y: y-drop), control: CGPoint(x: size.width*0.75, y: y))
            context.stroke(path, with: .color(Color(white: 0.20)), lineWidth: 3.6)
            context.translateBy(x: 0, y: -0.75)
            let tint = Color(red: 0.61 - 0.07 * listening, green: 0.73 + 0.20 * listening, blue: 0.8 + 0.1 * listening)
            context.stroke(path, with: .linearGradient(Gradient(colors: [tint,.gray,.black,.gray,tint]),
                       startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 1.15)
        }
    }
}

/// The shake artwork includes its own moving wire. Match the two feet to
/// the destination perch during a normal ending or an early interruption.
private struct ReturningShake: View {
    let drawing: MotionDrawing
    let edge: CGFloat
    let wire: CGFloat
    let reduced: Bool

    var body: some View {
        let cue = drawing.cue
        let scene = cue.shakeScene
        let time = cue.shakeTime
        let captions = ["Ich seh das jetzt anders.", "Hatschi!", "Fertig?", time < 16 ? "Moment!" : "Noch mal!"]
        let show = (1.8...3.32).contains(time) || (7.5...8.48).contains(time) || (11.4...12.62).contains(time)
            || (14.83...15.82).contains(time) || (17.15...18.53).contains(time)
        GeometryReader { geo in
            let bottom = cue.homeShake ? (geo.size.width < 180 ? 48.0 : 55.0) : 0
            let height = (geo.size.height + bottom) / (cue.homeShake ? 0.855 : 1)
            let origin = cue.homeShake ? -0.145 * height : 0
            let art = min(geo.size.width, height * 380 / 463)
            let target = edge / max(1, art * 0.866)
            let exit = ReturnMotion.ease((cue.time - cue.duration + 0.59) / 0.48)
            let move = reduced ? 0 : max(exit, drawing.retreat)
            let zoom = 1 + (target - 1) * move
            let center = height / 2 + origin
            ZStack {
                MotionLayer(sample: drawing.sample)
                    .scaleEffect(zoom)
                    .offset(y: move * (wire - center - art * 0.31 * target))
                Text(show ? captions[scene] : "")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.lagoon)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: scene == 2 ? .top : .bottom)
                    .padding(.horizontal, 12).padding(.top, 44).padding(.bottom, 15)
            }
            .frame(width: geo.size.width, height: height)
            .clipped()
            .position(x: geo.size.width / 2, y: center)
        }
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
