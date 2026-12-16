import Foundation

/// Only the spoken copy is normalized. Keep the displayed answer unchanged.
/// Count decomposed Unicode scalars, including the language tags, not bytes.
enum VoiceText {
    private static let budget = 108

    static func tagged(_ text: String, language: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LivePacket.languages.contains(language), !value.isEmpty,
              !value.contains("<"), !value.contains(">"), value.utf8.count <= 512 else { return nil }
        let lang = language.prefix(2)
        let ending = value.last.map { ".!?,;:…'\"".contains($0) } == true ? "" : "."
        let tagged = "<\(lang)>\(value)\(ending)</\(lang)>".decomposedStringWithCompatibilityMapping
        guard tagged.unicodeScalars.count <= 128 else { return nil }
        return tagged
    }

    static func segments(_ text: String, language: String) -> [String] {
        guard LivePacket.languages.contains(language) else { return [] }
        let locale = Locale(identifier: language)
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .spellOut
        let terms: (decimal: String, percent: String, euro: String, and: String)
        switch language {
        case "de-DE": terms = ("Komma", "Prozent", "Euro", "und")
        case "es-ES": terms = ("coma", "por ciento", "euros", "y")
        default: terms = ("point", "percent", "euros", "and")
        }
        var copy = text
        for (symbol, word) in [("%", terms.percent), ("€", terms.euro), ("&", terms.and)] {
            copy = copy.replacingOccurrences(of: symbol, with: " " + word + " ")
        }
        let decimal = language == "en-GB" ? "." : ","
        // Work backwards so ranges into the original stay valid.
        if copy.contains(where: \.isNumber),
           let numbers = try? NSRegularExpression(pattern: #"(?<![\p{L}\d])\d{1,12}(?:[.,]\d+)?(?![\p{L}\d])"#) {
            func spoken(_ part: Substring) -> String {
                guard let value = Int64(part) else { return String(part) }
                return formatter.string(from: NSNumber(value: value)) ?? String(part)
            }
            let original = copy
            let matches = numbers.matches(in: original, range: NSRange(original.startIndex..., in: original))
            for match in matches.reversed() {
                guard let index = Range(match.range, in: original) else { continue }
                let number = original[index]
                let parts = number.split(separator: Character(decimal))
                if parts.count == 1 && number.contains(where: { !$0.isNumber }) { continue }
                let whole = parts[0]
                var words = whole.first == "0" && whole.count > 1
                    ? whole.map { spoken(Substring(String($0))) }.joined(separator: " ") : spoken(whole)
                if parts.count > 1 {
                    words += " " + terms.decimal + " " + parts[1].map { spoken(Substring(String($0))) }.joined(separator: " ")
                }
                copy = (copy as NSString).replacingCharacters(in: match.range, with: words)
            }
        }
        let clean = copy.replacingOccurrences(of: "\u{00AD}", with: "").map { ch -> Character in
            if ch.isLetter || ch.isNumber || ".,!?:;-'".contains(ch) { return ch }
            if "–—‑".contains(ch) { return "-" }
            if "‘’".contains(ch) { return "'" }
            return " "
        }
        var result: [String] = []
        var phrase = ""
        var size = 0
        func flush() {
            if phrase.contains(where: { $0.isLetter || $0.isNumber }) { result.append(phrase) }
            phrase = ""
            size = 0
        }
        // Keep short replies together. Prefer complete sentences over mid-word cuts.
        for word in clean.split(separator: " ") {
            let count = String(word).decomposedStringWithCompatibilityMapping.unicodeScalars.count
            if !phrase.isEmpty && size + 1 + count > budget { flush() }
            if !phrase.isEmpty { phrase.append(" "); size += 1 }
            for ch in word {
                let n = String(ch).decomposedStringWithCompatibilityMapping.unicodeScalars.count
                if size + n > budget { flush() }
                if n <= budget { phrase.append(ch); size += n }
            }
            if let last = word.last, "!?.".contains(last) && size >= 24 { flush() }
        }
        flush()
        return result
    }
}
