import Foundation

enum Act: String, CaseIterable, Identifiable, Sendable {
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

enum ShakeSegment: Int, CaseIterable, Identifiable, Sendable {
    case flip, sneeze, dizzy, bounce
    static let bounds = [0.0, 4.8, 9.2, 14.1, 19.2]
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .flip: "Kopfüber"
        case .sneeze: "Hatschi!"
        case .dizzy: "Schwindelig"
        case .bounce: "Noch mal!"
        }
    }
    var start: Double { Self.bounds[rawValue] }
    var duration: Double { Self.bounds[rawValue + 1] - start }
}

enum Performance: Equatable, Sendable {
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
