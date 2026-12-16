import SwiftUI

/// Gallery and both chats share a silent rendering path for an explicit performance.
#if DEBUG && targetEnvironment(simulator)
/// Drive the actual gallery while measuring its timeline without UI automation.
/// This route never opens an input channel, changes preferences or plays sound.
@MainActor
enum GalleryCheck {
    static let animal: Companion? = {
        let env = ProcessInfo.processInfo.environment
        guard env["LUMI_SILENT"] == "1", env["LUMI_MOTION_TRACE"] == "1",
              let value = env["LUMI_MOTION_CHAIN"] else { return nil }
        return Companion(rawValue: value)
    }()
    static var trace: DrawingProbe?

    static func run(_ play: (Performance) -> Void) async {
        guard let animal else { return }
        let sequence: [Performance] = [
            .activity(.listen), .activity(.think), .activity(.read), .activity(.build), .shake(.flip),
            .activity(.write), .mood(.curious), .mood(.angry), .activity(.count), .mood(.surprised),
            .activity(.speak), .shake(.sneeze), .mood(.disgusted), .activity(.joy), .shake(.dizzy),
            .mood(.sad), .mood(.shy), .mood(.tired), .shake(.bounce), .mood(.happy), .activity(.idle)
        ]
        defer { trace = nil }
        do {
            try await Task.sleep(for: .seconds(2))
            trace = DrawingProbe()
            for item in sequence {
                play(item)
                try await Task.sleep(for: .milliseconds(880))
            }
            for item in sequence.prefix(9) {
                play(item)
                try await Task.sleep(for: .milliseconds(100))
            }
            play(.activity(.read))
            try await Task.sleep(for: .seconds(3.65))
            trace?.finish(animal, "chain")
            NSLog("LumiMotion chain complete")
        } catch { }
    }
}
#endif

struct PerformanceView: View {
    let animal: Companion
    let performance: Performance
    let start: Date
    var variant = 0
    var playing = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let interval = playing ? CompanionTiming.active : CompanionTiming.resting
        TimelineView(.animation(minimumInterval: interval, paused: reduced || phase != .active)) { tick in
            let t = playing ? min(performance.duration, max(0, tick.date.timeIntervalSince(start))) : performance.duration
            AnimalFrame(animal: animal, cue: MotionCue(performance: performance, time: t, variant: variant),
                        clock: CompanionTiming.clock(tick.date), still: reduced)
                #if DEBUG && targetEnvironment(simulator)
                .onChange(of: tick.date) { GalleryCheck.trace?.record() }
                #endif
        }
        .accessibilityLabel(performance.title)
    }
}

struct ActScene: View {
    let animal: Companion
    @State private var performance: Performance
    @State private var start = Date.now
    @State private var playing = true
    @State private var variant = 0
    @State private var choosing = false

    init(animal: Companion, performance: Performance) {
        self.animal = animal
        _performance = State(initialValue: performance)
    }

    private func play(_ value: Performance) {
        choosing = false
        variant = (variant + 1) % 3
        performance = value
        playing = true
        start = .now
    }

    private func next() {
        let options = Act.allCases.map(Performance.activity) + Feeling.allCases.map(Performance.mood)
            + ShakeSegment.allCases.map(Performance.shake)
        if let result = options.filter({ $0 != performance }).randomElement() { play(result) }
    }

    @ViewBuilder private var options: some View {
        Section("Tätigkeiten") {
            ForEach(Act.allCases) { act in Button(act.name) { play(.activity(act)) } }
        }
        Section("Gefühle") {
            ForEach(Feeling.allCases) { mood in Button(mood.title) { play(.mood(mood)) } }
        }
        Section("Schütteln") {
            ForEach(ShakeSegment.allCases) { scene in Button(scene.title) { play(.shake(scene)) } }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: next) {
                PerformanceView(animal: animal, performance: performance, start: start, variant: variant, playing: playing)
                    .frame(maxWidth: .infinity, maxHeight: 395)
                    .background(Color.black)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(performance.title)
            .accessibilityHint("Andere Animation zeigen")
            .accessibilityIdentifier("switchMotion")
            HStack(spacing: 8) {
                Button { play(performance) } label: {
                    Label("Noch mal", systemImage: "arrow.clockwise")
                        .lineLimit(1).minimumScaleFactor(0.82)
                }
                .accessibilityIdentifier("replayMotion")
                .font(.footnote.weight(.semibold))
                .accessibilityValue("Variante \(variant + 1) von 3")
                #if os(iOS)
                .buttonStyle(.borderedProminent)
                .tint(Color.lagoon)
                .foregroundStyle(.black)
                #endif
                #if os(watchOS)
                Button { choosing = true } label: {
                    Image(systemName: "list.bullet")
                }
                .frame(width: 44)
                .accessibilityLabel("Animation wählen")
                .accessibilityIdentifier("chooseMotion")
                .sheet(isPresented: $choosing) {
                    NavigationStack {
                        List { options }
                            .navigationTitle("Animation")
                    }
                }
                #else
                Menu { options } label: {
                    Image(systemName: "list.bullet")
                        .frame(minWidth: 32, minHeight: 34)
                }
                .accessibilityLabel("Animation wählen")
                .accessibilityIdentifier("chooseMotion")
                .buttonStyle(.bordered)
                .tint(Color.lagoon)
                #endif
            }
            #if os(iOS)
            .controlSize(.large)
            .padding(.top, 20)
            #endif
        }
        #if os(iOS)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #endif
        .navigationTitle(performance.title)
        #if DEBUG && targetEnvironment(simulator)
        .task { await GalleryCheck.run(play) }
        #endif
        .task(id: start) {
            playing = true
            do { try await Task.sleep(for: .seconds(performance.duration)) } catch { return }
            if !Task.isCancelled { playing = false }
        }
    }
}
