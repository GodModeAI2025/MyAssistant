import SwiftUI

struct VoiceSetupLink: View {
    let relay: PhoneRelay

    var body: some View {
        NavigationLink {
            VoiceSetup(relay: relay)
        } label: {
            Label("KI-Stimme", systemImage: "waveform.badge.sparkles")
                .badge(relay.voiceStyle ?? "Aus")
        }
        .accessibilityIdentifier("localVoiceSetup")
    }
}

private struct VoiceSetup: View {
    let relay: PhoneRelay
    @State private var choice = "F1"
    @State private var terms = ""
    @State private var notice = ""

    private var busy: Bool { relay.live.route != nil || relay.phoneSession != nil }

    var body: some View {
        List {
            Section {
                Label(relay.voiceStyle.map { "KI-Stimme " + $0 + " aktiv" } ?? "Apple-Stimme aktiv",
                      systemImage: "waveform")
                    .font(.headline)
                Text("Supertonic 3 erzeugt die KI-Stimme auf diesem iPhone. In Lumi Live spricht dasselbe Profil Deutsch, Englisch und Spanisch.")
                Text("Bei Watch-Gesprächen erhält das gekoppelte iPhone dafür auch die Antworttexte der Uhr. Die Uhr spielt die fertige Stimme ab. Die Berechnung braucht keine Cloud.")
            } header: {
                Text("Lumi Live")
            }
            Section {
                Picker("Stimmprofil", selection: $choice) {
                    ForEach(VoiceProfile.styles, id: \.self) { style in
                        Text("Stimme " + style).tag(style)
                    }
                }
                .disabled(busy)
                .accessibilityIdentifier("selectLocalVoice")
                if let current = relay.voiceStyle {
                    if current != choice {
                        Button("Profil übernehmen") { relay.setVoice(choice) }
                            .disabled(busy)
                    }
                    Button("Zur Apple-Stimme wechseln") { relay.setVoice(nil) }
                        .disabled(busy)
                }
                if busy { Text("Beende zuerst das laufende Gespräch.").font(.footnote) }
            } footer: {
                Text("Ohne Aktivierung oder bei längerer Wartezeit spricht die Apple-Stimme. „Ein Satz & Text“ und die Demos behalten ihre bisherige Ausgabe. OpenAI Live hat eine eigene Stimme.")
            }
            Section {
                NavigationLink("Lizenz und Nutzungsbedingungen") {
                    ScrollView {
                        Text(verbatim: notice + "\n\n" + terms)
                            .font(.callout).textSelection(.enabled).padding()
                    }
                    .navigationTitle("Open RAIL-M")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .accessibilityIdentifier("voiceTerms")
                if relay.voiceStyle == nil {
                    Text("Mit der Aktivierung stimmst du der Open RAIL-M-Lizenz einschließlich der Nutzungsbeschränkungen in Abschnitt 5 und Anhang A zu. Die Stimme ist künstlich erzeugt. Bitte weise auch Gesprächspartner darauf hin.")
                        .font(.footnote)
                    if !terms.isEmpty && !notice.isEmpty {
                        Button("Zustimmen und aktivieren") { relay.setVoice(choice) }
                            .disabled(busy)
                            .accessibilityIdentifier("acceptVoiceTerms")
                    } else {
                        Text("Die Modellbedingungen sind nicht verfügbar.").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Supertonic 3 · Supertone")
            }
        }
        .navigationTitle("KI-Stimme")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            choice = relay.voiceStyle ?? "F1"
            guard let base = Bundle.main.resourceURL?.appending(path: "LumiVoice") else { return }
            terms = (try? String(contentsOf: base.appending(path: "LICENSE.txt"), encoding: .utf8)) ?? ""
            notice = (try? String(contentsOf: base.appending(path: "NOTICE.txt"), encoding: .utf8)) ?? ""
        }
    }
}
