import SwiftUI

struct VoiceSettings: View {
    @AppStorage("speech.tempo") private var tempo = 0
    @AppStorage("speech.pause") private var pause = 0

    private var deviceTitle: String {
        #if os(iOS)
        "Auf dem iPhone"
        #else
        "Auf der Watch"
        #endif
    }

    var body: some View {
        List {
            Section(deviceTitle) {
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
                    Text("Kurz").tag(-1)
                    Text("Normal").tag(0)
                    Text("Lang").tag(1)
                }
            } footer: {
                Text("Bei einer langen Sprechpause lässt Lumi dir mehr Zeit zum Überlegen. Das Tempo gilt für die gewählte Stimme.")
            }
        }
        .navigationTitle("Stimmen")
    }
}

private struct VoiceSelection: View {
    let language: String
    let title: String
    @State private var choices: [SpeechVoices.Option] = []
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
        .onAppear { choices = SpeechVoices.choices(language) }
    }
}
