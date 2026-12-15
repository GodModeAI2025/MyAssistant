import SwiftUI

struct Library: View {
    let studio: Studio
    let panel: Panel
    var body: some View {
        NavigationStack {
            switch panel {
            case .setup: SettingsView(studio: studio)
            case .translation: Languages(studio: studio)
            case .cards: CardLibrary(studio: studio)
            case .addItem: PackingEditor(studio: studio, interrupting: true)
            case .live: LiveRoom(studio: studio, talk: studio.conversation)
            case .voice: VoiceRoom(studio: studio, call: studio.call)
            case .draft:
                ScrollView {
                    VStack(spacing: 8) {
                        Text(verbatim: studio.draft)
                            .multilineTextAlignment(.center)
                        Button("Watch fragen") { studio.acceptDraft() }
                            .tint(Color.lagoon)
                        Button("Verwerfen", role: .cancel) { studio.sheet = nil }
                    }
                }
                .navigationTitle("Vom iPhone")
            }
        }
        .tint(Color.lagoon)
    }
}

private struct SettingsView: View {
    @Bindable var studio: Studio
    @State private var showCloudNotice = false
    var body: some View {
        List {
            Section("Begleitung") {
                ForEach(Companion.allCases) { animal in
                    Button {
                        studio.animal = animal
                        studio.sheet = nil
                    } label: {
                        HStack(spacing: 5) {
                            CompanionPortrait(animal: animal)
                            Text(animal.name).font(.footnote).lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            if studio.animal == animal {
                                Image(systemName: "checkmark").font(.caption).foregroundStyle(Color.lagoon)
                            }
                        }
                    }
                    .accessibilityAddTraits(studio.animal == animal ? .isSelected : [])
                    .accessibilityIdentifier(animal.rawValue)
                }
            }
            Section("Gespräch") {
                Button { studio.showVoice() } label: { Label("Lumi Live", systemImage: "waveform") }
                    .accessibilityIdentifier("liveFromSettings")
                Button { studio.chat() } label: { Label("Mit Lumi", systemImage: "mic") }
                NavigationLink {
                    ModelSelection(talk: studio.conversation)
                } label: {
                    Label("KI-Modell", systemImage: "cpu")
                }
                Button { showCloudNotice = true } label: { Label("Claude", systemImage: "cloud") }
                    .confirmationDialog("Claude über eigenen Dienst", isPresented: $showCloudNotice) {
                        Button("Neues Gespräch") { studio.chat(cloud: true) }
                    } message: {
                        Text("Freie Fragen und bis zu vier vorherige Beiträge mit Antworten gehen als Text über deinen iPhone-Dienst an Anthropic. Die Aufnahme bleibt auf deinen Geräten. Erfordert die Freigabe am iPhone.")
                    }
            }
            Section {
                NavigationLink {
                    FeelingMenu(animal: studio.animal)
                } label: {
                    Label("Animationen", systemImage: "theatermasks")
                }
                Button("Packliste London") { studio.start(.london) }
                Button("Vortrag üben") { studio.start(.talk) }
                Button("Baumhaus bauen") { studio.start(.house) }
                Button("Schütteln") { studio.start(.shake) }
                Button("Überraschung") { studio.start(.shake, single: true) }
            } header: {
                Text("Beispiele")
            } footer: {
                Text("Lokale Demo mit vorgegebenen Sätzen und KI-Stimmen. Das Mikrofon bleibt aus.")
            }
            Section {
                Toggle("Ton", isOn: $studio.audible)
                NavigationLink("Stimmen") { VoiceSettings() }
                if studio.hasSensor {
                    Toggle("Schütteln erkennen", isOn: $studio.reactToMotion)
                }
            } footer: {
                Text(studio.hasSensor ? "Bewegungen werden nur auf der Startseite erkannt." : "Schütteln lässt sich hier per Taste ausprobieren.")
            }
            if !studio.isHome {
                Button("Zur Startseite") { studio.home() }
            }
        }
        .navigationTitle("Lumi")
    }
}

private struct Languages: View {
    let studio: Studio
    var body: some View {
        List {
            Section {
                ForEach(TravelLanguage.allCases) { language in
                    Button { studio.chat(language: language) } label: {
                        Label("DE ⇄ \(language.rawValue)", systemImage: "bubble.left.and.bubble.right")
                    }
                }
            } header: {
                Text("Frei übersetzen")
            } footer: {
                Text("Bekannte Sätze bleiben auf der Watch. Für neue Sätze brauchst du Lumi und das Sprachpaket auf dem iPhone.")
            }
            Section {
                ForEach(TravelLanguage.allCases) { language in
                    NavigationLink {
                        TravelTopics(studio: studio, language: language)
                    } label: {
                        Text(language.title)
                    }
                }
            } header: {
                Text("Mit Deutsch · offline")
            } footer: {
                Text("Satz auswählen, Übersetzung zeigen und die Uhr für die Antwort weiterreichen.")
            }
            Section {
                Button { studio.start(.english) } label: {
                    Label("DE ⇄ EN", systemImage: "play.fill")
                }
                .accessibilityIdentifier("english")
                Button { studio.start(.spanish) } label: {
                    Label("DE ⇄ ES", systemImage: "play.fill")
                }
                .accessibilityIdentifier("spanish")
            } header: {
                Text("Restaurant · Demo")
            } footer: {
                Text("Hörbeispiel mit wechselnden Rollen. Das Lesezeichen speichert beide Sätze.")
            }
        }
        .navigationTitle("Reisesätze")
    }
}

private struct CardLibrary: View {
    let studio: Studio
    @State private var removeList = false
    @State private var edited: String?
    var body: some View {
        List {
            Section {
                NavigationLink {
                    PackingEditor(studio: studio)
                } label: {
                    Label("Ergänzen", systemImage: "plus")
                        .foregroundStyle(Color.lagoon)
                }
                ForEach(studio.cards.packing, id: \.self) { item in
                    PackingRow(studio: studio, item: item)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                studio.cards.remove(item)
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                            Button { edited = item } label: {
                                Label("Umbenennen", systemImage: "pencil")
                            }
                            .tint(Color.lagoon)
                        }
                        .accessibilityAction(named: "Umbenennen") { edited = item }
                }
                if !studio.cards.packing.isEmpty {
                    Button("Liste entfernen", role: .destructive) { removeList = true }
                        .font(.footnote)
                        .confirmationDialog("Liste entfernen?", isPresented: $removeList) {
                            Button("Entfernen", role: .destructive) { studio.cards.clearList() }
                        }
                }
            } header: {
                if studio.cards.packing.isEmpty {
                    Text("Packliste")
                } else {
                    Text("Gepackt · \(studio.cards.checked.count)/\(studio.cards.packing.count)")
                }
            } footer: {
                if !studio.cards.packing.isEmpty {
                    Text("Zum Bearbeiten nach links wischen.")
                }
            }
            if !studio.cards.saved.isEmpty {
                Section("Sprachkarten") {
                    ForEach(studio.cards.saved) { pair in
                        NavigationLink {
                            PhraseDetail(studio: studio, pair: pair)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(pair.direction).foregroundStyle(Color.lagoon).font(.caption)
                                Text(pair.translated).font(.footnote).lineLimit(2)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Karten")
        .navigationDestination(item: $edited) { item in
            PackingEditor(studio: studio, item: item)
        }
    }
}

private struct PackingRow: View {
    let studio: Studio
    let item: String
    var body: some View {
        let packed = studio.cards.checked.contains(item)
        Button { studio.cards.check(item) } label: {
            HStack(spacing: 3) {
                CompanionFeedback(animal: studio.animal, active: packed,
                                  pose: studio.cards.checked.count == studio.cards.packing.count ? .joy : .count,
                                  symbol: packed ? "checkmark.circle.fill" : "circle")
                Text(item).strikethrough(packed)
            }
            .foregroundStyle(packed ? Color.lagoon : .white)
        }
        .accessibilityValue(packed ? "Gepackt" : "Offen")
    }
}

private struct PhraseDetail: View {
    let studio: Studio
    let pair: Phrase
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(pair.translated).font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(pair.source).font(.footnote).foregroundStyle(Color.lagoon)
                if studio.audible {
                    if pair.clip != nil {
                        Button("Vorlesen") { studio.sayAgain(pair) }
                    } else {
                        ReadPhrase(pair: pair)
                    }
                }
                Button("Entfernen", role: .destructive) {
                    studio.cards.toggle(pair)
                    dismiss()
                }
            }
        }
        .navigationTitle(pair.direction)
    }
}

struct VoiceSettings: View {
    @AppStorage("speech.tempo") private var tempo = 0
    @AppStorage("speech.pause") private var pause = 0

    var body: some View {
        List {
            Section("Auf der Watch") {
                NavigationLink("Deutsch") { VoiceSelection(language: "de-DE", title: "Deutsch") }
                ForEach(TravelLanguage.allCases) { language in
                    NavigationLink(language.title) {
                        VoiceSelection(language: language.localeID, title: language.title)
                    }
                }
            }
            Section {
                Picker("Tempo", selection: $tempo) {
                    Text("Ruhig").tag(-1)
                    Text("Normal").tag(0)
                    Text("Zügig").tag(1)
                }
                Picker("Sprechpause", selection: $pause) {
                    Text("Kurz · 0,48 s").tag(-1)
                    Text("Normal · 0,68 s").tag(0)
                    Text("Lang · 1,1 s").tag(1)
                }
            } footer: {
                Text("Die Sprechpause bestimmt, wie lange Lumi vor dem Antworten wartet. Das Tempo gilt für die Systemstimme.")
            }
        }
        .navigationTitle("Stimmen")
    }
}

private struct VoiceSelection: View {
    let language: String
    let title: String
    @State private var choices: [SpeechOutput.Option] = []
    @AppStorage private var selected: String

    init(language: String, title: String) {
        self.language = language
        self.title = title
        _selected = AppStorage(wrappedValue: "", "speech.voice." + language)
    }

    var body: some View {
        let automatic = !choices.contains { $0.id == selected }
        List {
            Button { selected = "" } label: {
                HStack {
                    Text("Automatisch")
                    if automatic { Image(systemName: "checkmark").foregroundStyle(Color.lagoon) }
                }
            }
            if choices.isEmpty {
                Text("Keine Stimme verfügbar.").font(.footnote)
            }
            ForEach(choices) { choice in
                Button { selected = choice.id } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(choice.name)
                            Text(choice.detail).font(.caption2).foregroundStyle(.secondary)
                        }
                        if selected == choice.id { Image(systemName: "checkmark").foregroundStyle(Color.lagoon) }
                    }
                }
                .accessibilityAddTraits(selected == choice.id ? .isSelected : [])
            }
        }
        .navigationTitle(title)
        .onAppear { choices = SpeechOutput.choices(language) }
    }
}

struct ModelSelection: View {
    let talk: Conversation
    @Environment(\.dismiss) private var dismiss
    @State private var pending: AnswerDevice?

    var body: some View {
        List {
            Section {
                ForEach(AnswerDevice.allCases) { device in
                    Button {
                        guard device != talk.device else { return }
                        if talk.history.isEmpty {
                            talk.chooseDevice(device)
                            dismiss()
                        } else {
                            pending = device
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: device.icon)
                                .foregroundStyle(Color.lagoon)
                            VStack(alignment: .leading) {
                                Text(device.name).font(.footnote.weight(.semibold))
                                Text(device.detail)
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if talk.device == device {
                                Image(systemName: "checkmark").foregroundStyle(Color.lagoon)
                            }
                        }
                    }
                    .accessibilityAddTraits(talk.device == device ? .isSelected : [])
                }
            } footer: {
                Text("Rechnen und Packliste bleiben auf der Watch. „Automatisch“ wählt bei der ersten freien Frage das iPhone, wenn die Verbindung und Apple Intelligence bereit sind. Sonst antwortet die Uhr. Die Wahl gilt für dieses Gespräch. Keine Cloud.")
                Text("Die Spracherkennung läuft auf dem iPhone.")
            }
            Section("Auf der Uhr") {
                if WatchWeights.supported {
                    WatchModelControls(installer: talk.relay.installer)
                } else {
                    Text("Diese Watch unterstützt Rechnen, Packliste und Reisesätze. Freie Fragen sind über das iPhone möglich.")
                }
                NavigationLink("Lizenzen") { ModelCredits() }
            }
            .font(.footnote)
        }
        .navigationTitle("KI-Modell")
        .confirmationDialog("Neues Gespräch beginnen?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { destination in
            Button("Zu \(destination.name)") {
                talk.chooseDevice(destination)
                dismiss()
            }
        } message: { _ in
            Text("Der bisherige Verlauf wird gelöscht. Gespeicherte Karten bleiben erhalten.")
        }
    }
}

struct WatchModelControls: View {
    let installer: ModelInstaller
    @State private var confirmNetwork = false

    var body: some View {
        Group {
            if installer.ready {
                Label("LFM2.5 bereit", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.lagoon)
                Text("219 MB · Die Uhr beantwortet kurze Textfragen offline. Experimentell, bitte Fakten prüfen.")
            } else if installer.checking {
                ProgressView("Prüfe Modell …")
            } else if let progress = installer.progress {
                Text("Modell laden")
                ModelProgress(progress: progress)
                Button("Abbrechen", role: .cancel) { installer.cancelDownload() }
            } else {
                Text("LFM2.5 einmal auf dieser Uhr installieren. 219 MB für freie Textfragen.")
                if installer.receiving {
                    Label("Kommt vom iPhone", systemImage: "arrow.down.circle")
                    Text("Den Fortschritt siehst du auf dem iPhone. Die Übertragung kann im Hintergrund weiterlaufen.")
                } else {
                    Button {
                        installer.askPhone()
                    } label: {
                        Label(installer.askingPhone ? "Frage an …" : "Vom iPhone laden", systemImage: "iphone")
                    }
                    .disabled(installer.askingPhone)
                    Text("Dazu in Lumi auf dem iPhone die Watch-Verbindung einschalten.")
                }
                if let message = installer.message, !installer.receiving {
                    Text(message).foregroundStyle(Color.coral)
                }
                Button("Über WLAN laden") { confirmNetwork = true }
                    .disabled(installer.askingPhone)
                    .confirmationDialog("Direkt laden?", isPresented: $confirmNetwork) {
                        Button("219 MB laden") { installer.downloadDirectly() }
                    } message: {
                        Text("Die Watch lädt das Modell von Hugging Face. Dabei wird deine IP-Adresse sichtbar. Keine Gesprächsinhalte. Lass Lumi geöffnet.")
                    }
                Text("Rechnen, Packliste und Reisesätze funktionieren schon jetzt.")
            }
        }
        .font(.footnote)
    }
}

private struct ModelCredits: View {
    var body: some View {
        List {
            Text("NobodyWho 7.0.0 · EUPL 1.2")
            Text("LFM2.5 von Liquid AI · LFM Open License 1.0")
            ForEach(["NOTICE", "NobodyWho-EUPL-1.2", "LFM-1.0"], id: \.self) { name in
                NavigationLink(name) {
                    ScrollView {
                        if let url = Bundle.main.url(forResource: name, withExtension: "txt"),
                           let value = try? String(contentsOf: url, encoding: .utf8) {
                            Text(verbatim: value).font(.caption2)
                        }
                    }
                }
            }
        }
        .font(.footnote)
        .navigationTitle("Lizenzen")
    }
}
