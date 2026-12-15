import Foundation

enum Companion: String, CaseIterable, Identifiable, Codable, Sendable {
    case bird, squirrel
    var id: String { rawValue }
    var name: String { self == .bird ? "Vogel" : "Eichhörnchen" }
}

enum Example: String, Identifiable, CaseIterable {
    case london, talk, practice, tell, english, spanish, house, shake, greeting
    var id: String { rawValue }
}

enum Pose: String, Equatable, Sendable {
    case idle, listen, speak, think, read, count, build, write, joy, shake
    var hasFrames: Bool {
        switch self {
        case .read, .think, .count, .build, .write, .joy: true
        default: false
        }
    }
}

/// Time is sampled from the start of the activity. No random choices inside the
/// render loop, even if a busy watch skips a frame or changes refresh rate.
struct WorkingGesture {
    let pose: Pose
    let time: Double
    let duration: Double

    init(_ primary: Pose, animal: Companion, variant: Int, elapsed: Double) {
        let pace = animal == .squirrel ? 0.94 : 1.0
        let take = Double(variant % 3)
        let first = (1.24 + take * 0.16) * pace
        let glance = (0.65 + take * 0.13) * pace
        let second = (1.66 - take * 0.12) * pace
        let pause = (1.16 - take * 0.16) * pace
        let cycle = first + glance + second + pause
        let moment = max(0, elapsed).truncatingRemainder(dividingBy: cycle)
        if moment < first {
            (pose, time, duration) = (primary, moment, first)
        } else if moment < first + glance {
            (pose, time, duration) = (.idle, moment - first, glance)
        } else if moment < first + glance + second {
            let next: Pose = primary == .think && (variant + Int(elapsed / cycle)).isMultiple(of: 2)
                ? .read : .think
            (pose, time, duration) = (next, moment - first - glance, second)
        } else {
            (pose, time, duration) = (.idle, moment - first - glance - second, pause)
        }
    }
}

struct Phrase: Codable, Equatable, Identifiable {
    let source: String
    let translated: String
    let direction: String
    let clip: String?
    var entryID: String? = nil
    var id: String { clip ?? "\(direction).\(entryID ?? source)" }
}

struct Cue: Equatable {
    let pose: Pose
    let title: String
    let text: String
    let seconds: Double
    let sound: String?
    let phrase: Phrase?
    let additions: [String]

    init(_ pose: Pose, _ title: String, _ seconds: Double) {
        self.init(pose, title, "", seconds)
    }

    init(_ pose: Pose, _ title: String, _ text: String, _ seconds: Double,
         sound: String? = nil, phrase: Phrase? = nil, items: [String] = []) {
        self.pose = pose
        self.title = title
        self.text = text
        self.seconds = seconds
        self.sound = sound
        self.phrase = phrase
        self.additions = items
    }
}

protocol DialogueSource {
    func cues(for example: Example) -> [Cue]
}

/// Only the demo knows the simulated partner's next sentence.
struct LocalDialogue: DialogueSource {
    func cues(for example: Example) -> [Cue] {
        switch example {
        case .london:
            return [
                Cue(.listen, "Du · Demo", "Pass und Ladekabel für London, bitte.", 2.8),
                Cue(.write, "Notiere", 0.88),
                Cue(.speak, "Packliste", "Pass und Ladekabel stehen drauf. Was fehlt noch?", 3.8,
                    sound: "pack", items: ["Pass", "Ladekabel"]),
                Cue(.listen, "Du · Demo", "Und den Adapter.", 1.65),
                Cue(.write, "Ergänze", 0.68),
                Cue(.speak, "Lumi", "Der Adapter ist dabei.", 2, sound: "adapter", items: ["Adapter"]),
                Cue(.joy, "Gepackt?", "Deine Liste ist fertig.", 1.6)
            ]
        case .talk:
            return [
                Cue(.listen, "Du · Demo", "Morgen ist mein Vortrag. Ich bin echt nervös.", 3.2),
                Cue(.think, "Überlege", 0.72),
                Cue(.speak, "Lumi", "Möchtest du üben oder erst mal erzählen?", 2.8, sound: "prompt")
            ]
        case .practice:
            return [
                Cue(.listen, "Du · Demo", "Lass uns den Einstieg üben.", 1.9),
                Cue(.speak, "Lumi", "Wie würdest du es einem Freund erklären?", 3.2, sound: "practice")
            ]
        case .tell:
            return [
                Cue(.listen, "Du · Demo", "Ich verliere gleich am Anfang den Faden.", 2.65),
                Cue(.speak, "Lumi", "An welcher Stelle passiert dir das?", 2.6, sound: "tell")
            ]
        case .house:
            return [
                Cue(.listen, "Du · Demo", "Plan mir ein Baumhaus für zwei.", 2.5),
                Cue(.read, "Lesen", 2.7), Cue(.think, "Überlege", 1.8),
                Cue(.count, "Rechnen", 2.4), Cue(.build, "Bauen", 3.1),
                Cue(.write, "Schreiben", 2.8), Cue(.joy, "Fertig!", 1.5)
            ]
        case .english, .spanish:
            return restaurant(spanish: example == .spanish)
        case .shake:
            return [Cue(.shake, "Schütteln", 19.2)]
        case .greeting:
            return [Cue(.joy, "Hallo!", 1.34)]
        }
    }

    private func restaurant(spanish: Bool) -> [Cue] {
        let language: TravelLanguage = spanish ? .spanish : .english
        let lengths = [3.25, 3.6, 2.9, 3.7, 2.6, 2.2]
        return language.restaurantDialogue.enumerated().flatMap { index, turn -> [Cue] in
            let item = index * 2
            let pair = turn.phrase(fromGerman: turn.guest)
            return [
                Cue(.listen, turn.guest ? "Du · Demo" : "Kellner", pair.source, lengths[item], sound: turn.phrase(fromGerman: !turn.guest).clip),
                Cue(.speak, pair.direction, pair.translated, lengths[item+1], sound: pair.clip, phrase: pair)
            ]
        }
    }
}

struct PackingReply: DialogueSource {
    let additions: [String]

    func cues(for example: Example) -> [Cue] {
        let text = additions.count == 1 ? "Neu auf der Liste\n\(additions[0])" : "\(additions.count) Dinge ergänzt."
        return [Cue(.write, "Ergänze", 0.95), Cue(.idle, "Packliste", text, 1.65)]
    }
}
