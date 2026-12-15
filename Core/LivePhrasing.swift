import Foundation

/// Human pauses are not a fixed sentence boundary. Give an unfinished thought
/// more time. Only the final recognition result may invoke the assistant.
enum LivePhrasing {
    private static let continuations: Set<String> = [
        "äh", "ähm", "also", "und", "aber", "oder", "dass", "ob", "weil", "wenn", "wobei",
        "ich", "ichs", "du", "der", "die", "das", "dem", "den", "ein", "eine", "einen",
        "mit", "im", "in", "am", "um", "auf", "von", "für", "zum", "zur", "bitte",
        "geteilt", "plus", "mal", "minus", "durch", "prozent",
        "uh", "and", "or", "but", "because", "the", "a", "to", "with", "for",
        "y", "o", "pero", "porque", "para", "con", "el", "la", "una", "un"
    ]

    private static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    // In the interpreter there is no trustworthy partial text before the
    // second language is checked. Respect the user's setting without a draft.
    static func interpreterPause(preference: Int) -> Int {
        switch preference {
        case -1: 360
        case 1: 920
        default: 520
        }
    }

    static func pauseMilliseconds(_ draft: String, preference: Int) -> Int {
        let baseline = interpreterPause(preference: preference)
        let phrase = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = tokens(phrase).last else { return max(680, baseline) }
        if endsSession(phrase) { return min(baseline, 400) }
        if phrase.hasSuffix(",") || phrase.hasSuffix("…") || continuations.contains(last) {
            return max(baseline + 400, 900)
        }
        if phrase.hasSuffix("?") || phrase.hasSuffix("!") {
            return max(320, baseline - 120)
        }
        return baseline
    }

    /// "Stop" can itself be the sentence someone wants translated.
    static func endsInterpretation(_ final: String) -> Bool {
        let words = tokens(final)
        return words.contains("lumi") && endsSession(final)
    }

    static func endsSession(_ final: String) -> Bool {
        let text = tokens(final).joined(separator: " ")
        return ["stopp", "stop", "lumi stopp", "lumi stop", "stopp lumi", "stop lumi",
                "gespräch beenden", "lumi gespräch beenden", "beende das gespräch",
                "lumi beende das gespräch", "schluss", "tschüss lumi", "bis später lumi",
                "end conversation", "stop listening", "terminar", "terminar conversación"].contains(text)
    }

    /// Keep a single question's transcript in transient memory. Never rewrite a
    /// free-text prompt, a shopping list or a translation to contain digits.
    static func numbersForCalculation(_ expression: String) -> String {
        guard expression.range(of: #"\b(plus|minus|mal|durch|prozent)\b"#,
                               options: .regularExpression) != nil else { return expression }
        let parts = expression.split(whereSeparator: \.isWhitespace)
        guard parts.count <= 8 else { return expression }
        return parts.map { word in
            let key = String(word)
            if let number = numberWords[key] { return number }
            return key
        }.joined(separator: " ")
    }

    private static let numberWords: [String: String] = {
        let format = NumberFormatter()
        format.locale = Locale(identifier: "de_DE")
        format.numberStyle = .spellOut
        var words = ["ein": "1", "eins": "1", "zwo": "2", "hundert": "100", "tausend": "1000"]
        for n in 0...100 {
            if let text = format.string(from: NSNumber(value: n)) { words[text.lowercased()] = String(n) }
        }
        return words
    }()
}
