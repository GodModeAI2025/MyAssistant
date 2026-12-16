import Observation
import Speech
import SwiftUI
import Translation
import UIKit

private extension Color {
    /// Keep actionable text legible on white grouped rows as well as dark ones.
    static let lumiTint = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.39, green: 0.89, blue: 0.84, alpha: 1)
            : UIColor(red: 0.0, green: 0.39, blue: 0.37, alpha: 1)
    })
}

@main
struct LumiPhoneApp: App {
    @State private var device: OnDevice
    @State private var relay: PhoneRelay

    init() {
        let device = OnDevice()
        _device = State(initialValue: device)
        _relay = State(initialValue: PhoneRelay(device: device))
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                #if DEBUG && targetEnvironment(simulator)
                if let animal = GalleryCheck.animal {
                    ActScene(animal: animal, performance: .activity(.idle))
                } else {
                    PhoneHome(device: device, relay: relay)
                }
                #else
                PhoneHome(device: device, relay: relay)
                #endif
            }
            .tint(Color.lumiTint)
        }
    }
}

private struct PhoneHome: View {
    let device: OnDevice
    @Bindable var relay: PhoneRelay
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("phone.figure") private var animal = Companion.bird

    var body: some View {
        Form {
            Section {
                PhoneStage(animal: animal, busy: relay.busy)
                    .frame(height: 202)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.black)
                Picker("Begleiter", selection: $animal) {
                    ForEach(Companion.allCases) { companion in Text(companion.name).tag(companion) }
                }
                .pickerStyle(.segmented)
                DirectVoiceLink(device: device, relay: relay, animal: animal)
                NavigationLink {
                    FeelingMenu(animal: animal)
                } label: {
                    Label("Alle Animationen", systemImage: "theatermasks")
                }
            }
            Section {
                WatchStatus(relay: relay)
                Toggle("Watch-Verbindung", isOn: $relay.enabled)
                NavigationLink {
                    LiveSetup(device: device, relay: relay, animal: animal)
                } label: {
                    Label("Lumi Live", systemImage: "waveform")
                        .badge(relay.live.route == nil ? "" : "Aktiv")
                }
                .accessibilityIdentifier("live-setup")
                NavigationLink {
                    VoiceDiagnosticsView()
                } label: {
                    Label("Sprachdiagnose", systemImage: "list.clipboard")
                }
                .accessibilityIdentifier("voice-diagnostics")
                VoiceSetupLink(relay: relay)
                InterpreterLink(device: device, relay: relay)
                if relay.enabled { PhoneModelSetup(relay: relay) }
                NavigationLink {
                    DraftForWatch(relay: relay)
                } label: {
                    Label("Frage an die Watch", systemImage: "applewatch.radiowaves.left.and.right")
                }
                .disabled(!relay.enabled)
            } footer: {
                Text("Für Gespräche auf diesem iPhone kann die Watch-Verbindung aus bleiben.")
            }
            Section("Auf diesem iPhone") {
                NavigationLink {
                    LocalConversation(device: device, relay: relay, animal: animal)
                } label: {
                    Label("Schreiben & übersetzen", systemImage: "bubble.left.and.text.bubble.right")
                        .font(.headline)
                }
                Label {
                    Text(device.chatProblem ?? "Lokaler Chat · \(device.modelName)")
                } icon: {
                    Image(systemName: device.chatProblem == nil ? "checkmark.circle.fill" : "info.circle")
                        .foregroundStyle(device.chatProblem == nil ? Color.lumiTint : Color.secondary)
                }
                .font(.subheadline)
            }
            Section("Optional") {
                NavigationLink {
                    CloudSettings(liveRelay: relay)
                } label: {
                    Label("OpenAI Live", systemImage: "waveform.circle")
                }
                NavigationLink {
                    CloudSettings()
                } label: {
                    Label("Eigener Cloud-Dienst", systemImage: "cloud")
                }
            }
        }
        .navigationTitle("Lumi")
        .onChange(of: device.speechLanguages) { relay.publishAvailability() }
        .onChange(of: device.chatProblem) { relay.publishAvailability() }
        .onChange(of: device.permission) {
            if device.permission != .authorized, relay.live.route == .local {
                relay.stopLive(.permission)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                device.refresh()
                relay.refreshLiveAccess()
                relay.publishAvailability()
            }
        }
    }
}

private struct PhoneModelSetup: View {
    let relay: PhoneRelay

    var body: some View {
        if relay.modelReady {
            Label("LFM2.5 auf der Watch bereit", systemImage: "checkmark.circle.fill")
                .foregroundStyle(Color.lumiTint)
        } else if relay.watchModel == "unsupported" {
            Text("Auf dieser Watch laufen lokale Befehle. Wähle auf der Uhr für freie Fragen das iPhone.")
                .font(.footnote).foregroundStyle(.secondary)
        } else {
            if let progress = relay.modelProgress {
                Text("Modell wird übertragen")
                ModelProgress(progress: progress)
                Button("Übertragung abbrechen", role: .cancel) { relay.cancelModelTransfer() }
            } else {
                Button {
                    relay.sendModel()
                } label: {
                    Label("Auf Watch installieren", systemImage: "arrow.down.circle")
                }
                .accessibilityIdentifier("transfer-watch-model")
                Text(relay.modelMessage ?? "LFM2.5 · 219 MB. Die Datei ist auf diesem iPhone enthalten. Die Übertragung kann im Hintergrund weiterlaufen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct WatchStatus: View {
    let relay: PhoneRelay

    private var detail: String {
        if !relay.enabled { return "Verbindung ausgeschaltet" }
        if let mode = relay.live.route { return mode == .local ? relay.live.status : "Lumi Live · OpenAI" }
        if relay.busy { return "Lumi bearbeitet eine Anfrage …" }
        return relay.connected ? "Jetzt erreichbar" : "Öffne Lumi auf deiner Watch."
    }

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "applewatch")
                .font(.largeTitle)
                .foregroundStyle(.white)
                .frame(width: 60, height: 68)
                .background(.linearGradient(colors: [.teal, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: .rect(cornerRadius: 20))
                .overlay(alignment: .bottomTrailing) {
                    if relay.enabled && relay.connected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .green)
                            .font(.title2)
                    }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Apple Watch").font(.title3.bold())
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            if relay.busy { ProgressView() }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

private struct LiveSetup: View {
    let device: OnDevice
    @Bindable var relay: PhoneRelay
    let animal: Companion

    var body: some View {
        List {
            Section {
                DirectVoiceLink(device: device, relay: relay, animal: animal)
            } header: {
                Text("Dieses iPhone · Build \(LiveProbe.installedBuild)")
            } footer: {
                Text("Beim direkten Gespräch nutzt Lumi das Mikrofon dieses iPhones. Die Watch-Verbindung kann aus bleiben.")
            }
            Section {
                Toggle("Watch-Verbindung", isOn: $relay.enabled)
                Label(device.speechLanguages.contains(.german) ? "Deutsch ist bereit" : "Deutsch noch nicht bereit",
                      systemImage: device.speechLanguages.contains(.german) ? "checkmark.circle.fill" : "info.circle")
                    .foregroundStyle(device.speechLanguages.contains(.german) ? Color.lumiTint : .secondary)
                if !relay.live.status.isEmpty {
                    Text(relay.live.status)
                        .font(.subheadline)
                        .accessibilityIdentifier("live-step")
                }
                if relay.live.route != nil {
                    Button("Live auf der Uhr beenden", role: .destructive) {
                        relay.stopLive(.hangUp)
                    }
                }
            } header: {
                Text("Mit der Watch sprechen")
            } footer: {
                Text("Öffne „Lumi Live“ auf der Watch und wähle „Lokal starten“. Wenn Lumi nicht reagiert, tippe auf die Figur, sprich und tippe erneut. Die rote Taste beendet das Gespräch.")
            }
            Section {
                VoiceSetupLink(relay: relay)
                InterpreterLink(device: device, relay: relay)
            }
            SpeechSettings(device: device)
            Section("Auf der Uhr übersetzen") {
                Text("Öffne „Übersetzen“ auf der Watch. Wähle Deutsch ↔ Englisch oder Deutsch ↔ Spanisch, schalte den Ton ein und tippe auf „Übersetzen starten“.")
                Text("Sprich in einer der beiden Sprachen und mach kurz Pause. Lumi übersetzt jeden Satz in die andere Sprache. Dieselbe Person kann direkt weitersprechen.")
                Text("Mit einer erkannten Sprache startet eine Richtung. Unter „Übersetzen einrichten“ kannst du die zweite Sprache und für freie Sätze das Sprachpaar laden. In „Ein Satz & Text“ kannst du auch schreiben.")
            }
            Section("Länger aktiv") {
                Text("Schalte vor dem lokalen Start auf der Watch „Länger aktiv“ ein. Das Mikrofon bleibt bei gesenktem Arm an, bis du auflegst, Lumi verlässt, zwei Minuten pausierst oder eine Stunde erreicht ist.")
                Text("Ohne die Option endet Live beim Absenken oder nach 30 Sekunden Ruhe. OpenAI Live bleibt auf zehn Minuten begrenzt und endet immer beim Absenken.")
                Text("Wie lange das Display hell bleibt, bestimmt watchOS. Wähle auf der Uhr unter „Display & Helligkeit“ eine Aktivitätsdauer von 70 Sekunden und unter „Allgemein“ bei „Zur Uhr zurück“ die Option „Nach 1 Stunde“.")
            }
            Section("Antworten") {
                Text("Auf der Uhr wählst du unter „KI-Modell“ die Apple Watch mit installiertem LFM2.5 oder das iPhone. Auf dem iPhone nutzt Lumi Apple Intelligence, sofern verfügbar, sonst LFM2.5. Für „Wie geht’s dir?“ oder „Was sind fünfzehn Prozent von achtzig?“ brauchst du kein zusätzliches Modell.")
                Text("Tippe auf die Figur, um Lumi zu unterbrechen. Mit Echofilter kannst du auch dazwischenreden.")
            }
            Section {
                NavigationLink {
                    CloudSettings(liveRelay: relay)
                } label: {
                    Label("OpenAI Live", systemImage: "cloud")
                }
            } footer: {
                Text("Optional. Dabei wird Sprache über das Internet verarbeitet. Der lokale Modus wechselt nie von selbst zu OpenAI.")
            }
        }
        .navigationTitle("Lumi Live")
    }
}

struct InterpreterLink: View {
    let device: OnDevice
    @Bindable var relay: PhoneRelay

    var body: some View {
        NavigationLink {
            List {
                Section {
                    Toggle("Watch-Verbindung", isOn: $relay.enabled)
                } footer: {
                    Text("Wähle auf der Watch einmal DE ↔ EN oder DE ↔ ES. Lumi erkennt die Richtung für jeden Satz.")
                }
                SpeechSettings(device: device)
                if device.permission == .authorized {
                    Section {
                        ForEach(PhoneLanguage.allCases) { language in
                            if device.speechLanguages.contains(language) {
                                Label(language.name, systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(Color.lumiTint)
                            } else if device.installingSpeech == language {
                                ProgressView(language.name)
                            } else {
                                Button("\(language.name) laden", systemImage: "arrow.down.circle") {
                                    Task { await device.installDictation(language) }
                                }
                                .disabled(device.installingSpeech != nil)
                            }
                        }
                        if let message = device.installationMessage { Text(message).font(.footnote) }
                    } header: {
                        Text("Sprechen")
                    } footer: {
                        Text("Für beide Richtungen brauchst du Deutsch und die zweite Sprache. Mit einer Sprache kannst du schon in eine Richtung sprechen. Downloads von Apple brauchen Internet.")
                    }
                }
                LanguagePacks()
            }
            .navigationTitle("Übersetzen einrichten")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { device.refresh() }
            .onChange(of: device.speechLanguages) { relay.publishAvailability() }
        } label: {
            Label("Übersetzen einrichten", systemImage: "translate")
        }
        .accessibilityIdentifier("setupInterpreter")
    }
}

struct SpeechSettings: View {
    let device: OnDevice

    var body: some View {
        Section {
            switch device.permission {
            case .notDetermined:
                Button("Spracherkennung erlauben", systemImage: "waveform", action: device.requestPermission)
                    .disabled(device.requestingPermission)
            case .authorized:
                if device.speechLanguages.isEmpty {
                    Text("Deutsch, Englisch und Spanisch sind für die Spracherkennung gerade nicht verfügbar.")
                } else {
                    Label(device.speechLanguages.map(\.name).formatted(.list(type: .and)), systemImage: "waveform")
                }
                if device.speechLanguages.count < PhoneLanguage.allCases.count {
                    Button("Verfügbarkeit neu prüfen", systemImage: "arrow.clockwise", action: device.refresh)
                }
                NavigationLink {
                    DictationSetup(device: device)
                } label: {
                    Label("Diktatsprachen", systemImage: "globe")
                }
                .accessibilityIdentifier("dictationLanguages")
            case .denied:
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Spracherkennung in Einstellungen erlauben", destination: url)
                }
            case .restricted:
                Text("Die Spracherkennung ist auf diesem iPhone gesperrt.")
            @unknown default:
                Text("Der Status der Spracherkennung ist unbekannt.")
            }
        } header: {
            Text("Lokale Spracherkennung")
        } footer: {
            Text("Lumi erkennt gesprochene Sätze von beiden Geräten auf diesem iPhone. Ein installiertes Diktat kann einspringen, falls die Live-Erkennung abbricht. Im Einzelmodus wird die temporäre Datei nach der Erkennung gelöscht.")
        }
    }
}

struct DictationSetup: View {
    let device: OnDevice

    var body: some View {
        List {
            Section {
                ForEach(PhoneLanguage.allCases) { language in
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(language.name).font(.headline)
                            if let locale = device.dictationLocales[language.rawValue] {
                                Text("Diktat installiert · \(locale.identifier.replacingOccurrences(of: "_", with: "-"))")
                            } else if device.speechLanguages.contains(language) {
                                Text("Live bereit. Diktat optional.")
                            } else {
                                Text("Diktat für die lokale Erkennung laden.")
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        Spacer()
                        if device.dictationLocales[language.rawValue] != nil {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lumiTint)
                        } else if device.installingSpeech == language {
                            ProgressView().accessibilityLabel("Wird geladen")
                        } else {
                            Button("Laden") {
                                Task { await device.installDictation(language) }
                            }
                            .buttonStyle(.bordered)
                            .disabled(device.installingSpeech != nil || device.permission != .authorized)
                            .accessibilityLabel("\(language.name) für Diktat laden")
                        }
                    }
                }
            } footer: {
                Text("Das iPhone kann mit diesen Sprachdaten einen vollständigen Satz lokal erkennen, wenn die laufende Erkennung abbricht. Der Download von Apple braucht Internet. Für die Übersetzung freier Sätze gibt es auf der Startseite eigene Sprachpakete.")
            }
            if let message = device.installationMessage { Text(message).font(.subheadline) }
            Button("Verfügbarkeit neu prüfen", systemImage: "arrow.clockwise", action: device.refresh)
                .disabled(device.installingSpeech != nil)
        }
        .navigationTitle("Diktatsprachen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { device.refresh() }
    }
}

private struct LanguagePair: Hashable, Sendable {
    let source: PhoneLanguage
    let target: PhoneLanguage

    static let pairs = [
        LanguagePair(source: .german, target: .english),
        LanguagePair(source: .german, target: .spanish)
    ]

    var language: TravelLanguage { target == .english || source == .english ? .english : .spanish }

    var reversed: Self { Self(source: target, target: source) }
    var title: String { "\(source.name) → \(target.name)" }

    func status() async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: source.language, to: target.language)
    }
}

@MainActor @Observable
private final class PackState {
    private(set) var status: [LanguagePair: LanguageAvailability.Status] = [:]
    private(set) var configuration: TranslationSession.Configuration?
    private(set) var pending: LanguagePair?
    private var preparedReverse = false
    private(set) var errorMessage: String?

    func refresh() async {
        var current: [LanguagePair: LanguageAvailability.Status] = [:]
        for pair in LanguagePair.pairs {
            current[pair] = await pair.status()
            current[pair.reversed] = await pair.reversed.status()
        }
        if !Task.isCancelled { status = current }
    }

    func install(_ pair: LanguagePair) {
        guard pending == nil else { return }
        errorMessage = nil
        pending = pair
        preparedReverse = false
        configuration = .init(source: pair.source.language, target: pair.target.language)
    }

    func finished(success: Bool) async {
        guard let completed = pending else { return }
        await refresh()
        guard completed == pending else { return }
        // Some installations provide both directions at once. Prepare the
        // remaining direction only after the first one is confirmed installed.
        if success, !Task.isCancelled, !preparedReverse, status[completed] == .installed,
           status[completed.reversed] == .supported {
            preparedReverse = true
            pending = completed.reversed
            configuration = .init(source: completed.target.language, target: completed.source.language)
            return
        }
        let ready = status[completed] == .installed && status[completed.reversed] == .installed
        errorMessage = ready ? nil : "Das Sprachpaar ist noch nicht bereit. Bitte versuch es erneut."
        pending = nil
        configuration = nil
    }
}

private struct LanguagePacks: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var packs = PackState()

    var body: some View {
        Section {
            ForEach(LanguagePair.pairs, id: \.self) { pair in
                let forward = packs.status[pair]
                let reverse = packs.status[pair.reversed]
                let missing = forward == .installed ? pair.reversed : pair
                LabeledContent("\(pair.source.name) ↔ \(pair.target.name)") {
                    if forward == nil || reverse == nil || packs.pending == pair || packs.pending == pair.reversed {
                        ProgressView()
                    } else if forward == .installed && reverse == .installed {
                        Label("Bereit", systemImage: "checkmark.circle.fill").foregroundStyle(Color.lumiTint)
                    } else if forward == .unsupported || reverse == .unsupported {
                        Text("Nicht verfügbar")
                    } else {
                        Button("Laden", systemImage: "arrow.down.circle") { packs.install(missing) }
                            .buttonStyle(.borderless)
                            .disabled(packs.pending != nil)
                            .accessibilityLabel("Sprachpaket \(pair.language.pairName) laden")
                    }
                }
            }
            if let error = packs.errorMessage { Text(error).font(.footnote) }
        } header: {
            Text("Sprachpakete für Übersetzungen")
        } footer: {
            Text("Ein Sprachpaar genügt. Nach dem Laden übersetzt Lumi in beide Richtungen auch offline. Für den Download brauchst du Internet.")
        }
        .task(id: scenePhase) {
            if scenePhase == .active { await packs.refresh() }
        }
        .translationTask(packs.configuration) { @Sendable [packs] session in
            do {
                try await session.prepareTranslation()
                await packs.finished(success: true)
            } catch {
                await packs.finished(success: false)
            }
        }
    }
}

private struct LocalConversation: View {
    let device: OnDevice
    let relay: PhoneRelay
    let animal: Companion
    @State private var assistant = PhoneAssistant()
    @State private var performance: Performance?
    @State private var performanceStart = Date.now
    @State private var variant = 0
    @State private var modelHistory: [RelayMessage] = []
    @State private var firstSentence = ""
    @State private var translating = false
    @State private var pair = LanguagePair.pairs[0]
    @State private var needsSource = false
    @State private var input = ""
    @State private var history: [RelayMessage] = []
    @State private var translation: (value: String, direction: LanguagePair)?
    @State private var error: String?
    @State private var job: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            Section {
                PhoneStage(animal: animal, busy: job != nil,
                           activity: translating ? .read : Act.working(on: input),
                           performance: performance, performanceStart: performanceStart, variant: variant)
                .frame(height: 152)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.black)
            }
            Section {
                Picker("Modus", selection: $translating) {
                    Text("Chat").tag(false)
                    Text("Übersetzen").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(job != nil)
                if translating {
                    Picker("Sprachpaar", selection: $pair) {
                        ForEach(LanguagePair.pairs, id: \.self) { option in
                            Text(option.language.pairName).tag(option)
                        }
                    }
                    .accessibilityIdentifier("translationPair")
                    .disabled(job != nil)
                }
                TextField(translating ? "Was möchtest du übersetzen?" : "Frag Lumi …", text: $input, axis: .vertical)
                    .lineLimit(2...6)
                    .autocorrectionDisabled(translating)
                    .focused($focused)
                    .disabled(job != nil)
                if input.count > 1200 {
                    Text("Bitte kürze den Text auf 1.200 Zeichen.").font(.footnote)
                }
                if job != nil {
                    if !firstSentence.isEmpty {
                        Text(verbatim: firstSentence).foregroundStyle(Color.lumiTint)
                    }
                    HStack {
                        ProgressView()
                        Spacer()
                        Button("Abbrechen", role: .cancel) { job?.cancel() }
                    }
                } else if translating && needsSource {
                    Text("In welcher Sprache ist dieser Satz?").font(.subheadline)
                    HStack {
                        Button("Deutsch") { send(source: .german) }
                        Button(pair.target.name) { send(source: .foreign) }
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(translating ? "Übersetzen" : "Fragen", systemImage: "arrow.up.circle.fill") { send() }
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || input.count > 1200)
                }
            } footer: {
                Text(translating ? "Schreib auf Deutsch oder \(pair.target.name). Lumi erkennt die Sprache bei jedem Satz neu und übersetzt in die andere. Reisesätze gehen auch ohne Sprachpaket."
                     : "Nur auf diesem iPhone. Probiere „Zeig mir Bauen“ oder „Schau mal neugierig“.")
            }
            if let error {
                Section { Label(error, systemImage: "info.circle") }
            }
            if translating, let translation {
                Section(translation.direction.title) { Text(verbatim: translation.value).textSelection(.enabled) }
            } else if !translating, let reply = history.last, history.count >= 2 {
                Section("Lumi") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: reply.text).textSelection(.enabled)
                        Text(verbatim: history[history.count - 2].text)
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if history.count > 2 {
                        DisclosureGroup("Frühere Beiträge") {
                            ForEach(history.dropLast(2)) { message in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(message.user ? "Du" : "Lumi")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(message.user ? Color.secondary : Color.lumiTint)
                                    Text(verbatim: message.text).textSelection(.enabled)
                                }
                            }
                        }
                    }
                    Button("Gespräch löschen", role: .destructive) {
                        history.removeAll()
                        modelHistory.removeAll()
                        assistant = PhoneAssistant()
                        performance = nil
                    }
                    .disabled(job != nil)
                }
            }
        }
        .navigationTitle("Auf dem iPhone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    PhoneVoiceRoom(device: device, relay: relay, animal: animal,
                                   initialLanguage: translating ? pair.language : nil)
                } label: {
                    Label("Auf dem iPhone sprechen", systemImage: "mic.fill")
                }
                .disabled(job != nil)
                .accessibilityIdentifier("voiceFromText")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: pair) { _, _ in
            needsSource = false
            translation = nil
            error = nil
        }
        .onChange(of: input) { _, _ in
            needsSource = false
            translation = nil
            error = nil
        }
        .onChange(of: translating) { _, _ in
            error = nil
            needsSource = false
            translation = nil
            performance = nil
        }
        .task(id: performanceStart) {
            guard let performance else { return }
            do { try await Task.sleep(for: .seconds(performance.duration)) } catch { return }
            self.performance = nil
        }
        .onDisappear { job?.cancel() }
        .privacySensitive()
    }

    private func show(_ scene: Performance) {
        variant = (variant + Int.random(in: 1...2)) % 3
        performanceStart = .now
        performance = scene
    }

    private func append(_ text: String, _ answer: String, fromModel: Bool) {
        let pair = [RelayMessage(user: true, text: text), RelayMessage(user: false, text: String(answer.prefix(1200)))]
        history = Array((history + pair).suffix(16))
        if fromModel { modelHistory = Array((modelHistory + pair).suffix(6)) }
        input = ""
    }

    private func send(source: BilingualTranscript.Source? = nil) {
        focused = false
        error = nil
        performance = nil
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !translating {
            if let scene = Performance.requested(by: text) {
                show(scene)
                input = ""
                return
            }
            if let local = assistant.answer(text, animal: animal) {
                append(text, local.text, fromModel: false)
                show(.activity(Act(rawValue: local.pose.rawValue) ?? .idle))
                return
            }
        }
        var direction = pair
        let request: RelayRequest
        if translating {
            translation = nil
            let sentence = BilingualTranscript.typed(text, other: pair.target.rawValue)
            let detected = source ?? sentence.source { pair.language.knownPhrase($0, fromGerman: $1) != nil }
            guard let detected else {
                needsSource = true
                return
            }
            needsSource = false
            if detected == .foreign { direction = pair.reversed }
            request = RelayRequest(kind: .translate, text: text,
                                   source: direction.source.rawValue, target: direction.target.rawValue)
        } else {
            request = RelayRequest(kind: .chat, text: text, history: modelHistory)
        }
        job = Task {
            defer { job = nil; firstSentence = "" }
            do {
                let answer = try await device.answer(request) { sentence in
                    if !Task.isCancelled { firstSentence = sentence }
                }
                try Task.checkCancellation()
                if translating {
                    translation = (answer, direction)
                    show(.activity(.read))
                } else {
                    append(text, answer, fromModel: true)
                }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

private struct PhoneStage: View {
    let animal: Companion
    let busy: Bool
    var activity: Act = .think
    var performance: Performance?
    var performanceStart: Date?
    var variant: Int = 0
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var appearance = Date.now
    @State private var mood: Feeling?
    @State private var take = 0
    @State private var visible = true

    private func react(_ feeling: Feeling) {
        guard !busy, performance == nil else { return }
        appearance = .now
        take = (take + 1) % 3
        mood = feeling
    }

    var body: some View {
        Button {
            if let next = Feeling.allCases.filter({ $0 != mood }).randomElement() { react(next) }
        } label: {
            ZStack(alignment: .topLeading) {
                // One rig and one clock throughout a reaction. Switching between
                // two differently sized views used to move the feet on every tap.
                TimelineView(.animation(paused: reduced || phase != .active || !visible)) { tick in
                    let t = max(0, tick.date.timeIntervalSince(appearance))
                    let loop = t.truncatingRemainder(dividingBy: 4.7)
                    let act = performance ?? (busy ? nil : mood.map { Performance.mood($0) })
                    let sceneTime = performance == nil ? t : max(0, tick.date.timeIntervalSince(performanceStart ?? appearance))
                    AnimalFrame(animal: animal, pose: busy && loop < activity.duration ? activity.pose : .idle,
                                duration: activity.duration, time: act == nil ? loop : sceneTime,
                                clock: CompanionTiming.clock(tick.date), amplitude: 0, still: reduced,
                                performance: act, variant: performance == nil ? take : variant)
                }
                Text(performance?.title ?? (busy ? activity.name : mood?.title ?? "Lumi"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lagoon).padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [Color(red: 0.06, green: 0.16, blue: 0.18), .black],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(animal.name) · \(busy ? activity.name : mood?.title ?? "Gefühl zeigen")")
        .accessibilityIdentifier("phoneCompanion")
        .onScrollVisibilityChange(threshold: 0.01) { visible = $0 }
        .onChange(of: animal) { mood = nil; appearance = .now }
        .onChange(of: busy) { mood = nil; appearance = .now }
        .onChange(of: performance) { mood = nil; appearance = .now }
        #if DEBUG && targetEnvironment(simulator)
        .task(id: phase == .active && visible ? animal : nil) {
            // Repeatable visual-only timings without a UI inspector or
            // screenshot blocking the app between successive ticks.
            guard phase == .active, visible, !reduced,
                  ProcessInfo.processInfo.environment["LUMI_MOTION_BENCH"] == "1" else { return }
            NSLog("LumiMotion bench start")
            do {
                try await Task.sleep(for: .seconds(2))
                for feeling in Feeling.allCases {
                    guard !busy, visible, phase == .active, !reduced else { return }
                    react(feeling)
                    try await Task.sleep(for: .seconds(Expression.duration + 0.25))
                }
                NSLog("LumiMotion bench complete")
            } catch {}
        }
        #endif
        .task(id: appearance) {
            guard mood != nil else { return }
            do { try await Task.sleep(for: .seconds(Expression.duration)) } catch { return }
            mood = nil
        }
    }
}

private struct DraftForWatch: View {
    let relay: PhoneRelay
    @State private var question = ""
    @State private var sent = false
    @State private var problem: String?
    @State private var sending: Task<Void, Never>?
    @FocusState private var editing: Bool

    var body: some View {
        let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
        Form {
            Section {
                Label(relay.connected ? "Watch erreichbar" : "Öffne Lumi auf der Watch",
                      systemImage: relay.connected ? "checkmark.circle.fill" : "applewatch")
                    .foregroundStyle(relay.connected ? Color.lumiTint : Color.secondary)
                TextField("Deine Frage", text: $question, axis: .vertical)
                    .focused($editing)
                    .lineLimit(3...7)
                    .disabled(sending != nil)
                Button {
                    editing = false
                    sending = Task {
                        defer { sending = nil }
                        do {
                            try await relay.sendDraft(prompt)
                            try Task.checkCancellation()
                            sent = true
                        } catch {
                            if !Task.isCancelled { problem = error.localizedDescription }
                        }
                    }
                } label: {
                    if sending != nil { ProgressView() }
                    else { Label("An die Watch senden", systemImage: "paperplane.fill") }
                }
                .disabled(prompt.isEmpty || prompt.count > 600 || sending != nil || sent || !relay.connected || !relay.enabled)
                if sent {
                    Label("Auf der Uhr mit „Watch fragen“ bestätigen.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.lumiTint)
                }
                if let problem { Text(problem).foregroundStyle(.red) }
                if prompt.count > 600 { Text("Bitte auf 600 Zeichen kürzen.").foregroundStyle(.red) }
            } footer: {
                Text("Öffne die Startseite auf der Uhr. Erst nach deiner Bestätigung verarbeitet Lumi den Entwurf dort. Das iPhone erhält keine Antwortkopie.")
            }
            Section("Ideen") {
                ForEach(["Nenne mir drei Farben.", "Schau mal neugierig", "Was sind 18 mal 7?"], id: \.self) { phrase in
                    Button(phrase) { question = phrase }
                        .disabled(sending != nil)
                }
            }
        }
        .navigationTitle("Frage an die Watch")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: question) { sent = false; problem = nil }
        .onDisappear { sending?.cancel() }
        .privacySensitive()
    }
}
