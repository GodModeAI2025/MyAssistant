import Foundation
import NaturalLanguage

/// Only finalized transcriptions leave the iPhone in interpreter mode.
/// An unavailable confidence is different from a measured low confidence.
struct RecognitionCandidate: Codable, Equatable, Sendable {
    let text: String
    let confidence: Double?

    init(_ text: String, confidence: Double? = nil) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.confidence = confidence
    }

    var valid: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            text.count <= 1200 && text.utf8.count <= 9600 &&
            confidence.map { (0...1).contains($0) } != false
    }
}

/// A pair belongs to one utterance. There is deliberately no "previous speaker".
struct BilingualTranscript: Codable, Equatable, Sendable {
    enum Source: Sendable { case german, foreign }
    let otherLocale: String
    let german: RecognitionCandidate?
    let foreign: RecognitionCandidate?

    static let otherLocales = ["en-GB", "es-ES"]

    var valid: Bool {
        Self.otherLocales.contains(otherLocale) && (german != nil || foreign != nil)
            && german?.valid != false && foreign?.valid != false
    }

    static func typed(_ text: String, other: String) -> Self {
        let value = RecognitionCandidate(text)
        return Self(otherLocale: other, german: value, foreign: value)
    }

    subscript(_ source: Source) -> String? {
        source == .german ? german?.text : foreign?.text
    }

    /// The caller can supply a phrasebook match without coupling transport
    /// code to the local cards. Never guess based on a forced two-language
    /// constraint alone. In particular names, numbers and "OK" stay ambiguous.
    func source(known: (String, Bool) -> Bool) -> Source? {
        guard valid else { return nil }
        let other: NLLanguage = otherLocale == "en-GB" ? .english : .spanish
        let same = german?.text.caseInsensitiveCompare(foreign?.text ?? "") == .orderedSame
        let germanHints = german.map { Self.hints($0.text) }
        let foreignHints = same ? germanHints : foreign.map { Self.hints($0.text) }
        func score(_ value: RecognitionCandidate?, hints: Hints?, language: NLLanguage) -> Double {
            guard let value, let hints, !hints.tokens.isEmpty else { return 0 }
            let exact = known(value.text, language == .german)
            let lexicon = Self.words(for: language)
            let matches = hints.tokens.intersection(lexicon).count
            let probability = hints.scores[language] ?? 0
            let acoustic = value.confidence ?? 0.5
            if exact { return 1.00 + acoustic * 0.42 }
            if hints.tokens.count == 1 && matches == 0 { return 0 }
            guard matches > 0 || probability >= 0.70 else { return 0 }
            // A short, unique greeting can be stronger than a statistical
            // language guess. Longer utterances benefit from both signals.
            let evidence = matches == 0 ? 0 : matches == 1 ? 0.68 : 0.85
            let linguistic = max(evidence, probability * 0.80) + (matches >= 2 ? 0.08 : 0)
            return linguistic + acoustic * 0.42
        }
        let de = score(german, hints: germanHints, language: .german)
        let foreignScore = score(foreign, hints: foreignHints, language: other)
        guard max(de, foreignScore) >= 0.76, abs(de - foreignScore) >= 0.13 else { return nil }
        return de > foreignScore ? .german : .foreign
    }

    private struct Hints {
        let tokens: Set<String>
        let scores: [NLLanguage: Double]
    }

    private static func hints(_ text: String) -> Hints {
        let tokens = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return Hints(tokens: tokens, scores: recognizer.languageHypotheses(withMaximum: 5))
    }

    // Only distinctive words. Cognates like "Hotel", "Taxi", "Bus" or "Bank"
    // are intentionally absent, as are articles shared by both languages.
    private static func words(for language: NLLanguage) -> Set<String> {
        switch language {
        case .german:
            ["hallo", "danke", "bitte", "tschüss", "ja", "nein", "genau", "gerne", "guten", "morgen",
             "abend", "tag", "entschuldigung", "ich", "wir", "ein", "eine", "einen", "den", "das", "der",
             "ist", "sind", "haben", "brauche", "möchte", "hätte", "kann", "können", "könnten", "für",
             "wo", "wie", "wann", "was", "wer", "warum", "viel", "kostet", "nicht", "auch", "noch",
             "wasser", "bahnhof", "rechnung", "heute", "links", "rechts", "später", "weiter", "zwei"]
        case .english:
            ["hello", "hi", "thanks", "thank", "please", "yes", "no", "sure", "bye", "goodbye", "sorry",
             "good", "morning", "evening", "you", "we", "the", "this", "that", "there", "is", "are",
             "would", "could", "can", "may", "have", "want", "need", "where", "how", "when", "what",
             "which", "who", "why", "much", "does", "to", "for", "and", "not", "also", "another",
             "water", "station", "bill", "today", "tomorrow", "left", "right", "later", "two"]
        default:
            ["hola", "gracias", "adiós", "buenos", "buenas", "días", "noches", "perdón", "sí", "no",
             "quiero", "quería", "quisiera", "necesito", "deseo", "favor", "puedo", "puede", "podría",
             "una", "el", "los", "las", "dónde", "cuánto", "cuándo", "qué", "cómo", "está", "hay",
             "cuesta", "para", "también", "agua", "estación", "cuenta", "hoy", "mañana", "dos"]
        }
    }
}
