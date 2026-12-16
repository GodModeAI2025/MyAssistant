import Foundation
import Observation

/// Relative times for the most recent turn. No text, audio, telemetry or disk writes.
struct TurnTiming {
    let spoken: Bool
    private let start = ContinuousClock.now
    var transcript: Int?
    var detectionDelay: Int?
    var firstText: Int?
    var fullText: Int?
    var firstWord: Int?

    var elapsed: Int {
        let value = start.duration(to: .now).components
        return Int(value.seconds * 1_000 + value.attoseconds / 1_000_000_000_000_000)
    }

    mutating func markText() {
        if firstText == nil { firstText = elapsed }
    }

    mutating func markVoice() {
        if firstWord == nil { firstWord = elapsed }
    }
}

@MainActor @Observable
final class Conversation {
    enum Phase { case ready, starting, listening, transcribing, choosingLanguage, thinking, speaking, failed }

    @ObservationIgnored weak var studio: Studio?
    let relay = WatchRelay()
    @ObservationIgnored private let microphone = VoiceCapture()
    var awaitingPermission: Bool { microphone.awaitingPermission }
    private(set) var startStep = ""
    @ObservationIgnored private let speech = SpeechOutput()
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var watchModel = WatchModel()
    @ObservationIgnored private var modelDeadline: Task<Void, Never>?
    @ObservationIgnored private var assistant = WatchAssistant()
    @ObservationIgnored private var turn = UUID()
    @ObservationIgnored private var preview: String?
    @ObservationIgnored private var remainder = ""
    @ObservationIgnored private var modelHistory: [RelayMessage] = []
    private(set) var phase: Phase = .ready
    private(set) var dialogueTurns = 0
    private(set) var language: TravelLanguage?
    private(set) var fromGerman = true
    private(set) var choices: BilingualTranscript?
    var recordingProblem: String? {
        if let message = relay.recordingProblem(language: "de-DE") { return message }
        guard let language else { return nil }
        guard relay.supportsLive else { return "Aktualisiere Lumi auf beiden Geräten." }
        return relay.recordingProblem(language: language.localeID)
    }
    private(set) var cloud = false
    private static var preferredDevice: AnswerDevice {
        AnswerDevice(rawValue: UserDefaults.standard.string(forKey: "chat.device") ?? "") ?? .watch
    }
    private(set) var device = Conversation.preferredDevice
    private var routing = AnswerRouting()
    private(set) var loadingModel = false
    private(set) var generating = false
    private(set) var canChangeDevice = false
    private var waitingForModel = false
    var needsModel: Bool { waitingForModel && !relay.installer.ready }
    var modelNowReady: Bool { waitingForModel && relay.installer.ready }
    private(set) var displayID = UUID()
    var usesWatch: Bool {
        language == nil && !cloud && routing.resolve(device, phone: relay.availability) == .watch
    }
    var sourceLabel: String {
        if cloud { return "Claude" }
        if !usesWatch { return "iPhone · Apple" }
        return relay.installer.ready ? WatchWeights.route : "Watch · Befehle"
    }
    private(set) var level = 0.0
    private(set) var history: [RelayMessage] = []
    private(set) var timing: TurnTiming?
    private(set) var prompt = ""
    private(set) var answer = ""
    private(set) var problem: String?
    private(set) var pair: Phrase?
    private(set) var origin = ""
    private(set) var pose: Pose = .idle
    private(set) var performance: Performance?
    private(set) var variant = 0
    private(set) var workVariant = 0
    private(set) var motionStart = Date.now
    private(set) var wordStart: Date?
    private(set) var wordLength = 0
    private(set) var responseKind: Pose = .idle

    var inputLocale: String { fromGerman ? "de-DE" : language?.localeID ?? "de-DE" }
    var outputLocale: String { fromGerman ? language?.localeID ?? "de-DE" : "de-DE" }
    var direction: String {
        guard let language else { return cloud ? "Claude" : usesWatch ? "Watch" : "iPhone" }
        return fromGerman ? "DE → \(language.rawValue)" : "\(language.rawValue) → DE"
    }
    var status: String {
        switch phase {
        case .ready:
            if let language { return pair?.direction ?? language.shortPair }
            if answer.isEmpty { return direction }
            return origin == WatchWeights.route ? "LFM2.5" : origin
        case .starting: return "Mikrofon"
        case .listening: return "Höre zu"
        case .transcribing: return "Erkenne"
        case .choosingLanguage: return "Sprache?"
        case .thinking:
            if loadingModel { return "Lade KI" }
            if generating && !answer.isEmpty { return "Schreibe" }
            return language == nil ? (cloud ? "Claude" : "Überlege") : "Übersetze"
        case .speaking: return language == nil ? "Spreche" : direction
        case .failed: return "Hinweis"
        }
    }

    func begin(_ language: TravelLanguage? = nil, cloud: Bool = false) {
        end()
        self.language = language
        self.cloud = language == nil && cloud
        relay.update()
    }

    func end() {
        clear()
        device = Self.preferredDevice
        language = nil
        cloud = false
        fromGerman = true
    }

    func useWatchForDraft(_ text: String) {
        guard language == nil, !cloud, history.isEmpty else { return }
        device = .watch
        submit(text)
    }

    func chooseDevice(_ selection: AnswerDevice) {
        guard device != selection else { return }
        clear()
        device = selection
        UserDefaults.standard.set(selection.rawValue, forKey: "chat.device")
    }

    func retryOnOtherDevice() {
        guard canChangeDevice && language == nil && !cloud else { return }
        let text = prompt
        chooseDevice(usesWatch ? .phone : .watch)
        submit(text)
    }

    func suspend() {
        stop()
        let previous = watchModel
        watchModel = WatchModel()
        Task { await previous.release() }
    }

    private func animate(_ activity: Pose) {
        if activity.hasFrames { workVariant = (workVariant + Int.random(in: 1...2)) % 3 }
        motionStart = .now
        pose = activity
    }

    func stop(keepDialogue: Bool = false) {
        if !keepDialogue { dialogueTurns = 0 }
        turn = UUID()
        work?.cancel()
        work = nil
        modelDeadline?.cancel()
        modelDeadline = nil
        loadingModel = false
        if generating || preview != nil { answer = ""; origin = "" }
        generating = false
        canChangeDevice = false
        waitingForModel = false
        microphone.cancel()
        speech.stop()
        relay.cancel()
        preview = nil
        choices = nil
        remainder = ""
        wordStart = nil
        level = 0
        problem = nil
        phase = .ready
        performance = nil
        animate(.idle)
    }

    func clear() {
        suspend()
        history.removeAll()
        modelHistory.removeAll()
        routing.reset()
        timing = nil
        assistant = WatchAssistant()
        clearDisplay()
    }

    private func clearDisplay() {
        displayID = UUID()
        prompt = ""
        answer = ""
        pair = nil
        origin = ""
        responseKind = .idle
    }

    #if DEBUG && targetEnvironment(simulator)
    func showStartingPreview() {
        guard studio?.audible == false, phase == .ready else { return }
        startStep = "Mikrofon starten"
        phase = .starting
    }
    #endif

    func startDialogue() {
        guard !cloud, studio?.audible == true else { return }
        dialogueTurns = 4
        record()
    }

    func record() {
        guard studio?.foreground == true, studio?.sheet == .live else { return }
        stop(keepDialogue: true)
        relay.update(syncInstaller: false)
        if let reason = recordingProblem {
            fail(reason)
            return
        }
        let id = turn
        clearDisplay()
        phase = .starting
        microphone.start(canRecord: { [weak self] in
            guard let self, self.turn == id, let studio = self.studio else { return false }
            return studio.foreground && studio.sheet == .live
        }, onStep: { [weak self] step in
            guard let self, self.turn == id else { return }
            self.startStep = step
        }) { [weak self] value in
            guard let self, self.turn == id, self.studio?.foreground == true else { return }
            if self.phase != .listening {
                self.phase = .listening
                self.animate(.listen)
            }
            self.level = value
        } onEnd: { [weak self] result in
            guard let self, self.turn == id else { return }
            switch result {
            case .failure(let error): self.fail(error.localizedDescription)
            case .success(let audio): self.transcribe(audio, id: id)
            }
        }
    }

    func finishRecording() {
        guard phase == .listening else { return }
        microphone.finish()
    }

    private func transcribe(_ audio: Data, id: UUID) {
        timing = TurnTiming(spoken: true)
        timing?.detectionDelay = microphone.detectionDelay
        phase = .transcribing
        level = 0
        animate(.read)
        work = Task { [weak self] in
            guard let self else { return }
            do {
                if let language {
                    let variants = try await relay.interpret(audio, other: language.localeID)
                    guard turn == id, !Task.isCancelled else { return }
                    if let elapsed = timing?.elapsed { timing?.transcript = elapsed }
                    work = nil
                    guard let detected = variants.source(known: { language.knownPhrase($0, fromGerman: $1) != nil }),
                          let text = variants[detected] else {
                        choices = variants
                        phase = .choosingLanguage
                        animate(.idle)
                        return
                    }
                    fromGerman = detected == .german
                    submit(text, fixedDirection: true, spoken: true)
                    return
                }
                let text = try await relay.ask(RelayRequest(kind: .transcribe, audio: audio, source: "de-DE"))
                guard turn == id, !Task.isCancelled else { return }
                if let elapsed = timing?.elapsed { timing?.transcript = elapsed }
                work = nil
                submit(text, fixedDirection: true, spoken: true)
            } catch {
                if turn == id && !Task.isCancelled { fail(error.localizedDescription) }
            }
        }
    }

    func useGerman(_ german: Bool) {
        guard phase == .choosingLanguage, let language else { return }
        let source: BilingualTranscript.Source = german ? .german : .foreign
        let text: String
        if let choices {
            guard choices.otherLocale == language.localeID, let selected = choices[source] else {
                fail("Bitte sprich den Satz noch einmal.")
                return
            }
            text = selected
        } else {
            text = prompt
        }
        fromGerman = german
        // Time spent waiting for a tap is not a recognition latency.
        if choices != nil { timing = nil }
        submit(text, fixedDirection: true, spoken: choices != nil)
    }

    func submit(_ input: String, fixedDirection: Bool = false, spoken: Bool = false) {
        guard let studio, studio.foreground else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        stop(keepDialogue: spoken)
        if !spoken { timing = TurnTiming(spoken: false) }
        if spoken && dialogueTurns > 0 && language != nil && LivePhrasing.endsInterpretation(text) {
            stop()
            return
        }
        if language == nil && spoken && dialogueTurns > 0 && ["stopp", "stop", "gespräch beenden", "schluss", "parar", "terminar"].contains(
            text.lowercased().trimmingCharacters(in: .punctuationCharacters)
        ) {
            stop()
            return
        }
        clearDisplay()
        guard text.count <= 1200 else { fail("Bitte kürze die Eingabe auf 1200 Zeichen."); return }
        prompt = text
        let request: RelayRequest
        if let language {
            if !fixedDirection {
                let sentence = BilingualTranscript.typed(text, other: language.localeID)
                guard let detected = sentence.source(known: { language.knownPhrase($0, fromGerman: $1) != nil }) else {
                    phase = .choosingLanguage
                    animate(.listen)
                    return
                }
                fromGerman = detected == .german
            }
            if let local = language.knownPhrase(text, fromGerman: fromGerman) {
                complete(local.translated, via: "Watch", pair: local, reaction: .read)
                return
            }
            request = RelayRequest(kind: .translate, text: text, source: inputLocale, target: outputLocale)
        } else {
            if let scene = Performance.requested(by: text) {
                dialogueTurns = 0
                variant = (variant + Int.random(in: 1...2)) % 3
                performance = scene
                animate(.idle)
                let id = turn
                work = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(scene.duration)) } catch { return }
                    guard let self, self.turn == id else { return }
                    self.performance = nil
                }
                return
            }
            var cards = studio.cards
            if let local = assistant.answer(text, cards: &cards, animal: studio.animal) {
                if cards != studio.cards { studio.cards = cards }
                complete(local.text, via: "Watch", reaction: local.pose)
                return
            }
            if !cloud {
                relay.update()
                if routing.begin(device, phone: relay.availability) == .watch {
                    askWatch(text)
                    return
                }
            }
            request = RelayRequest(kind: .chat, text: text, history: modelHistory, cloud: cloud)
        }

        let id = turn
        phase = .thinking
        animate(language != nil ? .read : Act.working(on: text).pose)
        work = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await relay.ask(request) { [weak self] sentence in
                    guard let self, self.turn == id, self.phase == .thinking else { return }
                    self.timing?.markText()
                    self.answer = sentence
                    self.origin = "iPhone"
                    if self.studio?.audible == true {
                        self.preview = sentence
                        self.say(sentence)
                    }
                }
                guard turn == id, !Task.isCancelled else { return }
                if request.kind == .chat {
                    // Private Watch commands and translation cards never enter model context.
                    modelHistory += [RelayMessage(user: true, text: text),
                                     RelayMessage(user: false, text: String(response.prefix(1200)))]
                    if modelHistory.count > 8 { modelHistory.removeFirst(2) }
                }
                let translated = language == nil ? nil : Phrase(source: text, translated: response,
                                                               direction: direction, clip: nil)
                complete(response, via: cloud ? "Claude" : "iPhone", pair: translated, reaction: .idle)
            } catch {
                if turn == id && !Task.isCancelled {
                    canChangeDevice = request.kind == .chat && !request.cloud && WatchWeights.supported
                    fail(error.localizedDescription)
                }
            }
        }
    }

    private func askWatch(_ text: String) {
        if WatchWeights.supported && !relay.installer.ready {
            waitingForModel = true
            canChangeDevice = true
            fail("Für freie Fragen fehlt noch das Watch-Modell.")
            return
        }
        let id = turn
        let engine = watchModel
        let context = modelHistory
        phase = .thinking
        generating = true
        animate(Act.working(on: text).pose)
        modelDeadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(45)) } catch { return }
            guard let self, self.turn == id, self.generating else { return }
            self.stop()
            self.canChangeDevice = true
            self.fail("Die Watch braucht zu lange. Bitte kürzer fragen oder das iPhone wählen.")
        }
        work = Task { [weak self] in
            do {
                let result = try await engine.answer(text, history: context) { [weak self] event in
                    guard let self, self.turn == id else { return }
                    switch event {
                    case .loading: self.loadingModel = true
                    case .generating: self.loadingModel = false
                    case .partial(let fragment):
                        if self.answer.isEmpty {
                            self.timing?.markText()
                            self.origin = WatchWeights.route
                            self.animate(.write)
                        }
                        self.answer = fragment
                    }
                }
                guard let self, self.turn == id, !Task.isCancelled else { return }
                self.modelDeadline?.cancel()
                self.generating = false
                self.loadingModel = false
                self.modelHistory += [RelayMessage(user: true, text: text), RelayMessage(user: false, text: result)]
                self.modelHistory = Array(self.modelHistory.suffix(4))
                self.complete(result, via: WatchWeights.route, reaction: .idle)
            } catch {
                guard let self, self.turn == id, !Task.isCancelled else { return }
                self.modelDeadline?.cancel()
                self.loadingModel = false
                self.generating = false
                self.answer = ""
                self.origin = ""
                self.canChangeDevice = true
                self.fail(error.localizedDescription)
            }
        }
    }

    private func complete(_ text: String, via route: String, pair: Phrase? = nil, reaction: Pose) {
        timing?.markText()
        if let elapsed = timing?.elapsed { timing?.fullText = elapsed }
        answer = text
        origin = route
        self.pair = pair
        responseKind = reaction
        // The transcript is in-memory and scoped to this conversation only.
        history += [RelayMessage(user: true, text: prompt), RelayMessage(user: false, text: text)]
        if history.count > 16 { history.removeFirst(2) }
        if let first = preview {
            preview = nil
            if text.hasPrefix(first) {
                let rest = text.dropFirst(first.count).trimmingCharacters(in: .whitespacesAndNewlines)
                if phase == .speaking {
                    remainder = rest
                } else if phase != .failed {
                    if rest.isEmpty { finishedSpeaking() }
                    else { say(rest) }
                }
                return
            }
        }
        phase = .ready
        if studio?.audible == true {
            say(answer)
        } else {
            respondSilently(reaction)
        }
    }

    func speak() {
        guard !answer.isEmpty, studio?.foreground == true, studio?.audible == true else { return }
        stop()
        say(answer, replay: true)
    }

    private func say(_ text: String, replay: Bool = false) {
        let id = turn
        phase = .speaking
        animate(responseKind == .idle ? .speak : responseKind)
        speech.speak(text, language: outputLocale) { [weak self] range in
            guard let self, self.turn == id else { return }
            if !replay && self.timing?.firstWord == nil { self.timing?.markVoice() }
            if self.pose != .speak { self.animate(.speak) }
            self.wordStart = .now
            self.wordLength = range.length
        } onEnd: { [weak self] success in
            guard let self, self.turn == id else { return }
            self.wordStart = nil
            if success && !self.remainder.isEmpty {
                let rest = self.remainder
                self.remainder = ""
                self.say(rest)
            } else if success && self.preview != nil {
                self.phase = .thinking
                self.animate(.think)
            } else if success {
                self.finishedSpeaking()
            } else {
                self.fail("Vorlesen unterbrochen. Der Text bleibt erhalten.")
            }
        }
    }

    private func finishedSpeaking() {
        phase = .ready
        guard dialogueTurns > 1, studio?.audible == true else {
            dialogueTurns = 0
            respondSilently(responseKind)
            return
        }
        dialogueTurns -= 1
        let id = turn
        animate(.idle)
        // Wait for the output route to settle before opening the next short recording.
        work = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
            guard let self, self.turn == id, self.phase == .ready, self.studio?.foreground == true,
                  self.studio?.sheet == .live, self.dialogueTurns > 0 else { return }
            self.record()
        }
    }

    private func respondSilently(_ activity: Pose) {
        animate(activity)
        guard activity.hasFrames else { return }
        let id = turn
        work = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1.3)) } catch { return }
            guard let self, self.turn == id else { return }
            self.animate(.idle)
        }
    }

    private func fail(_ message: String) {
        dialogueTurns = 0
        speech.stop()
        remainder = ""
        problem = message
        phase = .failed
        level = 0
        animate(.idle)
    }

    func mouth(at date: Date) -> Double {
        guard phase == .speaking, let wordStart else { return 0 }
        let age = date.timeIntervalSince(wordStart)
        let duration = min(0.65, 0.095 + 0.043 * Double(wordLength))
        guard age >= 0, age < duration else { return 0 }
        return min(1, (duration - age) * 13) * (0.2 + 0.73 * abs(sin(16 * age + 0.4)))
    }
}
