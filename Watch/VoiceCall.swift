import AVFoundation
import Foundation
import Observation

@MainActor @Observable
final class VoiceCall {
    enum Phase { case off, permission, connecting, listening, hearing, transcribing, choosingLanguage, thinking, speaking }

    @ObservationIgnored weak var studio: Studio?
    @ObservationIgnored private let sound = LiveSound()
    @ObservationIgnored private var channel: LiveChannel?
    @ObservationIgnored private var sessionID: UUID?
    @ObservationIgnored private var turn: UUID?
    @ObservationIgnored private var permission: Task<Void, Never>?
    private var openingRetry: Task<Void, Never>?
    private var openingSound: Task<Void, Never>?
    @ObservationIgnored private var inputMode = LiveInputMode(route: .local, preferEcho: true)
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var warmup: Task<Void, Never>?
    @ObservationIgnored private var model = WatchModel()
    @ObservationIgnored private var gate = LiveGate()
    @ObservationIgnored private var trace: VoiceTrace?
    private var trigger: LiveTrigger = .automatic
    private var flatInput = false
    private var showTapHint = false
    @ObservationIgnored private var gateHold = 0
    @ObservationIgnored private var buffer = Data()
    @ObservationIgnored private var assistant = WatchAssistant()
    @ObservationIgnored private var routing = AnswerRouting()
    @ObservationIgnored private var history: [RelayMessage] = []
    @ObservationIgnored private var pendingHistory: [RelayMessage] = []
    @ObservationIgnored private var phrases: [String] = []
    @ObservationIgnored private var opener: String?
    @ObservationIgnored private var rendering = false
    @ObservationIgnored private var finalized = false
    @ObservationIgnored private var started = ContinuousClock.now
    @ObservationIgnored private var lastActivity = ContinuousClock.now
    @ObservationIgnored private var lastExchange = ContinuousClock.now
    private(set) var keepListening = false
    private(set) var choices: BilingualTranscript?
    @ObservationIgnored private var lastInput = ContinuousClock.now
    @ObservationIgnored private var preference = 0
    @ObservationIgnored private var pause = 680
    @ObservationIgnored private var devices: AnswerDevice = .watch
    @ObservationIgnored private var interruptedTurn: UUID?
    @ObservationIgnored private var remoteInput = LiveRemoteInput()

    private(set) var route: LiveRoute = .local
    private(set) var activeVoice: String?
    private var selectedStyle: String?
    var preferredStyle: String? {
        guard UserDefaults.standard.object(forKey: "speech.preferPhoneVoice") as? Bool ?? true else { return nil }
        return studio?.conversation.relay.voiceStyle
    }
    private(set) var phase: Phase = .off
    private(set) var echoControl = false
    private(set) var muted = false
    private(set) var issue: String?
    private(set) var lastStep: String?
    private(set) var receivingInput = false
    private(set) var inputText = ""
    private(set) var reply = ""
    @ObservationIgnored private var source = ""
    private(set) var level = 0.0
    @ObservationIgnored private var timing: TurnTiming?
    private(set) var lastOutput: (timing: TurnTiming, source: String)?
    private(set) var motionStart = Date.now
    private(set) var pose: Pose = .idle
    private(set) var variant = 0
    private(set) var scene: Performance?
    private(set) var language: TravelLanguage?
    private var fromGerman = true
    private var interpreter = InterpreterInput.automatic
    @ObservationIgnored private var remoteCaption = ""
    @ObservationIgnored private var pendingPose: Task<Void, Never>?

    var pendingInput: InterpreterInput {
        guard let language else { return .automatic }
        #if DEBUG && targetEnvironment(simulator)
        if let layout = silentLayout { return layout }
        #endif
        return InterpreterInput(other: language.localeID, installed: studio?.conversation.relay.speechLocales)
    }

    private var streamLocale: String {
        guard let language else { return "de-DE" }
        return interpreter.oneWayLocale(other: language.localeID) ?? language.localeID
    }

    var title: String {
        guard let language else { return "Lumi Live" }
        if active, interpreter != .automatic { return direction ?? language.shortPair }
        return language.shortPair
    }


    var active: Bool { phase != .off }
    var connecting: Bool { phase == .permission || phase == .connecting }
    var progressText: String {
        if awaitingInput { return "Auf Signal warten" }
        if phase == .permission { return "Freigabe prüfen" }
        if phase == .connecting {
            if openingRetry != nil { return "Erneuter Start" }
            return openingSound == nil ? "iPhone verbinden" : lastStep ?? "Mikrofon starten"
        }
        if muted { return "Mikrofon aus" }
        if phase == .thinking || phase == .transcribing { return language == nil ? "Überlege …" : "Übersetze …" }
        if phase == .hearing { return trigger == .manual ? "Tippen zum Senden" : "Höre zu" }
        if phase == .listening, flatInput { return "Kein Pegel" }
        if phase == .listening, showTapHint { return "Sprich oder tippe" }
        if phase == .speaking { return label }
        return "Sprich einfach"
    }
    var figureAction: String? {
        if responseActive { return "Antwort unterbrechen" }
        guard route == .local, !muted, receivingInput, choices == nil else { return nil }
        switch phase {
        case .listening: return "Satz manuell starten"
        case .hearing: return "Satz senden"
        default: return nil
        }
    }

    func tapFigure() {
        guard figureAction != nil else { return }
        if responseActive { interrupt(); return }
        guard studio?.foreground == true, !sound.outputPlaying else { return }
        if phase == .hearing {
            trigger = .finish
            trace?.mark(.submit)
        } else {
            // A deliberate turn starts with the next frame, without preroll.
            gate.clear()
            trigger = .manual
            lastExchange = .now
            trace?.mark(.manual)
        }
    }

    var awaitingInput: Bool { phase == .listening && !receivingInput && !muted }
    var microphoneActive: Bool { active && !connecting && !muted && choices == nil && (echoControl || phase != .speaking) }
    func canContinue(in visibility: LiveVisibility) -> Bool {
        visibility.permits(route, optedIn: keepListening, connected: active && !connecting && receivingInput)
    }
    var responseActive: Bool { phase == .thinking || phase == .speaking || phase == .transcribing || scene != nil }
    private var incomingLanguage: String { fromGerman ? "de-DE" : language?.localeID ?? "de-DE" }
    private var outgoingLanguage: String { fromGerman ? language?.localeID ?? "de-DE" : "de-DE" }
    var direction: String? {
        guard let language else { return nil }
        return fromGerman ? "DE → \(language.rawValue)" : "\(language.rawValue) → DE"
    }
    var label: String {
        switch phase {
        case .off: return language?.shortPair ?? "Lumi Live"
        case .permission: return "Mikrofon"
        case .connecting: return openingSound != nil || openingRetry != nil ? "Mikrofon" : "Verbinde"
        case .listening: return muted ? "Stumm" : !receivingInput ? "Mikrofon …" : language?.shortPair ?? "Höre zu"
        case .hearing: return language?.shortPair ?? "Ganz Ohr"
        case .transcribing: return "Erkenne"
        case .thinking: return language != nil ? "Übersetze" : "Überlege"
        case .choosingLanguage: return "Sprache?"
        case .speaking: return direction ?? "Spreche"
        }
    }

    var caption: String {
        if let scene { return scene.title }
        if phase == .listening, flatInput { return "" }
        // Never redraw a scrolling paragraph for revisions of a partial transcript.
        return reply
    }

    var mouth: Double { phase == .speaking ? sound.amplitude : 0 }

    var modelHint: String? {
        guard language == nil, let talk = studio?.conversation else { return nil }
        let link = talk.relay
        let target = AnswerRouting().resolve(talk.device, phone: link.availability)
        if target == .phone {
            return link.phoneModelReady == true ? nil :
                "Prüfe das lokale Modell in Lumi auf dem iPhone. Befehle funktionieren schon jetzt."
        }
        guard !link.installer.ready else { return nil }
        if link.phoneModelReady == true {
            return "Befehle gehen auf der Watch. Für freie Fragen ist dein iPhone bereit."
        }
        return WatchWeights.supported
            ? "Befehle sind bereit. Installiere für freie Fragen LFM2.5 unter „KI-Modell“."
            : "Befehle sind bereit. Für freie Fragen verbinde das iPhone."
    }

    func prepare(language: TravelLanguage?) {
        end()
        self.language = language
        self.fromGerman = true
        issue = nil
        lastStep = nil
        lastOutput = nil
        timing = nil
        source = ""
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Layout-only readiness, never a fake live session.
    private var silentLayout: InterpreterInput? {
        let env = ProcessInfo.processInfo.environment
        guard env["LUMI_SILENT"] == "1", language != nil else { return nil }
        switch env["LUMI_EXAMPLE"] {
        case "pairLayout": return .automatic
        case "oneWayLayout": return .german
        default: return nil
        }
    }
    #endif

    func reason(_ choice: LiveRoute) -> String? {
        #if DEBUG && targetEnvironment(simulator)
        if silentLayout != nil && choice == .local { return nil }
        #endif
        guard let studio else { return "Öffne Lumi bitte erneut." }
        let link = studio.conversation.relay
        if !link.installed || !link.connected { return "Öffne Lumi auf dem gekoppelten iPhone." }
        if !link.availability.maySend { return "Schalte in Lumi auf dem iPhone die Watch-Verbindung ein." }
        if !link.supportsLive { return "Öffne die neueste Lumi-Version auf beiden Geräten." }
        if choice == .openAI {
            if language != nil { return "Für den Dolmetscher verwende Live lokal." }
            if !link.openAIEnabled { return "Richte OpenAI Live in Lumi auf dem iPhone ein." }
        } else if language != nil {
            if pendingInput == .missing {
                return "iPhone → Lumi → Übersetzen einrichten. Erlaube die Spracherkennung und lade die Sprachen."
            }
        } else if let reason = link.recordingProblem(language: "de-DE") {
            return reason
        }
        return studio.audible ? nil : "Schalte den Ton für Live ein."
    }

    func start(_ choice: LiveRoute, keepListening: Bool = false, preferEcho: Bool = true) {
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["LUMI_SILENT"] != "1" else { return }
        #endif
        guard let studio, studio.foreground, studio.sheet == .voice, !active else { return }
        let link = studio.conversation.relay
        link.update(syncInstaller: false)
        lastStep = nil
        let id = UUID()
        let mode: VoiceTrace.Mode = choice == .openAI ? .cloud : language == nil ? .live : .translation
        var attempt = VoiceTrace(id: id, device: .watch, mode: mode)
        if let reason = reason(choice) {
            issue = reason
            attempt.mark(.blocked)
            link.publishDiagnosis(attempt)
            return
        }
        attempt.mark(.permission)
        trace = attempt
        sessionID = id
        issue = nil
        inputMode = LiveInputMode(route: choice, preferEcho: preferEcho)
        receivingInput = false
        lastStep = "Mikrofonfreigabe"
        timing = nil
        lastOutput = nil
        selectedStyle = choice == .local ? preferredStyle : nil
        activeVoice = selectedStyle.map { "KI-Stimme " + $0 }
        interpreter = pendingInput
        fromGerman = interpreter != .other
        devices = studio.conversation.device
        route = choice
        self.keepListening = choice == .local && keepListening
        source = choice == .openAI ? "OpenAI" : language != nil ? "Lokal" : devices.name
        preference = UserDefaults.standard.integer(forKey: "speech.pause")
        phase = .permission
        permission = Task { [weak self] in
            guard self?.sessionID == id, !Task.isCancelled else { return }
            let granted: Bool
            do { granted = try await MicrophonePermission.request() }
            catch {
                if self?.sessionID == id { self?.end("Freigabe ausstehend. Prüfe den Mikrofonzugriff für Lumi.") }
                return
            }
            guard let self, self.sessionID == id, !Task.isCancelled else { return }
            if !granted { self.end("Bitte erlaube Lumi den Mikrofonzugriff in den Einstellungen.", step: .denied); return }
            // The grant callback can precede watchOS restoring the active scene.
            // Wait only inside this permission request, never record while inactive.
            let visible = await WatchTurnAudio.waitForForeground {
                self.studio?.foreground == true && self.studio?.sheet == .voice
            }
            guard self.sessionID == id, !Task.isCancelled else { return }
            guard visible else {
                self.end("Hebe die Uhr an und tippe noch einmal auf Start.")
                return
            }
            self.connect(id)
        }
    }

    private func connect(_ id: UUID) {
        guard let studio, studio.audible else { end(); return }
        phase = .connecting
        trace?.mark(.connecting)
        started = .now
        lastActivity = .now
        lastStep = "Verbindung zum iPhone"
        let transport = LiveChannel(id: id, route: route, localReply: { [weak self] packet in
            guard let self, self.sessionID == id, self.route == .local else { return }
            self.handle(packet)
        }) { [weak self] reason in
            if let self, self.sessionID == id {
                self.end(reason, step: .connectionLost, code: self.channel?.errorCode)
            }
        }
        channel = transport
        studio.conversation.relay.receiveLive = { [weak self] packet in
            guard let self, self.sessionID == id, self.route == .openAI,
                  self.channel?.take(packet) == true else { return false }
            self.handle(packet)
            return true
        }
        timer = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, self.sessionID == id else { return }
                tick += 1
                self.watchdog(heartbeat: tick.isMultiple(of: 3))
            }
        }
        if route == .openAI { transport.post(.openAI, text: studio.animal.rawValue) }
        else if let language, interpreter == .automatic { transport.post(.interpret, text: language.localeID) }
        else { transport.post(.local, text: streamLocale) }
    }

    private func watchdog(heartbeat: Bool) {
        guard let studio, canContinue(in: studio.visibility), studio.audible, studio.sheet == .voice else { end(); return }
        let link = studio.conversation.relay
        guard channel?.healthy == true, link.availability.maySend, route == .local || link.openAIEnabled else {
            end("Die Verbindung wurde beendet. Öffne Lumi auf dem iPhone.", step: .connectionLost)
            return
        }
        if ProcessInfo.processInfo.thermalState == .critical {
            end("Die Uhr ist zu warm. Bitte lass sie kurz abkühlen.")
            return
        }
        let elapsed = started.duration(to: .now)
        let idle = lastActivity.duration(to: .now)
        if elapsed >= route.maximumDuration { finish(route.timeLimitMessage); return }
        let startingInput = openingSound != nil
        let expired = startingInput ? idle > .seconds(6) : elapsed > .seconds(route == .local ? 9 : 22)
        if connecting && openingRetry == nil && expired {
            end(openingSound == nil ? "Keine Verbindung. Öffne Lumi auf dem iPhone und starte erneut."
                : "Das Watch-Mikrofon ist noch nicht bereit. Prüfe den Tonweg und versuche es erneut.", step: .timeout)
            return
        }
        if !connecting && lastInput.duration(to: .now) > .seconds(4) && !muted && choices == nil {
            trace?.mark(.noInput)
            recoverInput("Das Mikrofon liefert kein Signal.")
            return
        }
        if phase == .listening, receivingInput, !muted, trigger == .automatic, let signal = trace?.signal {
            showTapHint = route == .local && lastExchange.duration(to: .now) >= .seconds(3)
            if signal.flat && !flatInput {
                trace?.mark(.flat)
                if signal.flatFromStart, route == .local, echoControl, inputMode.useEcho, studio.foreground {
                    recoverInput("Das Mikrofon liefert keinen Pegel.")
                    return
                }
                flatInput = true
            }
        }
        if phase == .listening || phase == .choosingLanguage {
            if lastExchange.duration(to: .now) >= route.silenceLimit(longer: keepListening) {
                trace?.mark(.idle)
                finish(keepListening ? "Zwei Minuten Pause. Mikrofon aus." : "30 Sekunden Pause. Mikrofon aus.")
                return
            }
        } else if (phase == .transcribing && idle > .seconds(language == nil ? 12 : 18)) || idle > .seconds(60) {
            end("Die Antwort dauert zu lange. Bitte starte erneut.", step: .timeout)
            return
        }
        if heartbeat { sendProgress() }
    }

    private func sendProgress() {
        let data = trace?.snapshot()
        channel?.post(.ping, diagnostics: data.flatMap { try? Wire.pack($0) })
    }

    private func beginSound() {
        guard phase == .connecting, let id = sessionID, studio?.foreground == true else { return }
        openingSound?.cancel()
        lastActivity = .now
        openingSound = Task { [weak self] in
            guard let self, self.sessionID == id, !Task.isCancelled else { return }
            await self.activateSound(id)
        }
    }

    private func activateSound(_ id: UUID) async {
        lastStep = "iPhone bereit"
        trace?.mark(inputMode.useEcho ? .echo : .plain)
        do {
            try await sound.start(rate: route == .local ? 16_000 : 24_000,
                                  voiceProcessing: inputMode.useEcho, remote: route == .openAI, progress: { [weak self] step in
                guard let self, self.sessionID == id else { return }
                self.lastStep = step
                self.lastActivity = .now
            }) { [weak self] frame, power in
                guard let self, self.sessionID == id else { return }
                self.observe(frame, power: power)
            } configurationChanged: { [weak self] in
                if self?.sessionID == id {
                    self?.trace?.mark(.routeChange)
                    self?.recoverInput("Der Tonweg hat gewechselt.")
                }
            } onFailure: { [weak self] error, step in
                if self?.sessionID == id { self?.end(error, step: step) }
            }
            guard sessionID == id, !Task.isCancelled else { return }
            echoControl = sound.hasEchoControl
            trace?.input = sound.inputInfo
            lastInput = .now
            lastStep = "Warte auf Mikrofon"
            listen()
            openingSound = nil
        } catch {
            guard sessionID == id, !Task.isCancelled else { return }
            if error is StartupTimeout {
                trace?.mark(.timeout)
                if route == .local, inputMode.useEcho {
                    end("Start dauert zu lange. Schalte den Echofilter aus und versuche es erneut.")
                } else {
                    end("Start dauert zu lange. Prüfe den Tonweg und versuche es erneut.")
                }
                return
            }
            let code = (error as NSError).code
            trace?.mark(.captureError, code: code)
            recoverInput("Mikrofon der Watch startet nicht (AV \(code)).")
        }
    }

    /// One retry in the simpler configuration, before any utterance is in
    /// flight. A system interruption or disconnected accessory must still stop.
    private func recoverInput(_ problem: String) {
        guard let id = sessionID, active else { return }
        guard !muted, choices == nil, route == .local,
              phase == .listening || phase == .connecting, studio?.foreground == true,
              inputMode.retryWithoutEcho() else {
            end(problem)
            return
        }
        trace?.mark(.retry)
        trace?.signal = VoiceSignal()
        flatInput = false
        trigger = .automatic
        receivingInput = false
        phase = .connecting
        lastStep = "Mikrofon ohne Echofilter"
        sound.stop()
        gate = LiveGate()
        gateHold = 0
        buffer = Data()
        openingRetry = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(280)) } catch { return }
            guard let self, self.sessionID == id, !Task.isCancelled else { return }
            self.openingRetry = nil
            guard self.studio?.foreground == true, self.studio?.sheet == .voice,
                  self.studio?.audible == true, self.channel?.healthy == true else {
                self.end("Start gestoppt. Öffne Lumi auf der Watch und auf dem iPhone.")
                return
            }
            self.beginSound()
        }
    }

    private func animate(_ value: Pose) {
        pendingPose?.cancel()
        pendingPose = nil
        // Short recognition/answer turns should not flash a book or a pen.
        if value.hasFrames, let id = turn {
            pendingPose = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
                guard let self, self.turn == id, self.phase == .thinking, self.scene == nil else { return }
                self.show(value)
            }
        } else if value != pose || scene != nil {
            show(value)
        }
    }

    private func show(_ value: Pose) {
        if value.hasFrames { variant = (variant + Int.random(in: 1...2)) % 3 }
        motionStart = .now
        pose = value
    }

    private func listen(renew: Bool = true) {
        guard active else { return }
        if renew { lastExchange = .now }
        lastActivity = .now
        phase = .listening
        trace?.mark(.listening)
        trigger = .automatic
        showTapHint = false
        if receivingInput { lastStep = "Watch-Mikrofon aktiv" }
        animate(muted ? .idle : .listen)
        level = 0
    }

    private func observe(_ frame: Data, power: Double) {
        lastInput = .now
        guard !muted, !connecting, active, choices == nil else { return }
        if !receivingInput {
            trace?.mark(.input)
            receivingInput = true
            lastStep = "Watch-Mikrofon aktiv"
        }
        if sound.outputPlaying && !echoControl {
            gateHold = 4
            gate.clear()
            buffer.removeAll(keepingCapacity: true)
            return
        }
        if gateHold > 0 { gateHold -= 1; return }
        if phase == .listening || phase == .hearing {
            trace?.signal.observe(power: power, threshold: route == .local ? gate.threshold : nil)
            if flatInput && power > -100 {
                flatInput = false
                trace?.mark(.input)
            }
        }
        if (phase == .hearing || phase == .listening) && studio?.foreground == true {
            let next = min(1, max(0, (power + 54) / 44))
            if abs(next - level) > 0.035 { level = level * 0.42 + next * 0.58 }
        }
        if route == .openAI {
            guard let id = sessionID else { return }
            buffer.append(frame)
            if buffer.count >= frame.count * 3 {
                trace?.packets += 1
                channel?.post(.input, turn: id, text: "de-DE", payload: buffer)
                buffer = Data()
            }
            return
        }
        // The next input packet can cancel both the answer and its voice
        // request. Respect the echo setting even before playback begins.
        let input = LocalVoiceInput(recognizing: phase == .transcribing, answering: responseActive, echo: echoControl)
        guard input != .pause else { gate.clear(); return }
        let event = gate.update(frame, power: power, speaking: input == .interrupt, pause: pause, trigger: trigger)
        if event.starts {
            if input == .interrupt { trace?.mark(.interrupt) }
            trace?.mark(.onset)
            cancelTurn()
            let id = UUID()
            turn = id
            phase = .hearing
            lastStep = "Sprache an iPhone"
            pause = language == nil ? LivePhrasing.pauseMilliseconds("", preference: preference)
                : LivePhrasing.interpreterPause(preference: preference)
            animate(.listen)
            if language == nil, let link = studio?.conversation.relay, link.installer.ready,
               routing.resolve(devices, phone: link.availability) == .watch {
                let model = model
                warmup = Task { await model.prepareForSpeech() }
            }
        }
        guard let turn else { return }
        if event.cutShort {
            trace?.mark(.discarded)
            channel?.post(.discard, turn: turn)
            end("Bitte sprich in kürzeren Abschnitten. Der letzte Satz wurde verworfen.")
            return
        }
        if let packet = event.send {
            trace?.packets += 1
            channel?.post(.input, turn: turn, text: streamLocale, payload: packet)
            lastActivity = .now
        }
        if event.ends, active {
            trigger = .automatic
            trace?.mark(.commit)
            timing = TurnTiming(spoken: true)
            timing?.detectionDelay = event.trailing
            phase = .transcribing
            lastStep = "Erkennung auf dem iPhone"
            level = 0
            channel?.post(.commit, turn: turn)
        }
    }

    private func handle(_ packet: LivePacket) {
        switch packet.event {
        case .ready:
            trace?.mark(.ready)
            beginSound()
        case .problem: end(packet.text, step: phase == .connecting ? .blocked : .recognitionError)
        case .partial where language == nil && packet.turn == turn && phase == .hearing:
            trace?.mark(.partial)
            pause = LivePhrasing.pauseMilliseconds(packet.text, preference: preference)
        case .empty where packet.turn == turn:
            trace?.mark(.empty)
            gate.clear()
            cancelTurn()
            reply = "Nichts erkannt. Bitte noch einmal."
            listen(renew: false)
        case .interpreted where interpreter == .automatic && packet.turn == turn && phase == .transcribing:
            trace?.mark(.recognized)
            guard let language, let pair = packet.pair, pair.otherLocale == language.localeID else {
                end("Das Sprachpaar stimmt nicht überein. Starte Live erneut.")
                return
            }
            if let elapsed = timing?.elapsed { timing?.transcript = elapsed }
            if [pair.german, pair.foreign].compactMap({ $0?.text }).contains(where: LivePhrasing.endsInterpretation) {
                finish("Gespräch beendet. Mikrofon aus.")
                return
            }
            if let detected = pair.source(known: { language.knownPhrase($0, fromGerman: $1) != nil }) {
                interpret(pair, source: detected)
            } else {
                gate.clear()
                buffer = Data()
                sound.muteInput(true)
                choices = pair
                lastExchange = .now
                phase = .choosingLanguage
                animate(.idle)
            }
        case .recognized where packet.turn == turn && phase == .transcribing:
            trace?.mark(.recognized)
            guard let id = turn else { return }
            if language != nil {
                guard interpreter == .german || interpreter == .other else { return }
                if LivePhrasing.endsInterpretation(packet.text) { finish("Gespräch beendet."); return }
                fromGerman = interpreter == .german
            } else if LivePhrasing.endsSession(packet.text) { finish("Gespräch beendet."); return }
            if let elapsed = timing?.elapsed { timing?.transcript = elapsed }
            inputText = packet.text
            lastActivity = .now
            respond(to: inputText, id: id)
        case .onset:
            trace?.mark(.onset)
            // Server VAD has already cancelled generation. The watch knows
            // how much of the item was played and can trim the rest.
            if let interrupted = packet.turn, interruptedTurn != interrupted {
                channel?.post(.interrupt, turn: interrupted,
                              milliseconds: interrupted == turn ? sound.milliseconds : 0)
            }
            guard active else { return }
            cancelTurn()
            remoteInput.onset(muted: muted)
            if muted { listen(); return }
            phase = .hearing
            lastActivity = .now
            animate(.listen)
        case .waiting:
            guard remoteInput.acceptsResponse, phase != .speaking else { return }
            timing = TurnTiming(spoken: true)
            phase = .thinking
            lastActivity = .now
            animate(.think)
        case .response:
            guard let id = packet.turn else { return }
            guard remoteInput.acceptsResponse else {
                interruptedTurn = id
                channel?.post(.interrupt, turn: id)
                return
            }
            cancelTurn()
            turn = id
            phase = .thinking
            lastActivity = .now
            animate(.think)
        case .caption where packet.turn == turn:
            timing?.markText()
            remoteCaption = packet.text
        case .output where packet.turn == turn:
            guard let bytes = packet.payload else { return }
            do {
                try sound.play(bytes)
                didStartSpeaking()
            } catch { end(error.localizedDescription) }
        case .finished where packet.turn == turn:
            if !remoteCaption.isEmpty { reply = remoteCaption }
            if let elapsed = timing?.elapsed { timing?.fullText = elapsed }
            guard let id = turn else { return }
            sound.whenDrained { [weak self] in
                guard let self, self.turn == id else { return }
                self.channel?.post(.played, turn: id)
                self.didFinishSpeaking()
            }
        default: break
        }
    }

    func choose(_ source: BilingualTranscript.Source?) {
        guard phase == .choosingLanguage, let pair = choices, studio?.foreground == true else { return }
        choices = nil
        lastInput = .now
        sound.muteInput(muted)
        timing = nil
        guard let source, pair[source] != nil else {
            cancelTurn()
            listen()
            return
        }
        interpret(pair, source: source)
    }

    private func interpret(_ pair: BilingualTranscript, source: BilingualTranscript.Source) {
        guard let id = turn, let text = pair[source], pair.otherLocale == language?.localeID else { return }
        fromGerman = source == .german
        inputText = text
        lastActivity = .now
        respond(to: text, id: id)
    }

    private func respond(to text: String, id: UUID) {
        guard let studio, let channel, channel.healthy else { end("Verbindung unterbrochen."); return }
        let link = studio.conversation.relay
        phase = .thinking
        trace?.mark(.thinking)
        lastStep = "Satz erkannt · Antwort"
        let request: RelayRequest
        if let language {
            source = "Watch"
            animate(.read)
            if let phrase = language.knownPhrase(text, fromGerman: fromGerman) {
                deliver(phrase.translated)
                return
            }
            source = "iPhone"
            request = RelayRequest(kind: .translate, text: text, source: incomingLanguage, target: outgoingLanguage)
        } else {
            if let performance = Performance.requested(by: text) {
                variant = (variant + Int.random(in: 1...2)) % 3
                scene = performance
                source = "Watch"
                animate(.idle)
                work = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(performance.duration)) } catch { return }
                    guard let self, self.turn == id else { return }
                    self.scene = nil
                    self.didFinishSpeaking()
                }
                return
            }
            var cards = studio.cards
            if let result = assistant.answer(text, cards: &cards, animal: studio.animal) {
                if cards != studio.cards { studio.cards = cards }
                source = "Watch"
                animate(result.pose)
                deliver(result.text)
                return
            }
            animate(Act.working(on: text).pose)
            if routing.begin(devices, phone: link.availability) == .watch {
                guard WatchWeights.supported, link.installer.ready else {
                    end("Für freie Fragen wähle das iPhone unter „KI-Modell“ oder installiere LFM2.5 auf einer unterstützten Uhr.")
                    return
                }
                source = "Watch · LFM2.5"
                let engine = model
                let prior = history
                work = Task { [weak self] in
                    do {
                        let response = try await engine.answer(text, history: prior) { [weak self] state in
                            guard let self, self.turn == id else { return }
                            if case .partial = state { self.timing?.markText() }
                        }
                        guard let self, self.turn == id, !Task.isCancelled else { return }
                        self.deliver(response, question: text)
                    } catch {
                        guard let self, self.turn == id, !Task.isCancelled else { return }
                        self.end(error.localizedDescription)
                    }
                }
                return
            }
            source = "iPhone"
            request = RelayRequest(kind: .chat, text: text, history: history)
        }
        work = Task { [weak self] in
            do {
                let response = try await link.ask(request) { [weak self] sentence in
                    guard let self, self.turn == id, self.opener == nil, !sentence.isEmpty else { return }
                    self.timing?.markText()
                    self.reply = sentence
                    self.opener = sentence
                    self.phrases.append(sentence)
                    self.speakNext()
                }
                guard let self, self.turn == id, !Task.isCancelled else { return }
                self.deliver(response, question: request.kind == .chat ? text : nil)
            } catch {
                guard let self, self.turn == id, !Task.isCancelled else { return }
                self.end(error.localizedDescription)
            }
        }
    }

    private func deliver(_ text: String, question: String? = nil) {
        timing?.markText()
        if let elapsed = timing?.elapsed { timing?.fullText = elapsed }
        reply = text
        if let question {
            pendingHistory = [RelayMessage(user: true, text: question),
                              RelayMessage(user: false, text: String(text.prefix(1200)))]
        }
        var rest = text
        if let opener {
            guard text.hasPrefix(opener) else {
                // A revised opening must never be spoken twice.
                end("Die Antwort wurde korrigiert. Bitte frag noch einmal.")
                return
            }
            rest = text.dropFirst(opener.count).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !rest.isEmpty { phrases.append(rest) }
        finalized = true
        speakNext()
    }

    private func speakNext() {
        guard let id = turn, let sessionID, !rendering else { return }
        if !phrases.isEmpty {
            rendering = true
            let style = selectedStyle == preferredStyle ? selectedStyle : nil
            sound.speak(phrases.removeFirst(), language: outgoingLanguage,
                        session: sessionID, style: style, diagnose: { [weak self] step in
                guard let self, self.turn == id else { return }
                self.trace?.mark(step)
            }) { [weak self] voice in
                guard let self, self.turn == id else { return }
                self.activeVoice = voice
                self.didStartSpeaking()
            } rendered: { [weak self] in
                guard let self, self.turn == id else { return }
                self.rendering = false
                self.speakNext()
            }
        } else if finalized {
            sound.whenDrained { [weak self] in
                if self?.turn == id { self?.didFinishSpeaking() }
            }
        }
    }

    private func didStartSpeaking() {
        lastActivity = .now
        guard phase != .speaking else { return }
        timing?.markVoice()
        // A later stop command, empty turn or interruption must not replace
        // the most recent measurement with a turn that had no output.
        if let timing {
            let voice = activeVoice.map { " · " + $0 } ?? ""
            lastOutput = (timing, source + voice)
        }
        phase = .speaking
        trace?.mark(.speaking)
        lastStep = "Antwort auf der Watch"
        level = 0
        animate(.speak)
        if route == .local { sendProgress() }
    }

    private func didFinishSpeaking() {
        guard active else { return }
        if phase == .speaking { trace?.mark(.played) }
        if !pendingHistory.isEmpty {
            history = Array((history + pendingHistory).suffix(devices == .watch ? 4 : 8))
            pendingHistory = []
        }
        turn = nil
        finalized = false
        rendering = false
        opener = nil
        listen()
    }

    func toggleMute() {
        guard active, !connecting, choices == nil else { return }
        lastExchange = .now
        muted.toggle()
        trigger = .automatic
        flatInput = false
        showTapHint = false
        trace?.mark(muted ? .muted : .resumed)
        receivingInput = false
        lastStep = muted ? "Stumm" : "Warte auf Mikrofon"
        sound.muteInput(muted)
        gate.clear()
        buffer = Data()
        level = 0
        lastActivity = .now
        lastInput = .now
        if muted && route == .openAI {
            channel?.post(.discard)
            if phase == .hearing || phase == .listening { remoteInput.discard() }
        }
        if muted, phase == .hearing || phase == .transcribing {
            if route == .local { channel?.post(.discard, turn: turn) }
            cancelTurn()
            listen()
        } else if phase == .listening {
            animate(muted ? .idle : .listen)
        }
    }

    func interrupt() {
        guard active, responseActive else { return }
        trace?.mark(.interrupt)
        gate.clear()
        if route == .openAI {
            remoteInput.discard()
            if let turn {
                interruptedTurn = turn
                channel?.post(.interrupt, turn: turn, milliseconds: sound.milliseconds)
            }
        } else if route == .local, phase == .transcribing {
            channel?.post(.discard, turn: turn)
        }
        cancelTurn()
        listen()
    }

    private func cancelTurn() {
        pendingPose?.cancel()
        pendingPose = nil
        remoteCaption = ""
        turn = nil
        work?.cancel()
        work = nil
        warmup?.cancel()
        warmup = nil
        sound.cancelOutput()
        studio?.conversation.relay.cancel()
        pendingHistory = []
        inputText = ""
        reply = ""
        phrases.removeAll()
        opener = nil
        rendering = false
        finalized = false
        scene = nil
    }

    func stopFromPhone(_ stop: LocalLiveStop) {
        guard stop.applies(to: sessionID, route: route) else { return }
        finish(stop.reason.message + " Mikrofon aus.")
    }

    func finish(_ message: String) {
        end(message, step: .ended)
        lastStep = nil
    }

    func end(_ message: String? = nil, step: VoiceStep? = nil, code: Int? = nil) {
        let hadSession = sessionID != nil
        sessionID = nil
        selectedStyle = nil
        activeVoice = nil
        permission?.cancel()
        permission = nil
        openingRetry?.cancel()
        openingRetry = nil
        openingSound?.cancel()
        openingSound = nil
        receivingInput = false
        timer?.cancel()
        timer = nil
        if hadSession {
            studio?.conversation.relay.receiveLive = nil
            if let step { trace?.mark(step, code: code) }
            else if message != nil { trace?.mark(.failure) }
            trace?.mark(.ended)
            let final = trace
            trace = nil
            channel?.post(.close, diagnostics: final.flatMap { try? Wire.pack($0) })
            if let final { studio?.conversation.relay.publishDiagnosis(final) }
            channel = nil
            sound.stop()
            cancelTurn()
            let previous = model
            model = WatchModel()
            Task { await previous.release() }
        }
        trigger = .automatic
        flatInput = false
        showTapHint = false
        choices = nil
        keepListening = false
        gate = LiveGate()
        gateHold = 0
        buffer = Data()
        history.removeAll()
        timing = nil
        assistant = WatchAssistant()
        routing.reset()
        interruptedTurn = nil
        remoteInput = LiveRemoteInput()
        echoControl = false
        muted = false
        level = 0
        phase = .off
        animate(.idle)
        issue = message
        if message == nil { lastStep = nil }
    }

    #if DEBUG && targetEnvironment(simulator)
    /// Only a pending control request. No device, session ID or microphone.
    func showStartingPreview() {
        guard studio?.audible == false, !active else { return }
        phase = .connecting
        lastStep = "Echofilter starten"
        openingSound = Task { [weak self] in
            do {
                try await DeviceStartup<Void>().run(timeout: .seconds(45)) { _ in }
            } catch is StartupTimeout {
                if self?.phase == .connecting { self?.end("Start dauert zu lange.") }
            } catch {}
        }
    }

    func showTapPreview(manual: Bool) {
        guard studio?.audible == false, !active else { return }
        receivingInput = true
        showTapHint = true
        phase = manual ? .hearing : .listening
        trigger = manual ? .manual : .automatic
        pose = .listen
    }

    func showFailurePreview() {
        guard studio?.audible == false, !active else { return }
        lastStep = "iPhone bereit"
        issue = "Das Mikrofon liefert kein Signal."
    }

    /// Preview only. No session identifier, permission request, input or output.
    static func layoutSample(speaking: Bool, ambiguous: Bool = false) -> VoiceCall {
        let call = VoiceCall()
        call.echoControl = true
        call.receivingInput = true
        call.phase = speaking ? .speaking : .hearing
        call.pose = speaking ? .speak : .listen
        call.inputText = "Was muss ich noch für London einpacken?"
        call.reply = speaking ? "Dein Ladekabel und der Adapter fehlen noch." : ""
        call.level = 0.6
        if ambiguous {
            call.language = .english
            call.phase = .choosingLanguage
            call.choices = .typed("Hotel", other: "en-GB")
            call.level = 0
        }
        return call
    }
    #endif
}
