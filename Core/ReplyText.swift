import Foundation

/// Keep early token fragments out of the transcript until the turn is complete.
struct ReplyText {
    enum Decision: Equatable {
        case partial(String)
        case sentence(String)
        case unusable
    }

    private var raw = ""
    private let question: String
    private static let prefaces: Set<String> = [
        "natürlich", "klar", "na klar", "selbstverständlich", "gerne", "gern",
        "sehr gerne", "sehr gern", "aber gerne", "aber gern", "kein problem"
    ]

    init(question: String) {
        self.question = Self.key(question)
    }

    mutating func receive(_ fragment: String, final: Bool = false) -> Decision {
        raw += fragment
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("Lumi:") {
            value = String(value.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !value.contains("<|"), !value.contains("<think>") else { return .unusable }
        // A cheerful introduction may arrive one or two tokens before the actual
        // idea. Don't end the turn or read it aloud as a complete answer.
        value = value.replacingOccurrences(of: "**", with: "")
        if let phrase = Self.firstSentence(in: value), Self.prefaces.contains(Self.key(phrase)) {
            value = value.dropFirst(phrase.count).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if Self.prefaces.contains(Self.key(value)), value.last.map({ ".!".contains($0) }) == true {
            return final ? .unusable : .partial("")
        }
        guard !value.isEmpty else { return final ? .unusable : .partial("") }

        let boundary = Self.firstSentence(in: value)
        let visible = boundary ?? value
        let words = visible.lowercased().split { $0.isWhitespace || $0.isPunctuation }
        if Self.isRepeating(words) { return .unusable }
        if boundary != nil || final {
            guard !words.isEmpty, Self.key(visible) != question else { return .unusable }
            return .sentence(visible)
        }
        return .partial(visible)
    }

    private static func key(_ value: String) -> String {
        value.lowercased().split { $0.isWhitespace || $0.isPunctuation }.joined(separator: " ")
    }

    private static func isRepeating(_ words: [Substring]) -> Bool {
        guard words.count >= 4 else { return false }
        for length in 1...min(12, words.count / 2) {
            let copies = length == 1 ? 4 : length <= 3 ? 3 : 2
            let start = words.count - length * copies
            guard start >= 0 else { continue }
            if words[start..<(words.count - length)].elementsEqual(words[(start + length)...]) {
                return true
            }
        }
        return false
    }

    private static func firstSentence(in text: String) -> String? {
        // Wait for the next word. A dot at the end of one token can be a decimal point.
        for i in text.indices where ".!?".contains(text[i]) {
            let next = text.index(after: i)
            guard next < text.endIndex, text[next].isWhitespace else { continue }
            let prefix = text[...i]
            if text[i] == "." {
                let last = prefix.dropLast().split(whereSeparator: \.isWhitespace).last ?? ""
                guard last.count > 1, last.last?.isNumber != true,
                      !["z.b", "bzw", "ca", "etc", "dr", "prof", "usw", "u.a"].contains(last.lowercased()) else { continue }
            }
            return String(prefix)
        }
        return nil
    }
}
