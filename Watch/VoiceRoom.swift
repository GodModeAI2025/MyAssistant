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
        .navigationTitle(call.label)
        .onAppear { studio.conversation.relay.update() }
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
                Toggle("Ton", isOn: $studio.audible)
                Toggle("Länger aktiv", isOn: $keepListening)
                    .accessibilityIdentifier("longLocalLive")
                    .accessibilityHint("Lokal bei gesenktem Arm weiter zuhören")
                if keepListening {
                    Text("Mikrofon bleibt auch bei gesenktem Arm an. Nach 2 Minuten Pause, spätestens nach 1 Stunde, endet Live.")
                        .font(.footnote).foregroundStyle(Color.coral)
                }
                if localIssue == nil, let language = call.language {
                    Text("Nur mit Zustimmung beider starten.")
                        .font(.footnote)
                    Text(language == .english
                        ? "Both voices go to the paired iPhone for local translation. Red ends the session." + (keepListening ? " The mic stays on when you lower your wrist." : "")
                        : "Ambas voces se traducen en el iPhone enlazado. El botón rojo termina la sesión." + (keepListening ? " El micrófono sigue activo al bajar la muñeca." : ""))
                        .font(.footnote)
                        .foregroundStyle(Color.lagoon)
                }
                Button {
                    call.start(.local, keepListening: keepListening, preferEcho: preferEcho)
                } label: {
                    Label("Lokal starten", systemImage: "waveform")
                        .font(.footnote.bold()).foregroundStyle(Color.lagoon)
                }
                .accessibilityIdentifier("startLocalLive")
                .disabled(link.probing || localIssue != nil)
                Toggle("Echofilter", isOn: $preferEcho)
                    .accessibilityIdentifier("localEchoFilter")
                    .accessibilityHint("Ausschalten, wenn der Mikrofonstart stockt.")
                if !preferEcho {
                    Text("Während Lumi spricht, pausiert die Eingabe. Tippe auf die Figur, um zu unterbrechen.")
                        .font(.footnote)
                }
                if let localIssue {
                    Label(localIssue, systemImage: "info.circle")
                        .foregroundStyle(Color.coral).font(.footnote)
                } else if let hint = call.modelHint {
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
                if call.language != nil {
                    Text("Live übersetzen")
                }
            } footer: {
                if localIssue == nil {
                    Text("Sprich, sobald „Höre zu“ oder das Sprachpaar erscheint. Das iPhone erkennt die Sprache, auch beim KI-Modell „Watch“. Die rote Taste beendet Live.")
                }
            }
            if let language = call.language {
                Section {
                    Button { studio.chat(language: language) } label: {
                        Label("Ein Satz & Text", systemImage: "keyboard")
                            .font(.footnote)
                    }
                    .accessibilityIdentifier("liveToText")
                    NavigationLink("Satzbuch") { TravelTopics(studio: studio, language: language) }
                        .accessibilityIdentifier("phrasebook")
                } footer: {
                    Text("Sprich oder schreib auf Deutsch oder \(language.title). Lumi erkennt die Sprache bei jedem Satz neu.")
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
                NavigationLink("Stimmen") { VoiceSettings() }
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
                    : "Für Live beide Sprachen auf dem iPhone freigeben. Für freie Sätze das Sprachpaket laden. Im Satzbuch geht es auch ohne iPhone.")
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
    @Environment(\.accessibilityReduceMotion) private var reduced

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
                    .frame(height: room * (hasText ? 0.53 : 0.76))
                    .accessibilityLabel(call.responseActive ? "Antwort unterbrechen" : call.label)
                    .accessibilityIdentifier("interruptLive")
                    .accessibilityHidden(!call.responseActive)
                    if hasText {
                        ScrollView {
                            Text(verbatim: call.caption)
                                .font(.footnote.weight(.medium))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(call.phase == .hearing || call.phase == .transcribing ? Color.lagoon : .white)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                        }
                        .defaultScrollAnchor(.bottom)
                        .id(call.phase)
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
            .animation(reduced ? nil : .easeInOut(duration: 0.18), value: hasText)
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
        if let scene = call.scene {
            PerformanceView(animal: animal, performance: scene, start: call.motionStart, variant: call.variant)
        } else {
            let paused = reduced || phase != .active || dimmed
            TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: paused)) { tick in
                let elapsed = max(0, tick.date.timeIntervalSince(call.motionStart))
                let clock = reduced ? 0 : CompanionTiming.clock(tick.date)
                let work = call.pose.hasFrames && !reduced
                    ? WorkingGesture(call.pose, animal: animal, variant: call.variant, elapsed: elapsed) : nil
                AnimalFrame(animal: animal, pose: work?.pose ?? call.pose,
                            duration: work?.duration ?? 1.3, time: work?.time ?? elapsed,
                            clock: clock, amplitude: reduced ? 0 : call.mouth, still: reduced)
            }
        }
    }
}

private struct LiveMeter: View {
    let call: VoiceCall
    @Environment(\.accessibilityReduceMotion) private var reduced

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
                Text(call.choices != nil ? "Pause" : call.route == .openAI ? "OpenAI" : call.phase == .speaking && !call.echoControl ? "Tippen" : "Lokal")
                    .font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(call.microphoneActive ? "Mikrofon aktiv" : "Mikrofoneingabe pausiert")
        .accessibilityValue(call.route == .openAI ? "OpenAI" : "Lokal")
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
            .navigationTitle(call.label)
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
