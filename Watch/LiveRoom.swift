import SwiftUI

struct LiveRoom: View {
    let studio: Studio
    let talk: Conversation
    @State private var edit = false
    @State private var options = false
    @State private var draft = ""
    @State private var notice = false
    @State private var speechHelp = false
    @State private var microphoneAccepted = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var textOnly: Bool {
        guard talk.dialogueTurns == 0, [.ready, .failed, .speaking].contains(talk.phase) else { return false }
        return talk.relay.recordingProblem(language: talk.inputLocale) != nil
    }

    private func compose() {
        draft = talk.problem != nil ? talk.prompt : ""
        talk.stop()
        edit = true
    }

    var body: some View {
        GeometryReader { geo in
            let available = max(60, geo.size.height - 48)
            let detail = !talk.answer.isEmpty || talk.problem != nil
            let compact = geo.size.width < 177
            let short = talk.problem == nil && talk.answer.count < (compact ? 30 : 44)
            let share: CGFloat = detail ? (short ? 0.43 : 0.32) : 0.60
            VStack(spacing: 0) {
                if let scene = talk.performance {
                    PerformanceView(animal: studio.animal, performance: scene, start: talk.motionStart, variant: talk.variant)
                        .frame(height: available * 0.76)
                } else {
                    LiveCompanion(talk: talk, animal: studio.animal, hidden: options || edit || notice || speechHelp)
                        .frame(height: available * share)
                        .accessibilityHidden(true)
                }
                LiveCaption(studio: studio, talk: talk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(talk.displayID)
                HStack(spacing: compact ? 4 : 8) {
                    if textOnly {
                        Disc(icon: "mic.slash", label: "Spracheingabe einrichten", id: "speechSetup") {
                            talk.stop()
                            speechHelp = true
                        }
                        Disc(icon: "keyboard", label: "Text eingeben", id: "type", primary: true, action: compose)
                    } else {
                        if talk.dialogueTurns > 0 {
                            Disc(icon: "stop.circle.fill", label: "Dialog beenden", id: "stopDialogue") { talk.stop() }
                        } else {
                            Disc(icon: "keyboard", label: "Text eingeben", id: "type", action: compose)
                        }
                        TurnButton(talk: talk) {
                            talk.relay.update()
                            if talk.relay.recordingProblem(language: talk.inputLocale) != nil {
                                talk.stop()
                                speechHelp = true
                            } else if microphoneAccepted { talk.record() }
                            else {
                                talk.stop()
                                notice = true
                            }
                        }
                    }
                    Disc(icon: "ellipsis", label: "Verlauf und Optionen", id: "options") {
                        talk.stop()
                        options = true
                    }
                }
                .frame(height: 48)
            }
            .animation(reduced ? nil : .easeInOut(duration: 0.20), value: share)
        }
        .navigationTitle(talk.status)
        .navigationDestination(isPresented: $edit) {
            ComposeTurn(talk: talk, draft: $draft, editing: $edit)
        }
        .navigationDestination(isPresented: $options) {
            ConversationOptions(studio: studio, talk: talk, showing: $options, microphoneAccepted: $microphoneAccepted)
        }
        .navigationDestination(isPresented: $notice) {
            RecordingNotice(talk: talk, accepted: $microphoneAccepted, showing: $notice)
        }
        .navigationDestination(isPresented: $speechHelp) {
            List {
                if let issue = talk.relay.recordingProblem(language: talk.inputLocale) {
                    Text(issue).foregroundStyle(Color.coral)
                    Text("Öffne Lumi auf dem iPhone. Schalte „Watch-Verbindung“ ein und wähle unter „Lokale Spracherkennung“ die Option „Spracherkennung erlauben“.")
                    Text("Für Texteingaben brauchst du keine Mikrofonfreigabe.")
                } else {
                    Label("Zurück zum Gespräch. Du kannst jetzt das Mikrofon wählen.", systemImage: "checkmark.circle")
                        .foregroundStyle(Color.lagoon)
                }
            }
            .font(.footnote)
            .navigationTitle("Sprache")
        }
        .onChange(of: talk.relay.allowed) {
            if talk.relay.allowed == false && (!talk.usesWatch || talk.phase == .listening ||
                talk.phase == .transcribing || talk.phase == .starting || talk.dialogueTurns > 0) { talk.stop() }
        }
    }
}

private struct TurnButton: View {
    let talk: Conversation
    let listen: () -> Void
    var body: some View {
        switch talk.phase {
        case .listening:
            Disc(icon: "checkmark", label: "Satz abschließen", id: "finish", primary: true) {
                talk.finishRecording()
            }
        case .starting, .transcribing, .thinking, .choosingLanguage:
            Disc(icon: "stop.fill", label: "Abbrechen", id: "cancel", primary: true) { talk.stop() }
        case .speaking, .failed, .ready:
            Disc(icon: "mic.fill", label: talk.phase == .speaking ? "Unterbrechen und sprechen" : "Sprechen",
                 id: "listen", primary: true, action: listen)
        }
    }
}

private struct LiveCaption: View {
    let studio: Studio
    let talk: Conversation

    var body: some View {
        if let scene = talk.performance {
            Text(scene.title).font(.footnote).foregroundStyle(Color.coral)
        } else if talk.phase == .listening {
            LevelBar(talk: talk)
        } else if talk.phase == .choosingLanguage, let language = talk.language {
            HStack {
                Button("DE") { talk.useGerman(true) }.accessibilityLabel("Eingabe auf Deutsch")
                Button(language.rawValue) { talk.useGerman(false) }.accessibilityLabel("Eingabe auf \(language.title)")
            }
            .font(.footnote.weight(.semibold))
        } else if let problem = talk.problem {
            ScrollView {
                VStack(spacing: 5) {
                    if talk.needsModel {
                        NavigationLink("Modell einrichten") {
                            List { WatchModelControls(installer: talk.relay.installer) }
                                .navigationTitle("Watch-KI")
                        }
                    }
                    Text(talk.modelNowReady ? "Modell bereit. Stelle die Frage erneut." : problem)
                        .foregroundStyle(talk.modelNowReady ? Color.lagoon : Color.coral)
                    if !talk.answer.isEmpty { Text(talk.answer) }
                    if !talk.prompt.isEmpty && talk.answer.isEmpty && !talk.needsModel {
                        Button("Erneut versuchen") { talk.submit(talk.prompt, fixedDirection: true) }
                    }
                    if talk.canChangeDevice {
                        Button(talk.usesWatch ? "Auf iPhone fragen" : "Auf Watch fragen") { talk.retryOnOtherDevice() }
                        Text("Wechselt das Modell und fragt nur diesen Satz erneut. Der Verlauf wird geleert.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
                .multilineTextAlignment(.center)
            }
        } else if !talk.answer.isEmpty {
            ScrollView {
                VStack(spacing: 6) {
                    Text(verbatim: talk.answer)
                        .font(.body.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    if let language = talk.language {
                        Button {
                            talk.swap()
                        } label: {
                            Label(talk.fromGerman ? (language == .english ? "Reply" : "Responder") : "Antworten",
                                  systemImage: "arrow.left.arrow.right")
                                .font(.footnote.bold())
                        }
                        .tint(Color.lagoon)
                    }
                    Text(verbatim: talk.prompt).font(.footnote).foregroundStyle(Color.lagoon)
                    Text(talk.generating ? "Watch · schreibt …" : talk.origin)
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 4)
            }
        } else if talk.phase == .thinking || talk.phase == .transcribing || talk.phase == .starting {
            HStack(spacing: 5) {
                ProgressView().controlSize(.small).tint(Color.lagoon)
                Text(talk.status).font(.footnote.weight(.medium))
            }
            .accessibilityElement(children: .combine)
        } else if talk.language != nil {
            Button { talk.swap() } label: {
                Label(talk.direction, systemImage: "arrow.left.arrow.right")
                    .font(.footnote.bold())
                    .foregroundStyle(Color.lagoon)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sprachen tauschen")
        } else if !talk.cloud {
            Button {
                studio.showVoice()
            } label: {
                Label("Lumi Live", systemImage: "waveform")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.lagoon)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openLive")
        } else {
            Text("Text an Claude")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.lagoon)
        }
    }
}

private struct LevelBar: View {
    let talk: Conversation
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "mic.fill").foregroundStyle(Color.coral)
            ProgressView(value: talk.level, total: 1.0).tint(Color.lagoon)
            if talk.dialogueTurns > 0 {
                Text("\(5 - talk.dialogueTurns)/4").font(.caption2.monospacedDigit())
            }
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mikrofon aktiv")
    }
}

private struct ComposeTurn: View {
    @Bindable var talk: Conversation
    @Binding var draft: String
    @Binding var editing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ScrollViewReader { proxy in
            form(proxy: proxy)
        }
        .navigationTitle(talk.direction)
    }

    private func fill(_ text: String, proxy: ScrollViewProxy) {
        draft = text
        withAnimation(reduced ? nil : .easeInOut(duration: 0.18)) {
            proxy.scrollTo("compose", anchor: .top)
        }
    }

    private func form(proxy: ScrollViewProxy) -> some View {
        List {
            TextField(talk.language == nil ? "Deine Frage" : "Dein Satz", text: $draft)
                .id("compose")
            Button(talk.language == nil ? "Fragen" : "Übersetzen") {
                editing = false
                talk.submit(draft)
                draft = ""
            }
            .foregroundStyle(Color.lagoon)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.count > 1200)
            if !draft.isEmpty {
                NavigationLink("Ganz lesen") {
                    ScrollView {
                        Text(verbatim: draft).frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                        .navigationTitle("Entwurf")
                }
            }
            if talk.language != nil {
                Toggle("Auto", isOn: $talk.detectTypedLanguage)
                    .accessibilityLabel("Sprache des Textes erkennen")
            }
            if draft.count > 1200 {
                Text("Maximal 1200 Zeichen.").font(.footnote).foregroundStyle(Color.coral)
            }
            if talk.usesWatch && WatchWeights.supported {
                if talk.relay.installer.ready {
                    Text("LFM2.5 auf der Uhr ist experimentell. Stelle kurze Fragen und prüfe wichtige Fakten.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    NavigationLink("Watch-KI einrichten") {
                        List { WatchModelControls(installer: talk.relay.installer) }
                            .navigationTitle("Watch-KI")
                    }
                    Text("Rechnen und Packliste sind bereits verfügbar.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else if !WatchWeights.supported && talk.usesWatch {
                Text("Rechnen und Packlisten gehen auf der Uhr. Für freie Fragen wähle das iPhone.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if !talk.relay.availability.maySend {
                Text("Ohne iPhone sind lokale Befehle und bekannte Reisesätze verfügbar.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if talk.language == nil {
                if talk.usesWatch && WatchWeights.supported {
                    Button("Drei Farben") { fill("Nenne mir drei Farben.", proxy: proxy) }
                }
                Button("Packliste") { fill("Zeig meine Packliste", proxy: proxy) }
                Button("Rechnen") { fill("Was ist 15 Prozent von 80?", proxy: proxy) }
                Button("Bauen") { fill("Zeig mir Bauen", proxy: proxy) }
            }
        }
    }
}

private struct RecordingNotice: View {
    let talk: Conversation
    @Binding var accepted: Bool
    @Binding var showing: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                if !talk.cloud, let studio = talk.studio {
                    Button("Lumi Live") {
                        showing = false
                        studio.showVoice(language: talk.language, fromGerman: talk.fromGerman)
                    }.tint(Color.lagoon)
                    Text("Frei sprechen und Lumi unterbrechen.").font(.caption2)
                    Divider()
                }
                Image(systemName: "mic.circle.fill").font(.title2).foregroundStyle(Color.coral)
                Text("Ein Tipp startet bis zu 13 Sekunden Aufnahme. Eine Sprechpause beendet sie. Dein iPhone erkennt den Text lokal.")
                if talk.usesWatch && WatchWeights.supported {
                    Text("Das iPhone gibt den Text an LFM2.5 auf der Watch zurück. Für eine Eingabe ohne iPhone nutze die Tastatur.")
                        .foregroundStyle(Color.lagoon)
                }
                if talk.device == .automatic, talk.language == nil, !talk.cloud {
                    Text("Bei „Automatisch“ beantwortet das verfügbare iPhone freie Fragen lokal. Sonst übernimmt die Watch. Das Gerät bleibt für dieses Gespräch gleich.")
                        .foregroundStyle(Color.lagoon)
                }
                if let language = talk.language {
                    Text(language == .english
                         ? "The watch records one sentence. The paired iPhone processes it locally. Do you agree?"
                         : "El reloj graba una frase. El iPhone la procesa localmente. ¿Estás de acuerdo?")
                        .foregroundStyle(Color.lagoon)
                    Text("Nur starten, wenn beide einverstanden sind.")
                }
                if talk.cloud {
                    Text("Freie Fragen und der letzte Gesprächskontext gehen als Text über deinen Dienst an Claude.")
                }
                Button("Ein Satz") {
                    accepted = true
                    showing = false
                    talk.record()
                }.tint(Color.coral)
                if talk.language != nil && talk.studio?.audible == true {
                    Text("Im Dialog öffnet sich das Mikrofon nach jeder Antwort erneut, für bis zu vier Beiträge. Die Stopptaste beendet den Dialog.")
                    if let language = talk.language {
                        Text(language == .english
                             ? "Four turns with automatic recording after each reply. Tap Stop to end."
                             : "Cuatro turnos con grabación automática tras cada respuesta. Pulsa Stop para terminar.")
                            .foregroundStyle(Color.lagoon)
                    }
                    Button("Dialog starten") {
                        accepted = true
                        showing = false
                        talk.startDialogue()
                    }.tint(Color.lagoon)
                }
            }
            .font(.footnote)
            .multilineTextAlignment(.center)
        }
        .navigationTitle("Mikrofon")
    }
}

private struct ConversationOptions: View {
    @Bindable var studio: Studio
    let talk: Conversation
    @Binding var showing: Bool
    @Binding var microphoneAccepted: Bool

    var body: some View {
        List {
            if !talk.cloud {
                Button {
                    showing = false
                    studio.showVoice(language: talk.language, fromGerman: talk.fromGerman)
                } label: { Label("Lumi Live", systemImage: "waveform") }
            }
            if talk.language == nil && !talk.cloud {
                NavigationLink {
                    ModelSelection(talk: talk)
                } label: {
                    Label(talk.device.name, systemImage: talk.device.icon)
                }
            }
            if let pair = talk.pair {
                let saved = studio.cards.saved.contains { $0.id == pair.id }
                Button { studio.cards.toggle(pair) } label: {
                    Label(saved ? "Gespeichert" : "Merken", systemImage: saved ? "bookmark.fill" : "bookmark")
                }
            }
            if talk.language != nil {
                Button { showing = false; talk.swap() } label: {
                    Label("Tauschen", systemImage: "arrow.left.arrow.right")
                }
            }
            if studio.audible && !talk.answer.isEmpty {
                Button { showing = false; talk.speak() } label: {
                    Label("Vorlesen", systemImage: "speaker.wave.2")
                }
            }
            Toggle("Ton", isOn: $studio.audible)
            if studio.audible, !talk.cloud, microphoneAccepted {
                Section {
                    Button("Aufnahme wählen") {
                        microphoneAccepted = false
                        showing = false
                    }
                } footer: {
                    Text("Beim nächsten Tipp aufs Mikrofon kannst du einen Satz oder Lumi Live wählen.")
                }
            }
            NavigationLink("Stimmen") { VoiceSettings() }
            Picker("Figur", selection: $studio.animal) {
                ForEach(Companion.allCases) { animal in
                    Text(animal.name).tag(animal)
                }
            }
            if !talk.history.isEmpty {
                NavigationLink("Verlauf") { TurnHistory(talk: talk) }
                Button("Neu beginnen") { talk.clear(); showing = false }
            }
            if let timing = talk.timing, timing.firstText != nil {
                NavigationLink("Antwortzeit") { TurnDetails(timing: timing, origin: talk.origin) }
            }
            if talk.language == nil {
                Button("Meine Karten") { studio.present(.cards) }
            }
            Section {
                Text(talk.relay.availability.maySend ? "iPhone verbunden" : "iPhone nicht verbunden")
                if let name = SpeechOutput.voiceName(language: talk.outputLocale) { Text("Stimme · \(name)") }
            } footer: {
                Text("Beim Schließen wird der Verlauf verworfen. Gespeicherte Karten bleiben erhalten.")
            }
            .font(.footnote)
            Button("Beenden") { studio.home() }
        }
        .navigationTitle("Gespräch")
    }
}

private struct TurnDetails: View {
    let timing: TurnTiming
    let origin: String

    var body: some View {
        List {
            Section {
                if let delay = timing.detectionDelay, let voice = timing.firstWord {
                    LabeledContent("Gesamt ≈", value: "\(delay + voice) ms")
                    LabeledContent("Pause", value: "\(delay) ms")
                }
                if let ms = timing.transcript { LabeledContent("Erkannt", value: "\(ms) ms") }
                if let ms = timing.firstText { LabeledContent("Erster Text", value: "\(ms) ms") }
                if let ms = timing.fullText { LabeledContent("Vollständig", value: "\(ms) ms") }
                if let ms = timing.firstWord { LabeledContent("Stimme", value: "\(ms) ms") }
            } header: {
                Text(origin)
            } footer: {
                Text(timing.spoken
                     ? "Erkannt, Text und Stimme zählen ab Aufnahmeende. Gesamt enthält auch die erkannte Pause. Stimme misst das erste Wortsignal der Sprachsynthese."
                     : "Ab Absenden des Texts. Stimme misst das erste Wortsignal der Sprachsynthese.")
            }
        }
        .font(.footnote)
        .navigationTitle("Antwortzeit")
    }
}

private struct TurnHistory: View {
    let talk: Conversation
    var body: some View {
        List(talk.history.reversed()) { entry in
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.user ? "Du" : "Lumi")
                    .font(.caption2.bold())
                    .foregroundStyle(entry.user ? Color.lagoon : Color.coral)
                Text(verbatim: entry.text).font(.footnote)
            }
        }
        .navigationTitle("Verlauf")
    }
}
