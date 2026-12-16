import SwiftUI

struct VoiceRoom: View {
    @Bindable var studio: Studio
    let call: VoiceCall

    var body: some View {
        Group {
            if call.active {
                if studio.foreground {
                    LiveStage(call: call, animal: studio.animal, hangUp: {
                        call.finish("Gespräch beendet. Mikrofon aus.")
                    })
                }
            } else {
                LiveStart(studio: studio, call: call)
            }
        }
        .navigationTitle(call.title)
        .onAppear { studio.conversation.relay.update() }
        .onChange(of: studio.conversation.relay.connected, initial: true) { _, connected in
            if connected, !call.active, call.language != nil {
                studio.conversation.relay.checkConnection(statusOnly: true)
            }
        }
        .onChange(of: studio.conversation.relay.allowed) {
            if call.active && studio.conversation.relay.allowed == false {
                call.finish("Die Watch-Verbindung ist aus.")
            }
        }
        .onChange(of: studio.conversation.relay.openAIEnabled) {
            if call.active && call.route == .openAI && !studio.conversation.relay.openAIEnabled {
                call.finish("OpenAI Live wurde auf dem iPhone ausgeschaltet.")
            }
        }
    }
}

private struct LiveStart: View {
    @Bindable var studio: Studio
    let call: VoiceCall
    @State private var showRemote = false
    @State private var keepListening = false
    @AppStorage("live.echoFilter") private var preferEcho = true
    private var link: WatchRelay { studio.conversation.relay }

    var body: some View {
        List {
            if let message = call.issue {
                VStack(alignment: .leading, spacing: 5) {
                    if let step = call.lastStep {
                        Text("Zuletzt · " + step).font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lagoon)
                    }
                    Text(message).font(.footnote)
                        .foregroundStyle(call.lastStep == nil ? Color.secondary : Color.coral)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("liveOutcome")
                if call.lastStep != nil, call.route == .local {
                    Button("Satzweise sprechen") {
                        studio.chat(language: call.language, sentenceMode: true)
                    }
                    .font(.footnote.bold())
                    .accessibilityIdentifier("fallbackDialogue")
                    Text("Nimmt einzelne Sätze auf. Das Mikrofon bleibt während der Antwort aus.")
                        .font(.footnote)
                }
            }
            if let previous = call.lastOutput {
                let timing = previous.timing
                NavigationLink("Letzte Zeit") {
                    List {
                        if !previous.source.isEmpty { Text(previous.source).foregroundStyle(Color.lagoon) }
                        if let ms = timing.detectionDelay { LabeledContent("Pause", value: "\(ms) ms") }
                        if let ms = timing.transcript { LabeledContent("Erkannt", value: "\(ms) ms") }
                        if let ms = timing.firstWord { LabeledContent("Ausgabe", value: "\(ms) ms") }
                        Text(call.route == .local
                            ? "Ab dem erkannten Satzende auf der Uhr bis zum ersten Puffer der Stimme."
                            : "Ab dem Signal von OpenAI zum Satzende bis zum ersten Antwortpuffer.")
                        Text("Der hörbare Beginn kann später liegen.")
                    }
                    .font(.footnote)
                    .navigationTitle("Antwortzeit")
                }
            }
            let localIssue = call.reason(.local)
            Section {
                if let localIssue {
                    Text(localIssue)
                        .font(.footnote.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(Color.coral)
                        .accessibilityIdentifier("localRequirement")
                    if !studio.audible {
                        Button("Ton einschalten", systemImage: "speaker.wave.2.fill") { studio.audible = true }
                            .font(.footnote.bold())
                            .accessibilityIdentifier("enableLiveSound")
                    }
                    if link.probing || !link.connected || !link.availability.maySend || !link.supportsLive ||
                        (call.language != nil ? call.pendingInput == .missing : link.recordingProblem(language: "de-DE") != nil) {
                        Button {
                            link.checkConnection()
                        } label: {
                            Label(link.probing ? "Prüfe …" : "Erneut prüfen", systemImage: "arrow.clockwise")
                                .font(.footnote.bold())
                        }
                        .disabled(link.probing)
                        .accessibilityIdentifier("retryLiveSetup")
                    }
                } else if link.probing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(call.language == nil ? "Prüfe iPhone …" : "Prüfe Sprachen …")
                            .font(.footnote)
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    if let language = call.language {
                        let mode = call.pendingInput
                        VStack(alignment: .leading, spacing: 3) {
                            if mode == .german || mode == .other {
                                Text(mode == .german ? "Nur DE → \(language.rawValue)" : "Nur \(language.rawValue) → DE")
                                    .fontWeight(.semibold)
                                    .accessibilityIdentifier("oneWayTranslation")
                            }
                            Text("Beide einverstanden?")
                            Text(language == .english
                                ? "Both voices to iPhone. OK?" + (keepListening ? " Mic stays on with wrist down." : "")
                                : "¿Ambas voces al iPhone?" + (keepListening ? " El micro sigue activo al bajar la muñeca." : ""))
                                .foregroundStyle(Color.lagoon)
                            if let style = call.preferredStyle {
                                Text(language == .english ? "KI · AI voice " + style : "KI · Voz de IA " + style)
                            }
                        }
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                    } else if let style = call.preferredStyle {
                        Text("KI-Stimme " + style + " · iPhone")
                            .font(.footnote.weight(.medium)).foregroundStyle(Color.lagoon)
                    }
                    Button {
                        call.start(.local, keepListening: keepListening, preferEcho: preferEcho)
                    } label: {
                        if call.language == nil {
                            Label("Lokal starten", systemImage: "waveform")
                        } else {
                            Text("Übersetzen starten")
                                .lineLimit(1).minimumScaleFactor(0.82)
                        }
                    }
                    .font(.footnote.bold()).foregroundStyle(Color.lagoon)
                    .accessibilityIdentifier("startLocalLive")
                    if let language = call.language, call.pendingInput == .german || call.pendingInput == .other {
                        let missing = call.pendingInput == .german ? language.title : "Deutsch"
                        Text("Für beide Richtungen \(missing) auf dem iPhone unter „Übersetzen einrichten“ laden.")
                            .font(.footnote)
                    }
                }
                if call.language != nil {
                    Button { studio.chat(language: call.language) } label: {
                        Label("Ein Satz & Text", systemImage: "keyboard").font(.footnote)
                    }
                    .accessibilityIdentifier("liveToText")
                }
            } header: {
                if call.language != nil && localIssue != nil { Text("Live übersetzen") }
            }
            Section {
                if studio.audible { Toggle("Ton", isOn: $studio.audible) }
                Toggle("Länger aktiv", isOn: $keepListening)
                    .accessibilityIdentifier("longLocalLive")
                    .accessibilityHint("Lokal bei gesenktem Arm weiter zuhören")
                if keepListening {
                    Text("Mikrofon bleibt auch bei gesenktem Arm an. Nach 2 Minuten Pause, spätestens nach 1 Stunde, endet Live.")
                        .font(.footnote).foregroundStyle(Color.coral)
                }
                Toggle("Echofilter", isOn: $preferEcho)
                    .accessibilityIdentifier("localEchoFilter")
                    .accessibilityHint("Ausschalten, wenn der Mikrofonstart stockt.")
                if !preferEcho {
                    Text("Während Lumi spricht, pausiert die Eingabe. Tippe auf die Figur, um zu unterbrechen.")
                        .font(.footnote)
                }
                if localIssue == nil, let hint = call.modelHint {
                    Text(hint).font(.footnote)
                    if studio.conversation.device == .watch, link.phoneModelReady == true {
                        Button("iPhone für freie Fragen") {
                            studio.conversation.chooseDevice(.phone)
                        }
                        .font(.footnote)
                        .accessibilityIdentifier("useReadyPhone")
                    } else if studio.conversation.device != .watch, link.installer.ready {
                        Button("Watch für freie Fragen") {
                            studio.conversation.chooseDevice(.watch)
                        }
                        .font(.footnote)
                        .accessibilityIdentifier("useReadyWatch")
                    }
                }
            } header: {
                Text("Gespräch")
            } footer: {
                if localIssue == nil {
                    Text("Sprich, sobald „Sprich einfach“ erscheint. Das iPhone erkennt die Sprache, auch beim KI-Modell „Watch“. Die rote Taste beendet Live.")
                }
            }
            if let language = call.language {
                Section {
                    NavigationLink("Satzbuch") { TravelTopics(studio: studio, language: language) }
                        .accessibilityIdentifier("phrasebook")
                } footer: {
                    Text(call.pendingInput == .automatic
                        ? "Sprich oder schreib auf Deutsch oder \(language.title). Lumi erkennt die Sprache bei jedem Satz neu."
                        : "Tippen geht in beiden Sprachen. Für das Gespräch braucht das iPhone die jeweilige Spracherkennung.")
                }
            }
            Section {
                Button { link.checkConnection() } label: {
                    Label(link.probing ? "Prüfe …" : "Verbindung prüfen", systemImage: "iphone")
                        .font(.footnote)
                }
                .disabled(link.probing)
                .accessibilityIdentifier("probeLiveLink")
                if let result = link.probeMessage {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result).foregroundStyle(link.probeConfirmed ? Color.lagoon : Color.coral)
                        if link.probeConfirmed, let localIssue {
                            Text(localIssue).foregroundStyle(Color.coral)
                        }
                    }
                    .font(.footnote)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("probeLiveResult")
                }
            } header: {
                Text("Watch · Build \(LiveProbe.installedBuild)")
            } footer: {
                Text("Nur die Verbindung zum iPhone. Ohne Mikrofon oder Cloud.")
            }

            if call.language == nil {
                if showRemote {
                    Section {
                        if let reason = call.reason(.openAI) {
                            Text(reason).foregroundStyle(Color.coral)
                        } else {
                            Text("Nur bei gehobenem Arm. Der laufende Mikrofonton geht über dein iPhone an OpenAI. Die Antwort ist eine KI-Stimme. Es fallen API-Kosten an. Nur mit Zustimmung aller starten. Ende über die rote Taste.")
                            Button("Mit OpenAI starten") { call.start(.openAI) }
                                .foregroundStyle(Color.coral)
                                .disabled(link.probing)
                                .accessibilityIdentifier("startRemoteLive")
                        }
                        Button("Schließen") { showRemote = false }
                    } header: {
                        Text("OpenAI · Internet")
                    }
                    .font(.footnote)
                } else {
                    Button { showRemote = true } label: {
                        Label("OpenAI Live", systemImage: "cloud")
                    }
                    .font(.footnote)
                    .accessibilityIdentifier("liveAboutOpenAI")
                }
            }

            Section {
                if call.language == nil {
                    NavigationLink {
                        ModelSelection(talk: studio.conversation)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("KI-Modell")
                            Text(studio.conversation.device.name).font(.caption2).foregroundStyle(Color.lagoon)
                        }
                    }
                }
                NavigationLink {
                    VoiceSettings()
                } label: {
                    LabeledContent("Stimmen", value: call.preferredStyle.map { "KI " + $0 } ?? "Apple")
                        .font(.footnote)
                }
                if let language = call.language {
                    Button { studio.start(language == .english ? .english : .spanish) } label: {
                        Label("Restaurant · Demo", systemImage: "play.fill")
                            .font(.footnote)
                    }
                    .accessibilityIdentifier(language == .english ? "english" : "spanish")
                } else {
                    Button("Ein Satz & Text") { studio.chat() }
                        .accessibilityIdentifier("liveToText")
                }
            } header: {
                Text("Lokal")
            } footer: {
                Text(call.language == nil
                    ? "Tippe zum Unterbrechen auf Lumi. Ohne „Länger aktiv“ endet Live beim Absenken oder nach 30 Sekunden Ruhe. „Lumi, stopp“ beendet das lokale Gespräch."
                    : "Auf dem iPhone unter „Übersetzen einrichten“ die Sprachen prüfen und für freie Sätze das Sprachpaar laden. Im Satzbuch geht es auch ohne iPhone.")
            }
            #if DEBUG && targetEnvironment(simulator)
            if !studio.audible {
                Section("Layout ohne Ton") {
                    NavigationLink("Zuhören") { LiveLayoutSample(speaking: false) }
                        .accessibilityIdentifier("sampleListening")
                    NavigationLink("Antwort") { LiveLayoutSample(speaking: true) }
                        .accessibilityIdentifier("sampleReply")
                    NavigationLink("Arm gesenkt") {
                        DimmedLive(call: .layoutSample(speaking: false), animal: studio.animal)
                    }
                    .accessibilityIdentifier("sampleDimmed")
                    NavigationLink("Rückfrage") { LiveLayoutSample(speaking: false, ambiguous: true) }
                        .accessibilityIdentifier("sampleAmbiguous")
                }
            }
            #endif
        }
    }
}

/// No transcript, timelines, motion events or amplitude updates on Always On.
struct DimmedLive: View {
    let call: VoiceCall
    let animal: Companion

    var body: some View {
        VStack(spacing: 5) {
            AnimalFrame(animal: animal, pose: .idle, duration: 1, time: 0,
                        clock: 0, amplitude: 0, still: true)
                .frame(maxHeight: 76)
                .opacity(0.65)
                .accessibilityHidden(true)
            Label(call.microphoneActive ? "Mikrofon an" : "Mikrofon pausiert",
                  systemImage: call.microphoneActive ? "mic.fill" : "mic.slash.fill")
                .font(.footnote.bold()).foregroundStyle(call.microphoneActive ? Color.coral : .secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text("Arm heben").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}

private struct LiveStage: View {
    let call: VoiceCall
    let animal: Companion
    let hangUp: () -> Void

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 177
            let room = max(60, geo.size.height - 46)
            let hasText = !call.caption.isEmpty
            VStack(spacing: 0) {
                if let pair = call.choices, let language = call.language {
                    HStack(spacing: 6) {
                        Button("DE") { call.choose(.german) }
                            .accessibilityLabel("Auf Deutsch gesprochen")
                            .disabled(pair.german == nil)
                        Button(language.rawValue) { call.choose(.foreign) }
                            .accessibilityLabel("Auf \(language.title) gesprochen")
                            .disabled(pair.foreign == nil)
                    }
                    .font(.body.bold())
                    .tint(Color.lagoon)
                    Button("Wiederholen") { call.choose(nil) }
                        .font(.footnote)
                        .controlSize(.small)
                        .padding(.vertical, 5)
                        .accessibilityLabel("Satz verwerfen und neu sprechen")
                } else {
                    Button {
                        if call.responseActive { call.interrupt() }
                    } label: {
                        LiveAnimal(call: call, animal: animal)
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: room * 0.54)
                    .accessibilityLabel(call.responseActive ? "Antwort unterbrechen" : call.label)
                    .accessibilityIdentifier("interruptLive")
                    .accessibilityHidden(!call.responseActive)
                    if hasText {
                        ScrollView {
                            Text(verbatim: call.caption)
                                .font(.footnote.weight(.medium))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.white)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                        }
                        .defaultScrollAnchor(.top)
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transaction { $0.animation = nil }
                    } else {
                        HStack(spacing: 5) {
                            if call.connecting || call.awaitingInput {
                                ProgressView().controlSize(.mini).frame(width: 14, height: 14)
                                    .accessibilityHidden(true)
                            }
                            Text(call.progressText)
                                .font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(Color.lagoon)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                HStack(spacing: compact ? 3 : 7) {
                    Disc(icon: call.muted || call.choices != nil ? "mic.slash.fill" : "mic.fill",
                         label: call.muted ? "Mikrofon einschalten" : "Mikrofon stummschalten",
                         id: "muteLive") { call.toggleMute() }
                        .disabled(call.connecting || call.choices != nil)
                        .accessibilityHidden(call.choices != nil)
                    LiveMeter(call: call)
                        .frame(maxWidth: .infinity)
                    Button(action: hangUp) {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(minWidth: 42, maxWidth: 48, minHeight: 43)
                            .background(.red, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Live beenden")
                    .accessibilityIdentifier("hangUpLive")
                }
                .frame(height: 46)
            }
        }
    }
}

private struct LiveAnimal: View {
    let call: VoiceCall
    let animal: Companion
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        let paused = reduced || phase != .active || dimmed
        TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: paused)) { tick in
            let elapsed = max(0, tick.date.timeIntervalSince(call.motionStart))
            let clock = reduced ? 0 : CompanionTiming.clock(tick.date)
            let work = call.scene == nil && call.pose.hasFrames && !reduced
                ? WorkingGesture(call.pose, animal: animal, variant: call.variant, elapsed: elapsed) : nil
            AnimalFrame(animal: animal, pose: work?.pose ?? call.pose,
                        duration: work?.duration ?? 1.3, time: work?.time ?? elapsed,
                        clock: clock, amplitude: reduced ? 0 : call.mouth, still: reduced,
                        performance: call.scene, variant: call.variant)
        }
    }
}

private struct LiveMeter: View {
    let call: VoiceCall
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var routeName: String {
        if call.choices != nil { return "Pause" }
        if call.route == .openAI { return "OpenAI" }
        if let voice = call.activeVoice {
            return voice.hasPrefix("KI-Stimme") ? "KI-Stimme" : "Apple"
        }
        return "Lokal"
    }

    var body: some View {
        VStack(spacing: 1) {
            TimelineView(.animation(minimumInterval: CompanionTiming.resting,
                                    paused: reduced || call.muted || call.choices != nil)) { tick in
                let signal = call.phase == .speaking ? call.mouth : call.level
                let t = tick.date.timeIntervalSinceReferenceDate
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { i in
                        let wave = 0.55 + 0.45 * sin(t * 11 + Double(i) * 1.4)
                        let gain = 1 - abs(Double(i) - 3) * 0.15
                        let height = reduced ? 6.0 : 3 + 15 * gain * wave * signal
                        Capsule().frame(width: 3, height: height)
                    }
                }
                .frame(height: 18)
                .foregroundStyle(call.microphoneActive ? Color.lagoon : Color.secondary)
            }
            HStack(spacing: 3) {
                Circle().fill(call.microphoneActive ? Color.orange : .secondary).frame(width: 5, height: 5)
                Text(routeName)
                    .font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(call.microphoneActive ? "Mikrofon aktiv" : "Mikrofoneingabe pausiert")
        .accessibilityValue(call.activeVoice ?? routeName)
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Visual fixture for small/large simulator screens. Never creates a channel
/// or calls start(). The red button returns to the layout picker.
private struct LiveLayoutSample: View {
    @State private var call: VoiceCall
    @Environment(\.dismiss) private var dismiss
    let animal: Companion

    init(speaking: Bool, ambiguous: Bool = false) {
        _call = State(initialValue: .layoutSample(speaking: speaking, ambiguous: ambiguous))
        animal = speaking ? .squirrel : .bird
    }

    var body: some View {
        LiveStage(call: call, animal: animal) { dismiss() }
            .navigationTitle(call.title)
    }
}

#Preview("Lumi hört zu") {
    NavigationStack {
        LiveLayoutSample(speaking: false)
    }
}

#Preview("Lumi antwortet") {
    NavigationStack {
        LiveLayoutSample(speaking: true)
    }
}
#endif
