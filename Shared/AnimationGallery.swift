import SwiftUI

enum Act: String, CaseIterable, Identifiable {
    case idle, listen, think, read, count, build, write, speak, joy
    var id: String { rawValue }
    var pose: Pose { Pose(rawValue: rawValue) ?? .idle }
    var duration: Double { pose.hasFrames ? Double(pose.sampleCount) / MotionSample.rate : 4.5 }
    static func working(on text: String) -> Act {
        switch text.lowercased().split(whereSeparator: \.isWhitespace).first {
        case "baue", "bau", "konstruiere", "plane", "entwirf": .build
        case "schreib", "schreibe", "formuliere", "verfasse": .write
        case "lies", "lese", "fass", "fasse", "erkläre": .read
        case "rechne", "berechne", "zähle": .count
        default: .think
        }
    }
    var name: String {
        switch self {
        case .idle: "Ausruhen"
        case .listen: "Zuhören"
        case .think: "Denken"
        case .read: "Lesen"
        case .count: "Rechnen"
        case .build: "Bauen"
        case .write: "Schreiben"
        case .speak: "Sprechen"
        case .joy: "Jubeln"
        }
    }
    var icon: String {
        switch self {
        case .idle: "leaf"
        case .listen: "ear"
        case .think: "lightbulb"
        case .read: "book"
        case .count: "plus.forwardslash.minus"
        case .build: "hammer"
        case .write: "pencil"
        case .speak: "bubble.left"
        case .joy: "sparkles"
        }
    }
}

enum ShakeSegment: Int, CaseIterable, Identifiable {
    case flip, sneeze, dizzy, bounce
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .flip: "Kopfüber"
        case .sneeze: "Hatschi!"
        case .dizzy: "Schwindelig"
        case .bounce: "Noch mal!"
        }
    }
    var start: Double { ShakeMoment.bounds[rawValue] }
    var duration: Double { ShakeMoment.bounds[rawValue + 1] - start }
}

enum Performance: Equatable {
    case mood(Feeling), activity(Act), shake(ShakeSegment)

    var title: String {
        switch self {
        case .mood(let feeling): feeling.title
        case .activity(let act): act.name
        case .shake(let segment): segment.title
        }
    }
    var duration: Double {
        switch self {
        case .mood: Expression.duration
        case .activity(let act): act.duration
        case .shake(let segment): segment.duration
        }
    }

    static func requested(by text: String) -> Performance? {
        if let feeling = Feeling.requested(by: text) { return .mood(feeling) }
        var words = text.lowercased().split { $0.isWhitespace || $0.isPunctuation }
        words.removeAll { $0 == "bitte" || $0 == "mal" }
        if words.first == "hey" { words.removeFirst() }
        if words.first == "lumi" { words.removeFirst() }
        guard let verb = words.first, ["zeig", "zeige", "spiel", "spiele"].contains(verb) else { return nil }
        words.removeFirst()
        if words.first == "mir" { words.removeFirst() }
        let name = words.joined(separator: " ")
        if let act = Act.allCases.first(where: { $0.name.lowercased() == name }) { return .activity(act) }
        if let segment = ShakeSegment.allCases.first(where: {
            $0.title.lowercased().trimmingCharacters(in: .punctuationCharacters) == name
        }) { return .shake(segment) }
        return nil
    }
}

/// Gallery and both chats share a silent rendering path for an explicit performance.
struct PerformanceView: View {
    let animal: Companion
    let performance: Performance
    let start: Date
    var variant = 0
    var playing = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    var body: some View {
        if case .mood(let feeling) = performance {
            ActingCompanion(animal: animal, feeling: feeling, start: start, variant: variant)
        } else {
            TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: !playing || reduced || phase != .active)) { tick in
                let t = min(performance.duration, max(0, tick.date.timeIntervalSince(start)))
                if case .shake(let shake) = performance {
                    ShakeMoment(animal: animal, time: shake.start + min(t, shake.duration - 0.001), reduced: reduced)
                } else if case .activity(let act) = performance {
                    let mouth = act == .speak ? abs(sin(16 * t)) * max(0.0, sin(4 * t + 0.3)) : 0
                    AnimalFrame(animal: animal, pose: act.pose, duration: act.duration, time: t,
                                clock: t, amplitude: mouth, still: reduced)
                }
            }
            .accessibilityLabel(performance.title)
        }
    }
}

struct ActScene: View {
    let animal: Companion
    let performance: Performance
    @State private var start = Date.now
    @State private var playing = true
    @State private var variant = 0

    private var stageHeight: CGFloat {
        #if os(iOS)
        if case .shake = performance { return 540 }
        #endif
        return 360
    }

    var body: some View {
        VStack(spacing: 0) {
            PerformanceView(animal: animal, performance: performance, start: start, variant: variant, playing: playing)
                .frame(maxWidth: .infinity, maxHeight: stageHeight)
                .background(Color.black)
            Button {
                variant = (variant + 1) % 3
                start = .now
            } label: {
                if case .mood = performance {
                    Label("Variante \((variant + 1) % 3 + 1) von 3", systemImage: "arrow.clockwise")
                } else {
                    Label("Noch mal", systemImage: "arrow.clockwise")
                }
            }
            .font(.footnote.weight(.semibold))
            #if os(iOS)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Color.lagoon)
            .foregroundStyle(.black)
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
        .onAppear { start = .now }
        .task(id: start) {
            playing = true
            do { try await Task.sleep(for: .seconds(performance.duration)) } catch { return }
            playing = false
        }
    }
}
