import AVFoundation
import Foundation
import Observation
import UIKit

/// A direct, explicitly initiated foreground conversation. No WCSession,
/// cloud client, file, or speech recognizer is needed to open the screen.
@MainActor @Observable
final class PhoneVoice {
    private(set) var dialog = PhoneDialog()
    private(set) var inputText = ""
    private(set) var answerText = ""
    private(set) var notice: String?
    private(set) var needsSettings = false
    private(set) var choices: BilingualTranscript?
    private(set) var echoControl = false
    private(set) var level = 0.0
    private(set) var scene: Performance?
    private(set) var pose: Pose = .idle
    private(set) var motionStart = Date.now
    private(set) var variant = 0
    private(set) var outputLanguage = "de-DE"
    private(set) var lastStep: String?
    private(set) var activeVoice: String?
    private(set) var interpreter = InterpreterInput.automatic
    @ObservationIgnored private var pendingPose: Task<Void, Never>?
    @ObservationIgnored private weak var device: OnDevice?
    @ObservationIgnored private weak var relay: PhoneRelay?
    @ObservationIgnored private let sound = LiveSound()
    @ObservationIgnored private var startTask: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var warmup: Task<Void, Never>?
    @ObservationIgnored private var recognition: LiveUtterance?
    @ObservationIgnored private var assistant = PhoneAssistant()
    @ObservationIgnored private var response = SpokenResponse()
    @ObservationIgnored private var gate = LiveGate()
    @ObservationIgnored private var trace: VoiceTrace?
    private var trigger: LiveTrigger = .automatic
    private var flatInput = false
    @ObservationIgnored private var hold = 0
    @ObservationIgnored private var retry = false
    @ObservationIgnored private var animal = Companion.bird
    @ObservationIgnored private var language: TravelLanguage?
    @ObservationIgnored private var preference = 0
    @ObservationIgnored private var pause = 680
    @ObservationIgnored private var started = ContinuousClock.now
    @ObservationIgnored private var lastSignal = ContinuousClock.now
    @ObservationIgnored private var changed = ContinuousClock.now
    @ObservationIgnored private var lastExchange = ContinuousClock.now
    @ObservationIgnored var foreground = false

    var active: Bool { dialog.active }
    var muted: Bool { dialog.muted }
    var phase: PhoneDialog.Phase { dialog.phase }
    var mouth: Double { phase == .speaking ? sound.amplitude : 0 }
    var canMute: Bool { active && ![.permission, .starting, .choosing].contains(phase) }
    var figureAction: String? {
        if dialog.interruptible { return "Lumi unterbrechen" }
        guard !muted else { return nil }
        switch phase {
        case .listening: return "Satz manuell starten"
        case .hearing: return "Satz senden"
        default: return nil
        }
    }

    func tapFigure() {
        guard foreground, figureAction != nil else { return }
        if dialog.interruptible { interrupt(); return }
        guard !sound.outputPlaying else { return }
        if phase == .hearing {
            trigger = .finish
            trace?.mark(.submit)
        } else {
            gate.clear()
            trigger = .manual
            lastExchange = .now
            trace?.mark(.manual)
        }
    }

    var status: String {
        switch phase {
        case .idle: "Auf diesem iPhone"
        case .permission: "Freigabe"
        case .starting: "Starte Mikrofon …"
        case .listening: muted ? "Mikrofon aus" : flatInput ? "Kein Pegel" : "Höre zu"
        case .hearing: trigger == .manual ? "Zum Senden tippen" : "Ganz Ohr"
        case .recognizing: "Erkenne"
        case .choosing: "Welche Sprache?"
        case .thinking: language == nil ? "Überlege" : "Übersetze"
        case .showing: scene?.title ?? "Lumi"
        case .speaking: language == nil ? "Spreche" : outputLanguage == "de-DE" ? "Auf Deutsch" : "Auf " + (language?.title ?? "")
        }
    }

    private func animate(_ value: Pose) {
        pendingPose?.cancel()
        pendingPose = nil
        if value.hasFrames, let id = dialog.turn {
            pendingPose = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
                guard let self, self.dialog.turn == id, self.phase == .thinking, self.scene == nil else { return }
                self.show(value)
            }
        } else if pose != value || scene != nil {
            show(value)
        }
    }

    private func show(_ value: Pose) {
        if value.hasFrames { variant = (variant + Int.random(in: 1...2)) % 3 }
        motionStart = .now
        pose = value
    }

    func start(device: OnDevice, relay: PhoneRelay, animal: Companion, language: TravelLanguage?) {
        guard foreground, !active, !device.requestingPermission else { return }
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["LUMI_SILENT"] != "1" else {
            notice = "Stumme Vorschau. Das Mikrofon bleibt aus."
            return
        }
        #endif
        let id = UUID()
        notice = nil
        needsSettings = false
        lastStep = nil
        guard relay.reservePhone(id) else {
            notice = "Lumi ist auf der Watch beschäftigt. Beende dort zuerst das Gespräch."
            return
        }
        guard dialog.begin(id) else { relay.releasePhone(id); return }
        trace = VoiceTrace(id: id, device: .phone, mode: language == nil ? .live : .translation)
        trace?.save(.permission)
        self.device = device
        self.relay = relay
        self.animal = animal
        self.language = language
        preference = UserDefaults.standard.integer(forKey: "speech.pause")
        retry = false
        lastStep = "Spracherkennung"
        startTask = Task { [weak self] in
            let needed = ["de-DE"] + (language.map { [$0.localeID] } ?? [])
            let granted = await device.authorizeSpeech(needing: needed)
            guard let self, self.dialog.session == id, !Task.isCancelled else { return }
            if !granted {
                self.trace?.mark(.denied)
                if device.permission == .notDetermined {
                    self.stop("Freigabe ausstehend. Prüfe die Spracherkennung in Lumi Live.")
                    return
                }
                self.needsSettings = device.permission == .denied
                self.stop(device.permission == .restricted ? "Die Spracherkennung ist auf diesem iPhone gesperrt." :
                    "Erlaube die Spracherkennung in den Einstellungen für Lumi.")
                return
            }
            guard await self.waitForForeground(id) else { return }
            if let language {
                self.interpreter = InterpreterInput(other: language.localeID,
                                                    installed: device.speechLanguages.map(\.rawValue))
                if self.interpreter == .missing {
                    self.trace?.mark(.blocked)
                    self.stop("Öffne „Übersetzen einrichten“ und lade die Sprachen für das Gespräch.")
                    return
                }
            } else if !device.speechLanguages.contains(.german) {
                self.trace?.mark(.blocked)
                self.stop("Prüfe in Lumi Live die lokale Spracherkennung für Deutsch.")
                return
            }
            self.lastStep = "Mikrofonfreigabe"
            let allowed: Bool
            do { allowed = try await MicrophonePermission.request() }
            catch {
                if self.dialog.session == id { self.stop("Freigabe ausstehend. Prüfe den Mikrofonzugriff für Lumi.") }
                return
            }
            guard self.dialog.session == id, !Task.isCancelled else { return }
            guard allowed else {
                self.trace?.mark(.denied)
                self.needsSettings = true
                self.stop("Erlaube Lumi den Mikrofonzugriff in den iPhone-Einstellungen.")
                return
            }
            guard await self.waitForForeground(id), self.dialog.authorized(id) else { return }
            self.started = .now
            self.lastExchange = .now
            self.startTimer(id)
            await self.open(id)
        }
    }

    private func waitForForeground(_ id: UUID) async -> Bool {
        for _ in 0..<50 {
            guard dialog.session == id, !Task.isCancelled else { return false }
            if foreground, UIApplication.shared.applicationState == .active { return true }
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return false }
        }
        if dialog.session == id { stop("Öffne Lumi und starte das Gespräch erneut.") }
        return false
    }

    private func open(_ id: UUID) async {
        guard foreground, dialog.session == id else { return }
        trace?.save(retry ? .plain : .echo)
        lastStep = retry ? "Mikrofon ohne Echofilter" : "iPhone-Mikrofon"
        changed = .now
        lastSignal = .now
        do {
            try await sound.start(rate: 16_000, voiceProcessing: !retry, progress: { [weak self] step in
                guard let self, self.dialog.session == id else { return }
                self.lastStep = step
                self.lastSignal = .now
            }) { [weak self] frame, power in
                guard let self, self.dialog.session == id else { return }
                self.observe(frame, power: power, session: id)
            } configurationChanged: { [weak self] in
                guard let self, self.dialog.session == id else { return }
                self.trace?.mark(.routeChange)
                self.recover(id, "Der Tonweg hat gewechselt. Bitte starte erneut.")
            } onFailure: { [weak self] issue, step in
                if self?.dialog.session == id {
                    self?.trace?.mark(step)
                    self?.stop(issue)
                }
            }
            guard dialog.session == id, !Task.isCancelled else { return }
            if relay?.voiceStyle != nil { Task { await NeuralVoice.shared.prepare() } }
            echoControl = sound.hasEchoControl
            trace?.input = sound.inputInfo
            startTask = nil
        } catch {
            guard dialog.session == id, !Task.isCancelled else { return }
            trace?.mark(error is StartupTimeout ? .timeout : .captureError, code: (error as NSError).code)
            if error is StartupTimeout { stop("Der Mikrofonstart dauert zu lange. Bitte versuche es erneut."); return }
            recover(id, "Das iPhone-Mikrofon konnte nicht starten (AV \((error as NSError).code)).")
        }
    }

    private func recover(_ id: UUID, _ message: String) {
        guard !retry, foreground, phase == .starting else { stop(message); return }
        retry = true
        trace?.mark(.retry)
        trace?.signal = VoiceSignal()
        gate = LiveGate()
        sound.stop()
        startTask?.cancel()
        lastSignal = .now
        startTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
            await self?.open(id)
        }
    }

    private func startTimer(_ id: UUID) {
        timer = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.dialog.session == id else { return }
                tick += 1
                self.check(id)
                if tick.isMultiple(of: 3) { self.trace?.save() }
            }
        }
    }

    private func check(_ id: UUID) {
        guard foreground else { stop("Lumi wurde verlassen. Mikrofon aus."); return }
        let now = ContinuousClock.now
        if ProcessInfo.processInfo.thermalState == .critical { stop("Das iPhone ist zu warm. Bitte warte kurz."); return }
        if started.duration(to: now) >= LiveRoute.local.maximumDuration {
            stop(LiveRoute.local.timeLimitMessage, problem: false)
        } else if !muted && choices == nil && lastSignal.duration(to: now) > .seconds(5) {
            trace?.mark(.noInput)
            recover(id, "Das Mikrofon liefert kein Signal. Prüfe das angeschlossene Audiogerät.")
        } else if phase == .listening || phase == .choosing {
            if phase == .listening, !muted, !flatInput, trigger == .automatic, let signal = trace?.signal, signal.flat {
                trace?.mark(.flat)
                if signal.flatFromStart, !retry, echoControl, dialog.reopenInput(id) {
                    recover(id, "Das Mikrofon liefert keinen Pegel.")
                    return
                }
                flatInput = true
            }
            if lastExchange.duration(to: now) > .seconds(60) {
                trace?.mark(.idle)
                stop("Eine Minute Pause. Mikrofon aus.", problem: false)
            }
        } else if changed.duration(to: now) > .seconds(phase == .recognizing ? 22 : 65) {
            trace?.mark(.timeout)
            stop("Das dauert zu lange. Bitte starte das Gespräch erneut.")
        }
    }

    private func observe(_ frame: Data, power: Double, session: UUID) {
        lastSignal = .now
        if phase == .starting {
            dialog.ready(session)
            trace?.mark(.input)
            trace?.save(.listening)
            lastStep = "Mikrofon aktiv"
            lastExchange = .now
            animate(.listen)
        }
        guard foreground, !muted, choices == nil else { return }
        if sound.outputPlaying && !echoControl {
            hold = 5
            gate.clear()
            return
        }
        if hold > 0 { hold -= 1; return }
        if phase == .hearing || phase == .listening {
            trace?.signal.observe(power: power, threshold: gate.threshold)
            if flatInput && power > -100 {
                flatInput = false
                trace?.mark(.input)
            }
            let next = min(1, max(0, (power + 54) / 44))
            if abs(next - level) > 0.04 { level = level * 0.46 + next * 0.54 }
        }
        let input = LocalVoiceInput(recognizing: phase == .recognizing, answering: dialog.mayInterrupt, echo: echoControl)
        guard input != .pause else { gate.clear(); return }
        let event = gate.update(frame, power: power, speaking: input == .interrupt, pause: pause, trigger: trigger)
        if event.starts {
            if input == .interrupt { trace?.mark(.interrupt) }
            beginTurn()
        }
        guard let id = dialog.turn, phase == .hearing else { return }
        if event.cutShort {
            trace?.mark(.discarded)
            resume(id, message: "Bitte sprich in kürzeren Abschnitten.")
            return
        }
        do {
            if let data = event.send { try recognition?.append(data) }
            if event.ends, dialog.commit(id) {
                trigger = .automatic
                trace?.save(.commit)
                changed = .now
                lastStep = "Sprache erkennen"
                level = 0
                recognition?.commit()
            }
        } catch {
            trace?.mark(.recognitionError, code: (error as NSError).code)
            stop(error.localizedDescription)
        }
    }

    private func beginTurn() {
        let id = UUID()
        guard dialog.beginTurn(id) else { return }
        trace?.save(.onset)
        discardWork()
        inputText = ""
        answerText = ""
        notice = nil
        changed = .now
        lastStep = "Satz begonnen"
        animate(.listen)
        pause = language == nil ? LivePhrasing.pauseMilliseconds("", preference: preference)
            : LivePhrasing.interpreterPause(preference: preference)
        if language == nil, let device, device.usesBundledModel {
            warmup = Task { await device.prepareForSpeech() }
        }
        do {
            let locale = language.map { interpreter.oneWayLocale(other: $0.localeID) ?? $0.localeID } ?? "de-DE"
            recognition = try LiveUtterance(turn: id, language: locale,
                                            interpreting: language != nil && interpreter == .automatic,
                                            dictation: device?.dictationLocales ?? [:], diagnose: { [weak self] step, code in
                guard let self, self.dialog.turn == id else { return }
                self.trace?.mark(step, code: code)
            }) { [weak self] event, text, pair in
                guard let self, self.dialog.turn == id else { return }
                self.receive(id, event, text, pair)
            }
        } catch {
            trace?.mark(.recognitionError, code: (error as NSError).code)
            stop(error.localizedDescription)
        }
    }

    private func receive(_ id: UUID, _ event: LivePacket.Event, _ text: String, _ pair: BilingualTranscript?) {
        if event == .partial, phase == .hearing {
            trace?.save(.partial)
            if language == nil { pause = LivePhrasing.pauseMilliseconds(text, preference: preference) }
            return
        }
        guard phase == .recognizing else { return }
        trace?.mark(event == .problem ? .recognitionError : event == .empty ? .empty : .recognized)
        recognition = nil
        switch event {
        case .recognized where language == nil:
            if LivePhrasing.endsSession(text) { stop(); return }
            answer(text, id: id, fromGerman: true)
        case .recognized where language != nil && (interpreter == .german || interpreter == .other):
            if LivePhrasing.endsInterpretation(text) { stop(); return }
            answer(text, id: id, fromGerman: interpreter == .german)
        case .interpreted where interpreter == .automatic:
            guard let language, let pair, pair.valid, pair.otherLocale == language.localeID else {
                stop("Das Sprachpaar stimmt nicht überein. Starte die Übersetzung erneut.")
                return
            }
            if [pair.german, pair.foreign].compactMap({ $0?.text }).contains(where: LivePhrasing.endsInterpretation) {
                stop()
                return
            }
            if let source = pair.source(known: { language.knownPhrase($0, fromGerman: $1) != nil }),
               let sentence = pair[source] {
                answer(sentence, id: id, fromGerman: source == .german)
            } else if dialog.chooseLanguage(id) {
                gate.clear()
                sound.muteInput(true)
                choices = pair
                lastExchange = .now
                animate(.idle)
            }
        case .empty: resume(id, message: "Das habe ich nicht verstanden. Sag es bitte noch einmal.")
        case .problem: stop(text)
        default: break
        }
    }

    func choose(_ source: BilingualTranscript.Source) {
        guard let id = dialog.turn, phase == .choosing, let text = choices?[source] else { return }
        choices = nil
        lastSignal = .now
        sound.muteInput(false)
        answer(text, id: id, fromGerman: source == .german)
    }

    func repeatSentence() {
        guard phase == .choosing, let id = dialog.turn else { return }
        choices = nil
        lastSignal = .now
        sound.muteInput(false)
        resume(id)
    }

    private func answer(_ text: String, id: UUID, fromGerman: Bool) {
        guard let device else { stop("Bitte öffne Lumi erneut."); return }
        let performance = language == nil ? Performance.requested(by: text) : nil
        guard dialog.answer(id, showing: performance != nil) else { return }
        trace?.save(.thinking)
        inputText = text
        changed = .now
        lastStep = language == nil ? "Satz erkannt" : "Übersetzen"
        outputLanguage = fromGerman ? language?.localeID ?? "de-DE" : "de-DE"
        let request: RelayRequest
        if let language {
            animate(.read)
            if let phrase = language.knownPhrase(text, fromGerman: fromGerman) {
                deliver(phrase.translated, id: id)
                return
            }
            request = RelayRequest(kind: .translate, text: text,
                                   source: fromGerman ? "de-DE" : language.localeID, target: outputLanguage)
        } else if let performance {
            scene = performance
            animate(.idle)
            variant = (variant + Int.random(in: 1...2)) % 3
            work = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(performance.duration)) } catch { return }
                self?.resume(id, completed: true)
            }
            return
        } else if let local = assistant.answer(text, animal: animal) {
            animate(local.pose)
            deliver(local.text, id: id)
            return
        } else {
            animate(Act.working(on: text).pose)
            request = RelayRequest(kind: .chat, text: text, history: dialog.history)
            lastStep = device.modelName
        }
        work = Task { [weak self] in
            do {
                let answer = try await device.answer(request) { [weak self] first in
                    guard let self, self.dialog.turn == id, !Task.isCancelled,
                          self.response.start(first) else { return }
                    self.answerText = first
                    self.speakNext(id)
                }
                guard let self, self.dialog.turn == id, !Task.isCancelled else { return }
                self.deliver(answer, id: id, question: request.kind == .chat ? text : nil)
            } catch {
                guard let self, self.dialog.turn == id, !Task.isCancelled else { return }
                self.stop(error.localizedDescription)
            }
        }
    }

    private func deliver(_ text: String, id: UUID, question: String? = nil) {
        do { try response.finish(text) }
        catch { stop(error.localizedDescription); return }
        if let question { dialog.remember(id, question: question, answer: text) }
        answerText = text
        speakNext(id)
    }

    private func speakNext(_ id: UUID) {
        guard dialog.turn == id, let session = dialog.session else { return }
        if let text = response.next() {
            lastStep = "Stimme vorbereiten"
            sound.speak(text, language: outputLanguage, session: session, style: relay?.voiceStyle,
                        diagnose: { [weak self] step in
                guard let self, self.dialog.turn == id else { return }
                self.trace?.save(step)
            }) { [weak self] voice in
                guard let self, self.dialog.turn == id else { return }
                self.activeVoice = voice
                self.dialog.speaking(id)
                self.trace?.save(.speaking)
                self.level = 0
                self.lastStep = "Antwort"
                self.changed = .now
                self.animate(.speak)
            } rendered: { [weak self] in
                guard let self, self.dialog.turn == id else { return }
                self.response.rendered()
                self.speakNext(id)
            }
        } else if response.drained {
            sound.whenDrained { [weak self] in self?.resume(id, completed: true) }
        }
    }

    private func discardWork() {
        pendingPose?.cancel()
        pendingPose = nil
        recognition?.cancel()
        recognition = nil
        work?.cancel()
        work = nil
        warmup?.cancel()
        warmup = nil
        scene = nil
        response = SpokenResponse()
        sound.cancelOutput()
    }

    private func resume(_ id: UUID, completed: Bool = false, message: String? = nil) {
        let played = phase == .speaking && completed
        guard dialog.resume(id, completed: completed) else { return }
        trigger = .automatic
        if played { trace?.mark(.played) }
        trace?.save(.listening)
        discardWork()
        gate.clear()
        if completed || message == nil { lastExchange = .now }
        if !completed { inputText = ""; answerText = "" }
        notice = message
        level = 0
        lastStep = "Mikrofon aktiv"
        animate(muted ? .idle : .listen)
    }

    func interrupt() {
        guard dialog.interruptible, let id = dialog.turn else { return }
        trace?.mark(.interrupt)
        if phase == .speaking { hold = 5 }
        resume(id)
    }

    func toggleMute() {
        guard canMute else { return }
        if dialog.toggleMute() {
            discardWork()
            inputText = ""
            answerText = ""
        }
        gate.clear()
        level = 0
        lastExchange = .now
        lastSignal = .now
        trigger = .automatic
        flatInput = false
        trace?.save(muted ? .muted : .resumed)
        sound.muteInput(muted)
        if phase == .listening { animate(muted ? .idle : .listen) }
    }

    func stop() { stop("Gespräch beendet. Mikrofon aus.", problem: false) }

    func stop(_ message: String, problem: Bool = true) {
        guard let id = dialog.session else { return }
        if problem { trace?.mark(.failure) }
        trace?.save(.ended)
        trace = nil
        trigger = .automatic
        flatInput = false
        dialog.end()
        activeVoice = nil
        timer?.cancel()
        timer = nil
        startTask?.cancel()
        startTask = nil
        sound.stop()
        discardWork()
        relay?.releasePhone(id)
        device = nil
        relay = nil
        level = 0
        echoControl = false
        gate = LiveGate()
        hold = 0
        assistant = PhoneAssistant()
        inputText = ""
        answerText = ""
        choices = nil
        notice = message
        if !problem { lastStep = nil }
        animate(.idle)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Render text and controls only. Never requests a permission or acquires a device.
    func applyLayoutExample(language: inout TravelLanguage?) {
        let env = ProcessInfo.processInfo.environment
        guard !active, env["LUMI_SILENT"] == "1", let example = env["LUMI_PHONE_LAYOUT"] else { return }
        if example == "denied" {
            needsSettings = true
            notice = "Erlaube Lumi den Mikrofonzugriff in den iPhone-Einstellungen."
            lastStep = "Mikrofonfreigabe"
            return
        }
        guard ["reply", "pair"].contains(example) else { return }
        let session = UUID(), id = UUID()
        guard dialog.begin(session), dialog.authorized(session) else { return }
        dialog.ready(session)
        guard dialog.beginTurn(id), dialog.commit(id) else { return }
        if example == "pair" {
            language = .english
            self.language = language
            guard dialog.chooseLanguage(id) else { return }
            choices = .typed("Hotel", other: "en-GB")
        } else {
            guard dialog.answer(id) else { return }
            inputText = "Wie geht’s dir?"
            answerText = "Bestens. Alle Federn sitzen. Und bei dir?"
            dialog.speaking(id)
            animate(.speak)
        }
    }
    #endif
}
