import SwiftUI

struct TravelTopics: View {
    let studio: Studio
    let language: TravelLanguage

    var body: some View {
        List(TravelTopic.allCases) { topic in
            NavigationLink {
                TravelConversation(studio: studio, language: language, topic: topic)
            } label: {
                Label(topic.title, systemImage: topic.icon)
                    .font(.footnote.weight(.medium))
            }
        }
        .navigationTitle(language.shortPair)
    }
}

private struct TravelConversation: View {
    let studio: Studio
    let language: TravelLanguage
    let topic: TravelTopic
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var fromGerman = true
    @State private var shown: Phrase?
    @State private var replyingTo: String?

    private var direction: String {
        fromGerman ? "DE → \(language.rawValue)" : "\(language.rawValue) → DE"
    }

    private var replyTitle: String {
        if !fromGerman { return "Antworten" }
        return language == .spanish ? "Responder" : "Reply"
    }

    var body: some View {
        Group {
            if let shown {
                translation(shown)
            } else {
                selection
            }
        }
        .navigationTitle(shown == nil ? topic.title : direction)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: shown?.id)
    }

    private var selection: some View {
        List {
            Button {
                fromGerman.toggle()
                replyingTo = nil
            } label: {
                Label(fromGerman ? (language == .english ? "English phrases" : "Frases en español") : "Deutsche Sätze",
                      systemImage: "book.closed")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.lagoon)
            }
            .accessibilityLabel(fromGerman ? "Sätze auf \(language.title) anzeigen" : "Sätze auf Deutsch anzeigen")
            ForEach(language.phrases(for: topic, fromGerman: fromGerman, replyingTo: replyingTo)) { pair in
                Button { shown = pair } label: {
                    Text(verbatim: pair.source)
                        .font(.body)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .id(fromGerman)
    }

    private func translation(_ pair: Phrase) -> some View {
        let saved = studio.cards.saved.contains { $0.id == pair.id }
        return ScrollView {
            VStack(spacing: 10) {
                Text(verbatim: pair.translated)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                Button {
                    replyingTo = pair.entryID
                    fromGerman.toggle()
                    shown = nil
                } label: {
                    Label(replyTitle, systemImage: "arrowshape.turn.up.left.fill")
                        .font(.footnote.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lagoon)
                .foregroundStyle(.black)
                Text(verbatim: pair.source)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.lagoon)
                if studio.audible { ReadPhrase(pair: pair) }
                HStack {
                    Button { shown = nil } label: {
                        Image(systemName: "list.bullet")
                    }
                    .accessibilityLabel("Anderen Satz wählen")
                    Button { studio.cards.toggle(pair) } label: {
                        CompanionFeedback(animal: studio.animal, active: saved, pose: .write,
                                          symbol: saved ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(saved ? Color.coral : .white)
                    }
                    .accessibilityLabel(saved ? "Sprachkarte entfernen" : "Satz speichern")
                }
            }
        }
    }
}

struct ReadPhrase: View {
    let pair: Phrase
    @State private var speaker = SpeechOutput()
    @State private var reading = false
    @State private var failed = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        Button {
            if reading {
                stop()
            } else if phase == .active && !dimmed {
                let locale = pair.direction.hasSuffix("EN") ? "en-GB" : pair.direction.hasSuffix("ES") ? "es-ES" : "de-DE"
                failed = false
                reading = true
                speaker.speak(pair.translated, language: locale, onWord: { _ in }) { success in
                    reading = false
                    failed = !success
                }
            }
        } label: {
            Label(reading ? "Stopp" : "Vorlesen", systemImage: reading ? "stop.fill" : "speaker.wave.2")
                .font(.footnote)
        }
        .onDisappear { stop() }
        .onChange(of: phase) { if phase != .active { stop() } }
        .onChange(of: dimmed) { if dimmed { stop() } }
        if failed { Text("Stimme nicht verfügbar.").font(.caption).foregroundStyle(Color.coral) }
    }

    private func stop() {
        speaker.stop()
        reading = false
    }
}
