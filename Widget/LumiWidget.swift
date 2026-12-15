import SwiftUI
import WidgetKit

@main
struct LumiWidgets: WidgetBundle {
    var body: some Widget {
        TalkWidget()
        TranslateWidget()
        CardsWidget()
    }
}

private struct TalkWidget: Widget {
    var body: some WidgetConfiguration {
        Shortcut(kind: "LumiTalk", route: "talk", icon: "mic.fill", title: "Sprechen",
                 name: "Lumi · Sprechen", detail: "Öffnet das Gespräch direkt vom Zifferblatt.").configuration
    }
}

private struct TranslateWidget: Widget {
    var body: some WidgetConfiguration {
        Shortcut(kind: "LumiTranslate", route: "translate", icon: "translate", title: "Übersetzen",
                 name: "Lumi · Übersetzen", detail: "Öffnet die Übersetzung direkt vom Zifferblatt.").configuration
    }
}

private struct CardsWidget: Widget {
    var body: some WidgetConfiguration {
        Shortcut(kind: "LumiCards", route: "cards", icon: "checklist", title: "Karten",
                 name: "Lumi · Karten", detail: "Öffnet die Karten direkt vom Zifferblatt.").configuration
    }
}

@MainActor private struct Shortcut {
    let kind: String
    let route: String
    let icon: String
    let title: String
    // WidgetKit only accepts unformatted text for configuration metadata.
    let name: LocalizedStringKey
    let detail: LocalizedStringKey

    var configuration: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TalkProvider()) { _ in
            TalkComplication(icon: icon, title: title)
                .widgetURL(URL(string: "lumi://\(route)"))
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(name)
        .description(detail)
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular])
    }
}

private struct TalkComplication: View {
    @Environment(\.widgetFamily) private var family
    let icon: String
    let title: String

    var body: some View {
        if family == .accessoryRectangular {
            HStack {
                symbol
                VStack(alignment: .leading, spacing: 0) {
                    Text("Lumi").font(.headline)
                    Text(title).font(.caption)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lumi · \(title)")
        } else {
            symbol
                .widgetLabel("Lumi")
                .accessibilityLabel("Lumi · \(title)")
        }
    }

    private var symbol: some View {
        Image(systemName: icon)
            .symbolRenderingMode(.monochrome)
            .font(.title2)
    }
}

private nonisolated struct TalkProvider: TimelineProvider {
    struct Entry: TimelineEntry {
        let date = Date()
    }

    func placeholder(in context: Context) -> Entry { Entry() }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        completion(Entry())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry()], policy: .never))
    }
}
