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
    private(set) var dictationLocales: [String: Locale] = [:]
    private(set) var installingSpeech: PhoneLanguage?
    private(set) var installationMessage: String?
    @ObservationIgnored private var inventory: Task<Void, Never>?
    @ObservationIgnored private var inventoryID = UUID()
    private(set) var chatProblem: String?
    private(set) var usesBundledModel = false
    @ObservationIgnored private let compactModel = WatchModel()

    var modelName: String { usesBundledModel ? "LFM2.5" : "Apple Intelligence" }

    private func refreshModel() {
        let problem = Self.modelProblem()
        usesBundledModel = problem != nil && WatchWeights.supported && WatchWeights.file != nil
        chatProblem = usesBundledModel ? nil : problem
    }

    func prepareForSpeech() async {
        if usesBundledModel { await compactModel.prepareForSpeech() }
    }

    init() {
        refresh()
    }

    func refresh() {
        refreshSpeech()
        refreshModel()
        if permission == .authorized { checkInventory() }
    }

    func refreshSpeech() {
        permission = SFSpeechRecognizer.authorizationStatus()
        if permission != .authorized {
            dictationLocales = [:]
            inventory?.cancel()
            inventory = nil
            inventoryID = UUID()
        }
        speechLanguages = permission == .authorized ? PhoneLanguage.allCases.filter {
            dictationLocales[$0.rawValue] != nil || Self.recognizer(for: $0.rawValue) != nil
        } : []
    }

    private func checkInventory() {
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["LUMI_SILENT"] != "1" else { return }
        #endif
        guard inventory == nil else { return }
        let id = UUID()
        inventoryID = id
        inventory = Task { [weak self] in
            let installed = await DeviceDictation.installed()
            guard let self, self.inventoryID == id, !Task.isCancelled else { return }
            self.inventory = nil
            self.dictationLocales = installed
            self.refreshSpeech()
        }
    }

    func installDictation(_ language: PhoneLanguage) async {
        guard permission == .authorized, installingSpeech == nil else { return }
        installingSpeech = language
        installationMessage = nil
        defer { installingSpeech = nil }
        do {
            try await DeviceDictation.install(language)
            inventory?.cancel()
            inventory = nil
            checkInventory()
            await inventory?.value
            guard dictationLocales[language.rawValue] != nil else {
                throw RelayFailure("Die Sprache ist noch nicht bereit. Bitte prüfe die Verfügbarkeit erneut.")
            }
            installationMessage = "\(language.name) ist für lokales Diktat bereit."
        } catch is CancellationError {
            installationMessage = "Der Download wurde beendet."
        } catch let failure as RelayFailure {
            installationMessage = failure.message
        } catch {
            installationMessage = "Der Download ist fehlgeschlagen (Code \((error as NSError).code)). Prüfe Internet und freien Speicher."
        }
    }

    func requestPermission() {
        guard !requestingPermission, SFSpeechRecognizer.authorizationStatus() == .notDetermined else {
            refresh()
            return
        }
        requestingPermission = true
        Task { await finishRequest() }
    }

    func authorizeSpeech(needing locales: [String]) async -> Bool {
        guard !requestingPermission else { return false }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            requestingPermission = true
            await finishRequest()
        } else {
            refresh()
        }
        // An optional language inventory must never stall a German call.
        if permission == .authorized {
            for _ in 0..<30 {
                guard !Task.isCancelled else { return false }
                if inventory == nil || locales.allSatisfy(speechLanguages.map(\.rawValue).contains) { break }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return false }
            }
        }
        return permission == .authorized
    }

    private func finishRequest() async {
        _ = try? await DeviceStartup<Void>().requestAccess { complete in
            SFSpeechRecognizer.requestAuthorization { @Sendable _ in complete(.success(())) }
        }
        requestingPermission = false
        refresh()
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
            let transcript = try await TemporaryInput.withFile(audio, extension: "m4a") { url in
                try await transcribe(url, locale: request.source)
            }
            guard let transcript else {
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

    static func recognizer(for locale: String) -> SFSpeechRecognizer? {
        guard PhoneLanguage(rawValue: locale) != nil else { return nil }
        let target = Locale(identifier: locale).language.languageCode
        func offline(_ id: String) -> SFSpeechRecognizer? {
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: id)),
                  recognizer.locale.language.languageCode == target,
                  recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else { return nil }
            return recognizer
        }
        // Keep the fast path for an already working language.
        if let exact = offline(locale) { return exact }
        let alternatives = OfflineLocale.candidates(for: locale, installed: SFSpeechRecognizer.supportedLocales().map(\.identifier))
        for candidate in alternatives where candidate.replacingOccurrences(of: "_", with: "-") != locale {
            if let recognizer = offline(candidate) { return recognizer }
        }
        return nil
    }

    /// The setup probe never asks for permission. Wait briefly for installed
    /// dictation assets before sending the authoritative list to the watch.
    func refreshForProbe() async {
        refresh()
        guard permission == .authorized else { return }
        for _ in 0..<20 {
            guard inventory != nil, speechLanguages.count < PhoneLanguage.allCases.count else { break }
            do { try await Task.sleep(for: .milliseconds(100)) } catch { break }
        }
    }

    func interpret(_ request: RelayRequest) async throws -> BilingualTranscript {
        try Task.checkCancellation()
        guard request.kind == .interpret, request.valid, let audio = request.audio else {
            throw RelayFailure("Für das Sprachpaar fehlt die Aufnahme.")
        }
        return try await TemporaryInput.withFile(audio, extension: "m4a") { url in
            let german = try await transcribe(url, locale: request.source)
            let foreign = try await transcribe(url, locale: request.target)
            try Task.checkCancellation()
            let pair = BilingualTranscript(otherLocale: request.target, german: german, foreign: foreign)
            guard pair.valid else { throw RelayFailure("Bitte sprich den Satz noch einmal.") }
            return pair
        }
    }

    private func transcribe(_ url: URL, locale: String) async throws -> RecognitionCandidate? {
        try Task.checkCancellation()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw RelayFailure("Erlaube die Spracherkennung in Lumi auf dem iPhone.")
        }
        let installed = dictationLocales[locale]
        if let recognizer = Self.recognizer(for: locale) {
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = false
            do {
                return try await SpeechJob().run(recognizer, request: request, language: locale)
            } catch {
                try Task.checkCancellation()
                guard installed != nil else { throw error }
            }
        }
        guard let installed else {
            throw RelayFailure("Lade die Diktatsprache in Lumi unter „Lokale Spracherkennung“ auf dem iPhone.")
        }
        do { return try await DeviceDictation.recognize(.file(url), locale: installed) }
        catch is CancellationError { throw CancellationError() }
        catch let failure as RelayFailure { throw failure }
        catch { throw RelayFailure(RecognitionIssue(error).description(for: locale)) }
    }

    private nonisolated static func translate(_ text: String, from source: String, to target: String) async throws -> String {
        let from = Locale.Language(identifier: source)
        let to = Locale.Language(identifier: target)
        switch await LanguageAvailability().status(from: from, to: to) {
        case .installed: break
        case .supported:
            throw RelayFailure("iPhone → Lumi → Übersetzen einrichten. Lade dort das passende Sprachpaar.")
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
        #if DEBUG && targetEnvironment(simulator)
        let environment = ProcessInfo.processInfo.environment
        if environment["LUMI_SILENT"] == "1", environment["LUMI_FORCE_COMPACT"] == "1" {
            return "Textprüfung ohne Apple Intelligence"
        }
        #endif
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
        refreshModel()
        if let chatProblem { throw RelayFailure(chatProblem) }
        // Choose from local availability before sending the prompt. Never
        // forward an Apple model error or a declined response to another model.
        if usesBundledModel {
            return try await compactModel.answer(text, history: history) { _ in }
        }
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
            refreshModel()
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

    func run(_ recognizer: SFSpeechRecognizer, request: SFSpeechURLRecognitionRequest,
             language: String) async throws -> RecognitionCandidate? {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
                    guard result?.isFinal == true || error != nil || result == nil else { return }
                    let candidate = RecognitionCandidate.finalResult(result)
                    let issue = error.map(RecognitionIssue.init)
                    Task { @MainActor in
                        if let issue, !issue.noWords, candidate == nil {
                            self?.finish(.failure(RelayFailure(issue.description(for: language))))
                        } else {
                            self?.finish(.success(candidate))
                        }
                    }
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
