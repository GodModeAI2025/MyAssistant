import SwiftUI
import UIKit

struct VoiceDiagnosticsView: View {
    private let history: VoiceHistory
    @State private var confirmClear = false

    #if DEBUG && targetEnvironment(simulator)
    // One isolated instance across SwiftUI updates, including deletion.
    private static let sample: VoiceHistory = {
        let history = VoiceHistory()
        let id = UUID()
        let start = Date.now.addingTimeInterval(-6)
        var watch = VoiceTrace(id: id, device: .watch, mode: .live, started: start)
        var phone = VoiceTrace(id: id, device: .relay, mode: .live, started: start)
        phone.mark(.ready, at: start.addingTimeInterval(0.1))
        watch.mark(.listening, at: start.addingTimeInterval(0.5))
        watch.mark(.input, at: start.addingTimeInterval(0.6))
        for _ in 1...125 { watch.signal.observe(power: -100, threshold: -48) }
        watch.mark(.flat)
        history.ingest(watch)
        history.ingest(phone)
        return history
    }()
    #endif

    init() {
        #if DEBUG && targetEnvironment(simulator)
        let env = ProcessInfo.processInfo.environment
        if env["LUMI_SILENT"] == "1", env["LUMI_PHONE_LAYOUT"] == "diagnosis" {
            history = Self.sample
            return
        }
        #endif
        history = .shared
    }

    var body: some View {
        List {
            if let latest = history.attempts.first {
                DiagnosisSection(attempt: latest)
                    .id(latest.id)
                if history.attempts.count > 1 {
                    Section("Frühere Versuche") {
                        ForEach(history.attempts.dropFirst()) { attempt in
                            NavigationLink {
                                List { DiagnosisSection(attempt: attempt) }
                                    .navigationTitle("Früherer Versuch")
                                    .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                DiagnosisTitle(attempt: attempt)
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("Noch kein Versuch", systemImage: "waveform",
                    description: Text("Starte Lumi Live oder eine Sprachübersetzung. Öffne Lumi auf beiden Geräten, damit die Watch ihren Bericht übertragen kann."))
                    .listRowBackground(Color.clear)
            }
            Section {
                if !history.attempts.isEmpty {
                    Button("Alle Berichte löschen", role: .destructive) { confirmClear = true }
                        .accessibilityIdentifier("diagnosis-clear")
                }
            } footer: {
                Text("Die letzten vier Versuche bleiben auf diesem iPhone. Der Bericht enthält nur technische Daten, keine Aufnahmen, Gesprächsinhalte oder Gerätenamen. Nur du entscheidest, ob du ihn teilst.")
            }
        }
        .navigationTitle("Sprachdiagnose")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Alle Sprachberichte löschen?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Alle löschen", role: .destructive) { history.clear() }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}

private struct DiagnosisTitle: View {
    let attempt: VoiceAttempt

    var body: some View {
        let phone = attempt.primary.device == .phone
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(phone ? "iPhone" : "Watch") · \(attempt.primary.mode.rawValue)").font(.headline)
                Text(attempt.started.formatted(date: .abbreviated, time: .standard))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: phone ? "iphone" : "applewatch").foregroundStyle(.tint)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DiagnosisSection: View {
    let attempt: VoiceAttempt
    @State private var copied = false

    var body: some View {
        Section {
            DiagnosisTitle(attempt: attempt)
            Text(attempt.hint)
                .accessibilityIdentifier("diagnosis-hint")
            Button {
                UIPasteboard.general.setItems([["public.utf8-plain-text": attempt.report]],
                    options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)])
                copied = true
            } label: {
                Label(copied ? "Bericht kopiert" : "Bericht kopieren", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .accessibilityIdentifier("diagnosis-copy")
            ShareLink(item: attempt.report) {
                Label("Bericht teilen", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("diagnosis-share")
            DisclosureGroup("Technische Details") {
                Text(verbatim: attempt.report)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("diagnosis-details")
            }
        }
        .onChange(of: attempt.traces.map(\.revision)) { copied = false }
    }
}
