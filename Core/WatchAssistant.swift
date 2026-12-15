import Foundation

struct LocalAnswer {
    let text: String
    let pose: Pose
    var packing = false
}

struct WatchAssistant {
    enum Host { case watch, phone }
    private(set) var packing = false
    private var lastNumber: Decimal?
    private var lastGreeting: String?
    private var lastSmallTalk: String?

    mutating func answer(_ text: String, cards: inout Cards, animal: Companion = .bird, host: Host = .watch) -> LocalAnswer? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?, ")))
        let clean = trimmed.replacingOccurrences(of: #"^(?:hey[,\s]+)?lumi[,\s]+(?=\S)"#, with: "",
                                                options: [.regularExpression, .caseInsensitive])
        let key = clean.lowercased().replacingOccurrences(of: "’", with: "'")
        let followUp = packing
        packing = false
        if let result = calculate(LivePhrasing.numbersForCalculation(key)) { return result }
        lastNumber = nil

        switch key {
        case "hallo", "hallo lumi", "hi", "hey", "hey lumi", "lumi", "guten morgen", "guten abend":
            let options = ["Hey, ich bin ganz Ohr.", "Schön, dass du da bist. Was liegt an?", "Na, was machen wir heute?"]
            let greeting = options.filter { $0 != lastGreeting }.randomElement() ?? options[0]
            lastGreeting = greeting
            return LocalAnswer(text: greeting, pose: .joy)
        case "wer bist du", "wie heißt du", "wie heisst du", "wie ist dein name", "wer bist du denn":
            let place = host == .phone ? "auf deinem iPhone" : "auf deiner Uhr"
            let intro = animal == .bird ? "Ich bin Lumi, der Vogel \(place). Was liegt an?"
                : "Ich bin Lumi, das Eichhörnchen \(place). Was machen wir heute?"
            return LocalAnswer(text: intro, pose: .joy)
        case "wie geht es dir", "wie geht's dir", "wie gehts dir", "wie geht's", "wie gehts", "alles gut bei dir":
            let options = animal == .bird
                ? ["Bestens. Alle Federn sitzen. Und bei dir?", "Ganz munter. Was hast du heute vor?", "Ich bin ganz Ohr. Wie geht’s dir?"]
                : ["Pudelwohl. Ich hab sogar noch eine Nuss übrig. Und du?", "Hellwach. Was machen wir heute?", "Mir geht’s gut. Was gibt’s bei dir?"]
            let reply = options.filter { $0 != lastSmallTalk }.randomElement() ?? options[0]
            lastSmallTalk = reply
            return LocalAnswer(text: reply, pose: .joy)
        case "hilfe", "was kannst du", "was kannst du alles":
            if host == .phone {
                return LocalAnswer(text: "Frag mich etwas, lass mich rechnen oder sag „Zeig mir Freude“.", pose: .read)
            }
            return LocalAnswer(text: "Frag mich „Was ist 17 mal 6?“ oder sag „Zeig mir Freude“. Für freie Fragen kannst du ein Modell wählen.", pose: .read)
        case "danke", "danke lumi", "vielen dank": return LocalAnswer(text: "Sehr gern!", pose: .joy)
        case "wie spät ist es", "wie viel uhr ist es", "uhrzeit":
            return LocalAnswer(text: "Es ist \(Date.now.formatted(.dateTime.locale(Locale(identifier: "de_DE")).hour().minute())) Uhr.", pose: .read)
        case "welcher tag ist heute", "was für ein tag ist heute", "datum", "welches datum haben wir heute":
            let day = Date.now.formatted(.dateTime.locale(Locale(identifier: "de_DE")).weekday(.wide).day().month(.wide))
            return LocalAnswer(text: "Heute ist \(day).", pose: .read)
        case "packliste", "zeig meine packliste", "zeig mir meine packliste", "was steht auf meiner packliste", "was fehlt noch", "was muss ich noch einpacken":
            packing = true
            let open = cards.packing.filter { !cards.checked.contains($0) }
            let message: String
            if cards.packing.isEmpty { message = "Deine Liste ist noch leer. Was soll mit?" }
            else if open.isEmpty { message = "Alles gepackt!" }
            else { message = "Das fehlt noch. " + Self.names(open) }
            return LocalAnswer(text: message, pose: .read, packing: true)
        default: break
        }

        // A question or a negation must not be interpreted as a mutation.
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?"),
              key.range(of: #"\b(nicht|nichts|nie|niemals|keinesfalls|kein(e[nsmr]?)?|ohne|außer|ausser)\b"#,
                        options: .regularExpression) == nil else { return nil }
        let patterns = [
            #"^(?:bitte )?(?:setz[e]?|schreib[e]?|pack[e]?|nimm|leg[e]?) (.+?) auf (?:meine |die |unsere )?packliste(?: für .+)?$"#,
            #"^(?:bitte )?(?:pack[e]?|nimm) (.+?) (?:ein|mit)$"#,
            #"^(?:bitte )?(?:füg[e]?) (.+?) (?:zu (?:meiner |der )?packliste )?hinzu$"#,
            #"^packliste\s*[:\-]\s*(.+)$"#
        ]
        let suffix = followUp ? [#"^(?:und|noch|auch) (.+)$"#] : []
        for pattern in patterns + suffix {
            guard let item = Self.match(pattern, in: clean).first else { continue }
            let added = cards.add(item)
            packing = true
            let response = added.isEmpty ? "Das steht schon auf der Liste." :
                "Aufgeschrieben. \(Self.names(added))." + (followUp ? "" : " Was fehlt noch?")
            return LocalAnswer(text: response, pose: .write, packing: true)
        }
        let packed = Self.match(#"^(?:ich habe )?(?:(?:den|die|das) )?(.+?) (?:(?:ist|sind) )?(?:eingepackt|abgehakt)$"#, in: clean)
        if let name = packed.first, let item = cards.packing.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            if !cards.checked.contains(item) { cards.check(item) }
            packing = true
            let complete = cards.packing.count == cards.checked.count
            return LocalAnswer(text: complete ? "Alles gepackt!" : "Abgehakt. \(item).", pose: complete ? .joy : .write, packing: true)
        }
        return nil
    }

    private static func names(_ items: [String]) -> String {
        let first = items.prefix(6).formatted(.list(type: .and).locale(Locale(identifier: "de_DE")))
        return items.count > 6 ? first + " und \(items.count - 6) weitere Dinge" : first
    }

    private static func match(_ pattern: String, in text: String) -> [String] {
        guard let exp = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = exp.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return [] }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    private mutating func calculate(_ input: String) -> LocalAnswer? {
        let locale = Locale(identifier: "de_DE")
        var expression = input.replacingOccurrences(of: #"^(?:was (?:ist|sind|ergibt)|wie viel (?:ist|sind|ergibt)|rechne|und) "#,
                                                    with: "", options: .regularExpression)
        if let lastNumber, expression.range(of: #"^(plus|minus|mal|durch|get[e]ilt durch|[+×*/])"#, options: .regularExpression) != nil {
            expression = NSDecimalNumber(decimal: lastNumber).stringValue + " " + expression
        }
        let fields = Self.match(#"^(-?[0-9]{1,14}(?:[.,][0-9]{1,8})?)\s*(plus|minus|mal|durch|geteilt durch|prozent von|% von|[×*x/÷+\-−])\s*(-?[0-9]{1,14}(?:[.,][0-9]{1,8})?)$"#, in: expression)
        guard fields.count == 3,
              let lhs = Decimal(string: fields[0].replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")),
              let rhs = Decimal(string: fields[2].replacingOccurrences(of: ",", with: "."), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        let value: Decimal
        switch fields[1] {
        case "+", "plus": value = lhs + rhs
        case "-", "−", "minus": value = lhs - rhs
        case "*", "x", "×", "mal": value = lhs * rhs
        case "prozent von", "% von": value = lhs * rhs / 100
        default:
            guard rhs != 0 else {
                lastNumber = nil
                return LocalAnswer(text: "Durch null kann ich nicht teilen.", pose: .think)
            }
            value = lhs / rhs
        }
        lastNumber = value
        let formatted = value.formatted(.number.locale(locale).precision(.fractionLength(0...8)))
        return LocalAnswer(text: "Das ergibt \(formatted).", pose: .count)
    }
}

extension TravelLanguage {
    var localeID: String { self == .english ? "en-GB" : "es-ES" }

    func knownPhrase(_ input: String, fromGerman: Bool) -> Phrase? {
        func key(_ string: String) -> String {
            string.lowercased().replacingOccurrences(of: "’", with: "'")
                .replacingOccurrences(of: "ß", with: "ss")
                .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿?!¡.")))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let normalized = key(input)
        for topic in TravelTopic.allCases {
            if let pair = phrases(for: topic, fromGerman: fromGerman).first(where: { key($0.source) == normalized }) {
                return pair
            }
        }
        return nil
    }
}
