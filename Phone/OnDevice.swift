import Foundation
import FoundationModels
import NaturalLanguage
import Observation
import Speech
import Translation

enum PhoneLanguage: String, CaseIterable, Identifiable, Sendable {
    case german = "de-DE", english = "en-GB", spanish = "es-ES"

    var id: String { rawValue }
    var name: String {
        switch self {
        case .german: "Deutsch"
        case .english: "Englisch"
        case .spanish: "Spanisch"
        }
    }

    var language: Locale.Language { Locale.Language(identifier: rawValue) }
}

@MainActor @Observable
final class OnDevice {
    private(set) var permission = SFSpeechRecognizer.authorizationStatus()
    private(set) var requestingPermission = false
    private(set) var speechLanguages: [PhoneLanguage] = []
    private(set) var chatProblem: String?

    init() {
        refresh()
    }

    func refresh() {
        permission = SFSpeechRecognizer.authorizationStatus()
        chatProblem = Self.modelProblem()
        speechLanguages = permission == .authorized ? PhoneLanguage.allCases.filter {
            Self.recognizer(for: $0.rawValue) != nil
        } : []
    }

    func requestPermission() {
        guard !requestingPermission, SFSpeechRecognizer.authorizationStatus() == .notDetermined else {
            refresh()
            return
        }
        requestingPermission = true
        SFSpeechRecognizer.requestAuthorization { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.requestingPermission = false
                self?.refresh()
            }
        }
    }

    func answer(_ request: RelayRequest) async throws -> String {
        try await answer(request, firstSentence: { _ in })
    }

    func answer(_ request: RelayRequest, firstSentence: @escaping @MainActor (String) -> Void) async throws -> String {
        try Task.checkCancellation()
        guard request.valid, !request.cloud else {
            throw RelayFailure("Dieser Beitrag kann lokal nicht verarbeitet werden.")
        }
        let result: String
        switch request.kind {
        case .transcribe:
            guard let audio = request.audio else { throw RelayFailure("Die Aufnahme fehlt.") }
            let url = try recordingFile(audio)
            defer { try? FileManager.default.removeItem(at: url) }
            guard let transcript = try await transcribe(url, locale: request.source) else {
                throw RelayFailure("Ich konnte die Aufnahme lokal nicht verstehen.")
            }
            result = transcript.text
        case .interpret:
            throw RelayFailure("Bitte öffne den Dolmetscher.")
        case .translate, .chat:
            let text = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw RelayFailure("Bitte gib einen Satz ein.") }
            if request.kind == .translate {
                let fromGerman = request.source == PhoneLanguage.german.rawValue
                let other = fromGerman ? request.target : request.source
                let language = TravelLanguage.allCases.first { $0.localeID == other }
                if (fromGerman || request.target == PhoneLanguage.german.rawValue),
                   let phrase = language?.knownPhrase(text, fromGerman: fromGerman) {
                    result = phrase.translated
                } else {
                    result = try await Self.translate(text, from: request.source, to: request.target)
                }
            } else {
                result = try await chat(text, history: request.history, firstSentence: firstSentence)
            }
        }
        try Task.checkCancellation()
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RelayFailure("Ich habe keine Antwort erhalten. Bitte versuch es erneut.") }
        return trimmed
    }

    private static func recognizer(for locale: String) -> SFSpeechRecognizer? {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)),
              recognizer.locale.language.languageCode == Locale(identifier: locale).language.languageCode,
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else { return nil }
        return recognizer
    }

    func interpret(_ request: RelayRequest) async throws -> BilingualTranscript {
        try Task.checkCancellation()
        guard request.kind == .interpret, request.valid, let audio = request.audio else {
            throw RelayFailure("Für das Sprachpaar fehlt die Aufnahme.")
        }
        let url = try recordingFile(audio)
        defer { try? FileManager.default.removeItem(at: url) }
        let german = try await transcribe(url, locale: request.source)
        let foreign = try await transcribe(url, locale: request.target)
        try Task.checkCancellation()
        let pair = BilingualTranscript(otherLocale: request.target, german: german, foreign: foreign)
        guard pair.valid else { throw RelayFailure("Bitte sprich den Satz noch einmal.") }
        return pair
    }

    private func recordingFile(_ audio: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString).appendingPathExtension("m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try audio.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            throw RelayFailure("Das iPhone konnte die Aufnahme nicht bereitstellen.")
        }
        return url
    }

    private func transcribe(_ url: URL, locale: String) async throws -> RecognitionCandidate? {
        try Task.checkCancellation()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw RelayFailure("Erlaube die Spracherkennung in Lumi auf dem iPhone.")
        }
        guard let recognizer = Self.recognizer(for: locale) else {
            throw RelayFailure("Die lokale Spracherkennung für diese Sprache ist auf dem iPhone nicht verfügbar.")
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        return try await SpeechJob().run(recognizer, request: request)
    }

    private nonisolated static func translate(_ text: String, from source: String, to target: String) async throws -> String {
        let from = Locale.Language(identifier: source)
        let to = Locale.Language(identifier: target)
        switch await LanguageAvailability().status(from: from, to: to) {
        case .installed: break
        case .supported:
            throw RelayFailure("Lade zuerst das passende Sprachpaket in Lumi auf dem iPhone.")
        default:
            throw RelayFailure("Dieses Sprachpaar wird auf dem iPhone nicht unterstützt.")
        }
        try Task.checkCancellation()
        let session = TranslationSession(installedSource: from, target: to)
        do {
            return try await session.translate(text).targetText
        } catch {
            try Task.checkCancellation()
            throw RelayFailure("Die lokale Übersetzung ist fehlgeschlagen. Prüfe die Sprachpakete auf dem iPhone.")
        }
    }

    private static func modelProblem() -> String? {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return model.supportsLocale(Locale(identifier: PhoneLanguage.german.rawValue))
                ? nil : "Das lokale Modell unterstützt Deutsch derzeit nicht."
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return "Dieses iPhone unterstützt Apple Intelligence nicht."
            case .appleIntelligenceNotEnabled: return "Aktiviere Apple Intelligence in den iPhone-Einstellungen."
            case .modelNotReady: return "Das lokale Sprachmodell ist noch nicht bereit."
            @unknown default: return "Das lokale Sprachmodell ist derzeit nicht verfügbar."
            }
        }
    }

    private func chat(_ text: String, history: [RelayMessage],
                      firstSentence: @MainActor (String) -> Void) async throws -> String {
        chatProblem = Self.modelProblem()
        if let chatProblem { throw RelayFailure(chatProblem) }
        let instructions = """
            Du bist Lumi. Antworte auf Deutsch, warm und direkt, als würdest du mit mir sprechen.
            Duze mich. Nutze ein bis zwei kurze Sätze ohne Markdown.
            Beantworte klare Fragen direkt. Beende die Antwort ohne eine Bitte um Bestätigung.
            Frage nur nach, wenn dir eine wesentliche Information fehlt.
            Du kennst nur unser Gespräch und dein eigenes Wissen. Du kannst keine Aktionen ausführen,
            keine Apps oder Live-Daten abrufen und nichts dauerhaft speichern. Behaupte das auch nie.
            Sage offen, wenn du etwas nicht weißt.
            """
        var entries: [Transcript.Entry] = [
            .instructions(.init(segments: [.text(.init(content: instructions))], toolDefinitions: []))
        ]
        // Keep only completed turns. User content never becomes an instruction.
        var pending: Transcript.Segment?
        for message in history.suffix(6) {
            let segment = Transcript.Segment.text(.init(content: String(message.text.prefix(300))))
            if message.user {
                pending = segment
            } else if let prompt = pending {
                entries.append(.prompt(.init(segments: [prompt])))
                entries.append(.response(.init(assetIDs: [], segments: [segment])))
                pending = nil
            }
        }
        let session = LanguageModelSession(model: SystemLanguageModel.default, transcript: Transcript(entries: entries))
        do {
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.setLanguage(.german)
            var answer = ""
            var delivered = false
            try Task.checkCancellation()
            let stream = session.streamResponse(to: text, options: GenerationOptions(maximumResponseTokens: 140))
            for try await snapshot in stream {
                try Task.checkCancellation()
                // Each snapshot contains the entire answer generated so far.
                let previous = answer
                answer = snapshot.content
                if !delivered, let sentence = Self.openingSentence(in: answer, tokenizer: tokenizer),
                   previous.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(sentence),
                   answer.hasPrefix(previous), answer != previous {
                    try Task.checkCancellation()
                    delivered = true
                    firstSentence(sentence)
                    try Task.checkCancellation()
                }
            }
            try Task.checkCancellation()
            return answer
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try Task.checkCancellation()
            chatProblem = Self.modelProblem()
            throw RelayFailure(chatProblem ?? "Das lokale Modell konnte nicht antworten. Versuche eine kürzere Frage.")
        }
    }

    private static let abbreviations: Set<String> = [
        "abb", "abs", "allg", "apr", "art", "aufl", "aug", "bsp", "bspw", "bzw", "ca", "dez",
        "di", "dipl", "do", "dr", "etc", "evtl", "feb", "fr", "ggf", "hr", "inkl", "jan", "jr",
        "jul", "jun", "kap", "mär", "max", "mi", "min", "mio", "mo", "mrd", "nov", "nr", "okt",
        "prof", "rd", "sa", "sep", "sept", "so", "sog", "st", "std", "str", "tel", "usw", "vgl", "zzgl"
    ]

    private static func openingSentence(in snapshot: String, tokenizer: NLTokenizer) -> String? {
        guard snapshot.contains(where: { ".!?".contains($0) }) else { return nil }
        let text = snapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        tokenizer.string = text
        let range = tokenizer.tokenRange(at: text.startIndex)
        let sentence = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix(sentence), let mark = sentence.last, ".!?".contains(mark),
              sentence.contains(where: \.isLetter) else { return nil }

        // A bare period can mark an ordinal, a date, an initial or an abbreviation.
        if mark == "." {
            guard let word = sentence.dropLast().split(whereSeparator: \.isWhitespace).last,
                  word.count >= 2, word.allSatisfy(\.isLetter),
                  !word.allSatisfy(\.isUppercase), !abbreviations.contains(word.lowercased()) else { return nil }
        }
        let rest = text.dropFirst(sentence.count)
        guard rest.first?.isWhitespace == true else { return nil }
        let next = rest.drop(while: \.isWhitespace).prefix(while: \.isLetter)
        guard next.count >= 2, next.first?.isUppercase == true else { return nil }
        return sentence
    }
}

// All terminal events pass through a single MainActor gate, including late callbacks after cancellation.
@MainActor
private final class SpeechJob {
    private var continuation: CheckedContinuation<RecognitionCandidate?, any Error>?
    private var recognition: SFSpeechRecognitionTask?
    private var timeout: Task<Void, Never>?

    func run(_ recognizer: SFSpeechRecognizer, request: SFSpeechURLRecognitionRequest) async throws -> RecognitionCandidate? {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
                    guard result?.isFinal == true || error != nil || result == nil else { return }
                    let candidate = RecognitionCandidate.finalResult(result)
                    Task { @MainActor in self?.finish(.success(candidate)) }
                }
                timeout = Task {
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    finish(.failure(RelayFailure("Die Spracherkennung dauert zu lange. Bitte versuch es erneut.")))
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }

    private func finish(_ result: Result<RecognitionCandidate?, any Error>) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        timeout = nil
        if case .failure = result { recognition?.cancel() }
        recognition = nil
        continuation.resume(with: result)
    }
}
