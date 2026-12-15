import SwiftUI

struct PackingEditor: View {
    let studio: Studio
    let item: String?
    let interrupting: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String

    init(studio: Studio, item: String? = nil, interrupting: Bool = false) {
        self.studio = studio
        self.item = item
        self.interrupting = interrupting
        _draft = State(initialValue: item ?? "")
    }

    var body: some View {
        // Use the same parsing and duplicate checks for the preview and the saved list.
        let preview = previewChanges()
        List {
            Section {
                TextField(item == nil ? "Was fehlt?" : "Neuer Name", text: $draft)
                Button(item == nil ? "Hinzufügen" : "Speichern") {
                    studio.cards = preview.cards
                    if interrupting {
                        studio.finishPackingTurn(preview.additions)
                    } else {
                        dismiss()
                    }
                }
                .disabled(preview.cards.packing == studio.cards.packing)
                .foregroundStyle(Color.lagoon)
            } footer: {
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if item == nil { Text("Mehrere Dinge mit Komma oder „und“ trennen.") }
                } else if preview.cards.packing == studio.cards.packing && item != draft {
                    Text("Kein neuer Eintrag. Prüfe, ob er schon auf der Liste steht.")
                }
            }
            if !preview.additions.isEmpty {
                Section("Neu auf der Liste") {
                    ForEach(preview.additions, id: \.self) { name in
                        Text(name).font(.footnote)
                    }
                }
            }
        }
        .navigationTitle(item == nil ? "Ergänzen" : "Umbenennen")
    }

    private func previewChanges() -> (cards: Cards, additions: [String]) {
        var cards = studio.cards
        if let item {
            cards.rename(item, to: draft)
            return (cards, [])
        }
        let additions = cards.add(draft)
        return (cards, additions)
    }
}
