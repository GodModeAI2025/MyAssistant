import Speech
import SwiftUI
import UIKit

struct DirectVoiceLink: View {
    let device: OnDevice
    let relay: PhoneRelay
    let animal: Companion

    var body: some View {
        NavigationLink {
            PhoneVoiceRoom(device: device, relay: relay, animal: animal)
        } label: {
            Label("Auf dem iPhone sprechen", systemImage: "mic.fill")
                .font(.headline)
        }
        .accessibilityIdentifier("phoneVoice")
    }
}

struct PhoneVoiceRoom: View {
    let device: OnDevice
    let relay: PhoneRelay
    let animal: Companion
    @State private var language: TravelLanguage?
    @State private var call = PhoneVoice()
    @Environment(\.scenePhase) private var lifecycle
    @Environment(\.verticalSizeClass) private var heightClass

    init(device: OnDevice, relay: PhoneRelay, animal: Companion, initialLanguage: TravelLanguage? = nil) {
        self.device = device
        self.relay = relay
        self.animal = animal
        _language = State(initialValue: initialLanguage)
    }

    var body: some View {
        GeometryReader { space in
            let compact = heightClass == .compact
            let height = compact ? 146 : min(340, max(176, space.size.height * 0.43))
            ScrollView {
                VStack(spacing: compact ? 10 : 18) {
                    PhoneVoiceStage(call: call, animal: animal)
                        .frame(height: height)
                    if call.active {
                        if let voice = call.activeVoice ?? relay.voiceStyle.map({ "KI-Stimme " + $0 }) {
                            Text(voice).font(.footnote.weight(.medium)).foregroundStyle(Color.lagoon)
                        }
                        PhoneCaptions(call: call, language: language)
                    } else {
                        PhoneVoiceSetup(device: device, relay: relay, call: call, language: $language)
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 16)
                .frame(minHeight: space.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PhoneVoiceControls(call: call, device: device, relay: relay, animal: animal, language: language)
        }
        .background {
            LinearGradient(colors: [Color(red: 0.055, green: 0.15, blue: 0.18), .black],
                           startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .tint(Color.lagoon)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationTitle("Lumi Live")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !call.active {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        VoiceSettings()
                    } label: {
                        Label("Stimmen und Tempo", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("phoneVoices")
                }
            }
        }
        .onAppear {
            call.foreground = lifecycle == .active
            device.refresh()
            #if DEBUG && targetEnvironment(simulator)
            call.applyLayoutExample(language: &language)
            #endif
        }
        .onChange(of: lifecycle) { _, value in
            call.foreground = value == .active
            if value == .active {
                device.refresh()
            } else if value == .background || call.phase != .permission {
                call.stop("Lumi wurde verlassen. Mikrofon aus.", problem: false)
            }
        }
        .onDisappear {
            call.foreground = false
            call.stop()
        }
        .privacySensitive()
    }
}

private struct PhoneVoiceStage: View {
    let call: PhoneVoice
    let animal: Companion
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var lifecycle

    var body: some View {
        Button(action: call.tapFigure) {
            let still = reduced || lifecycle != .active
            TimelineView(.animation(minimumInterval: CompanionTiming.active, paused: still)) { tick in
                let time = max(0, tick.date.timeIntervalSince(call.motionStart))
                let gesture = call.scene == nil && call.pose.hasFrames && !still
                    ? WorkingGesture(call.pose, animal: animal, variant: call.variant, elapsed: time) : nil
                AnimalFrame(animal: animal, pose: gesture?.pose ?? call.pose,
                            duration: gesture?.duration ?? 1.3, time: gesture?.time ?? time,
                            clock: still ? 0 : CompanionTiming.clock(tick.date),
                            amplitude: call.mouth, still: still, performance: call.scene, variant: call.variant)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(call.figureAction != nil)
        .accessibilityLabel(call.figureAction ?? animal.name)
        .accessibilityHidden(call.figureAction == nil)
    }
}

private struct PhoneVoiceSetup: View {
    let device: OnDevice
    let relay: PhoneRelay
    let call: PhoneVoice
    @Binding var language: TravelLanguage?

    var body: some View {
        VStack(spacing: 14) {
            Text("Auf diesem iPhone")
                .font(.title2.bold())
            Picker("Modus", selection: $language) {
                Text("Gespräch").tag(TravelLanguage?.none)
                ForEach(TravelLanguage.allCases) { choice in
                    Text(choice.shortPair).tag(Optional(choice))
                }
            }
            .pickerStyle(.segmented)
            .environment(\.colorScheme, .dark)
            .accessibilityIdentifier("phoneMode")
            if let message = call.notice {
                VStack(spacing: 4) {
                    if let step = call.lastStep {
                        Text("Zuletzt · " + step).font(.footnote.weight(.semibold))
                    }
                    Text(message)
                    if call.needsSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                        Link(destination: url) {
                            Text("Einstellungen öffnen")
                                .fontWeight(.semibold)
                                .frame(minHeight: 46)
                                .padding(.horizontal, 16)
                                .background(.white.opacity(0.13), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .padding(.top, 6)
                    }
                }
                .foregroundStyle(call.lastStep == nil ? Color.lagoon : Color.coral)
                .accessibilityIdentifier("phoneVoiceNotice")
            }
            if relay.live.route != nil {
                Text("Auf der Watch läuft bereits ein Gespräch.")
                Button("Live auf der Watch beenden", role: .destructive) {
                    relay.stopLive(.hangUp)
                }
                .buttonStyle(.bordered)
            } else if let language {
                Text(language.pairName).font(.headline)
                let mode = InterpreterInput(other: language.localeID, installed: device.speechLanguages.map(\.rawValue))
                if mode == .german || mode == .other {
                    Text(mode == .german ? "Deutsch → \(language.title)" : "\(language.title) → Deutsch")
                        .foregroundStyle(Color.lagoon)
                    Text("Für beide Richtungen die zweite Diktatsprache laden.")
                } else {
                    Text("Lumi erkennt die Richtung bei jedem Satz neu.")
                }
                Text("Startet erst, wenn alle einverstanden sind.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.82))
                InterpreterLink(device: device, relay: relay).foregroundStyle(Color.lagoon)
            } else {
                Text("Sag zum Beispiel „Wie geht’s dir?“ und sprich danach einfach weiter.")
                    .foregroundStyle(.white.opacity(0.86))
                Text(device.chatProblem ?? "Antworten lokal · \(device.modelName)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lagoon)
            }
            VoiceSetupLink(relay: relay).foregroundStyle(Color.lagoon)
            Text("Ohne Watch und ohne Cloud. Erst beim Start fragt Lumi nach der Freigabe. Beim Verlassen endet das Gespräch.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
            if language == nil, device.permission == .authorized {
                NavigationLink {
                    DictationSetup(device: device)
                } label: {
                    Label("Diktatsprachen", systemImage: "globe")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .foregroundStyle(Color.lagoon)
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.horizontal, 23)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PhoneCaptions: View {
    let call: PhoneVoice
    let language: TravelLanguage?

    private var listeningText: String {
        guard let language else { return "Sprich einfach los." }
        switch call.interpreter {
        case .german: return "Deutsch → \(language.title)"
        case .other: return "\(language.title) → Deutsch"
        default: return language.pairName
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            if let pair = call.choices, let language {
                Text("In welcher Sprache war der Satz?").font(.headline)
                HStack(spacing: 12) {
                    Button { call.choose(.german) } label: {
                        Text("Deutsch").frame(minHeight: 32)
                    }
                    .disabled(pair.german == nil)
                    Button { call.choose(.foreign) } label: {
                        Text(language.title).frame(minHeight: 32)
                    }
                    .disabled(pair.foreign == nil)
                }
                .buttonStyle(.bordered)
                .environment(\.colorScheme, .dark)
                Button(action: call.repeatSentence) {
                    Label("Noch einmal sagen", systemImage: "arrow.counterclockwise")
                        .frame(minHeight: 46)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                }
            } else {
                if !call.inputText.isEmpty {
                    Text(verbatim: call.inputText)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.lagoon)
                }
                if !call.answerText.isEmpty {
                    Text(verbatim: call.answerText)
                        .font(.title3.weight(.semibold))
                }
                if let notice = call.notice {
                    Text(notice)
                } else if call.inputText.isEmpty && call.answerText.isEmpty && call.phase == .listening && !call.muted {
                    Text(listeningText)
                        .font(.title3.weight(.semibold))
                }
                if call.phase == .listening && !call.muted {
                    Text("Für einen manuellen Satz auf Lumi tippen, sprechen und erneut tippen.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.75))
                } else if call.dialog.interruptible {
                    Text(call.echoControl ? "Sprich dazwischen oder tippe auf Lumi." : "Tippe zum Unterbrechen auf Lumi.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .padding(.horizontal, 22)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PhoneVoiceControls: View {
    let call: PhoneVoice
    let device: OnDevice
    let relay: PhoneRelay
    let animal: Companion
    let language: TravelLanguage?

    var body: some View {
        VStack(spacing: 12) {
            if call.active {
                HStack(spacing: 12) {
                    Button(action: call.toggleMute) {
                        Image(systemName: call.muted ? "mic.slash.fill" : "mic.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .frame(width: 56, height: 56)
                            .background(.white.opacity(0.17), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!call.canMute)
                    .opacity(call.canMute ? 1 : 0.45)
                    .accessibilityLabel(call.muted ? "Mikrofon einschalten" : "Stummschalten")
                    .accessibilityIdentifier("mutePhoneLive")
                    VStack(spacing: 8) {
                        Text(call.status)
                            .font(.headline)
                            .minimumScaleFactor(0.75)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("phoneVoiceStatus")
                        if call.phase == .hearing || call.phase == .listening {
                            PhoneInputLevel(call: call)
                        } else if call.muted {
                            Text("Mikrofon aus").font(.footnote)
                        } else if call.phase == .choosing || (call.phase == .speaking && !call.echoControl) {
                            Text("Eingabe pausiert").font(.footnote)
                        }
                    }
                    .foregroundStyle(Color.lagoon)
                    .frame(maxWidth: .infinity)
                    Button { call.stop() } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.title2)
                            .frame(width: 56, height: 56)
                            .background(Color.red, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Gespräch beenden")
                    .accessibilityIdentifier("endPhoneLive")
                }
            } else {
                Button {
                    call.start(device: device, relay: relay, animal: animal, language: language)
                } label: {
                    Label(language == nil ? "Gespräch starten" : "Übersetzen starten", systemImage: "waveform")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 55)
                        .background(Color.lagoon, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(relay.busy || relay.live.route != nil || device.requestingPermission)
                .opacity(relay.busy || relay.live.route != nil || device.requestingPermission ? 0.45 : 1)
                .accessibilityIdentifier("startPhoneLive")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: 530)
        .frame(maxWidth: .infinity)
        .background(.black)
    }
}

private struct PhoneInputLevel: View {
    let call: PhoneVoice

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<9) { bar in
                Capsule()
                    .fill(Color.lagoon.opacity(call.level * 9 > Double(bar) ? 1 : 0.26))
                    .frame(width: 6, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}
