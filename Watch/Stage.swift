import SwiftUI

struct Stage: View {
    let studio: Studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 180
            let top = geo.size.height * 0.145
            let bottom = compact ? 48.0 : 55.0
            let caption = studio.cue?.text ?? ""
            let available = max(72, geo.size.height - top - bottom)
            let lines = caption.count <= 23 ? 2 : 3
            let preferred = CGFloat(lines) * (compact ? 16.5 : 19.5) + 4
            let expanded = typeSize.isAccessibilitySize || typeSize > .xLarge
            let reserved = caption.isEmpty ? 0.0 : (expanded ? available * 0.64 : min(available * 0.51, preferred))
            ZStack(alignment: .top) {
                if studio.session.status == .failed {
                    AudioProblem(studio: studio)
                } else {
                    VStack(spacing: 0) {
                        Button {
                            if studio.isShaking { studio.home() }
                            else if studio.isHome { studio.start(.greeting) }
                            else if studio.isRunning { studio.pause() }
                            else { studio.resume() }
                        } label: {
                            Avatar(studio: studio)
                                .frame(height: available - reserved)
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(studio.isHome ? "\(studio.animal.name) begrüßen" : studio.isRunning ? "Pause" : "Satz wiederholen")
                        .accessibilityIdentifier("animal")
                        .accessibilityHidden(studio.isShaking)
                        if !caption.isEmpty {
                            Subtitle(text: caption, isInput: studio.cue?.pose == .listen)
                                .frame(height: reserved)
                                .id(caption)
                                .transition(.opacity)
                        }
                        if studio.isShaking {
                            Color.clear.frame(height: bottom)
                        } else {
                            Controls(studio: studio, compact: compact)
                                .frame(height: bottom, alignment: .top)
                        }
                    }
                    .padding(.top, top)
                    .animation(reduced ? nil : .smooth(duration: 0.25), value: reserved)
                }
                if studio.isShaking {
                    Button(action: studio.home) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Schütteln beenden")
                    .accessibilityIdentifier("endShake")
                }
                if studio.session.status != .failed {
                    StatusControl(studio: studio, compact: compact)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, geo.size.width * 0.076)
                        .padding(.top, max(0, top - 31))
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct StatusControl: View {
    let studio: Studio
    let compact: Bool
    var body: some View {
        let status = studio.session.status == .paused ? "Pause" : (studio.cue?.title ?? "Lumi")
        Button {
            if studio.isShaking { studio.home() } else { studio.present(.setup) }
        } label: {
            HStack(spacing: 4) {
                Text(studio.isShaking ? "Ende" : status)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: studio.isShaking ? "xmark" : "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(Color.lagoon)
            .padding(.horizontal, 6)
            .frame(maxWidth: compact ? 87 : 108, minHeight: 34, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(studio.isShaking ? "Beenden" : "\(status). Figur und Beispiele")
        .accessibilityIdentifier("settings")
    }
}

private struct Subtitle: View {
    let text: String
    let isInput: Bool
    var body: some View {
        ViewThatFits(in: .vertical) {
            Text(text)
                .font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            Text(text)
                .font(.footnote.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(isInput ? Color.lagoon : .white)
        .padding(.horizontal, 9)
        .padding(.vertical, 1)
    }
}

private struct Controls: View {
    let studio: Studio
    let compact: Bool

    var body: some View {
        HStack(spacing: compact ? 4 : 9) {
            if studio.isHome {
                Disc(icon: "translate", label: "Reisesätze und Sprachbeispiele", id: "translate") { studio.present(.translation) }
                Disc(icon: "mic.fill", label: "Gespräch öffnen", id: "begin", primary: true) {
                    studio.chat()
                }
                Disc(icon: "rectangle.stack", label: "Meine Karten", id: "cards") { studio.present(.cards) }
            } else if studio.isChoice {
                Disc(icon: "xmark", label: "Beenden", id: "end") { studio.home() }
                Button("Üben") { studio.start(.practice) }
                    .buttonStyle(.plain).foregroundStyle(Color.coral).font(.footnote.bold())
                    .frame(minHeight: 42).accessibilityIdentifier("practice")
                Button("Erzählen") { studio.start(.tell) }
                    .buttonStyle(.plain).foregroundStyle(Color.lagoon).font(.footnote.bold())
                    .frame(minHeight: 42).accessibilityIdentifier("tell")
            } else {
                Disc(icon: "xmark", label: "Beenden", id: "end") { studio.home() }
                if studio.session.status == .finished {
                    Disc(icon: "arrow.counterclockwise", label: "Wiederholen", id: "replay", primary: true) {
                        if studio.cue?.phrase != nil { studio.resume() } else { studio.start(studio.session.example) }
                    }
                } else if studio.cue?.sound == "pack" && studio.isRunning {
                    Disc(icon: "plus", label: "Unterbrechen und selbst ergänzen", id: "interrupt", primary: true) {
                        studio.present(.addItem)
                    }
                } else {
                    Disc(icon: studio.isRunning ? "pause.fill" : "play.fill",
                         label: studio.isRunning ? "Pausieren" : "Satz erneut abspielen", id: "pause", primary: true) {
                        if studio.isRunning { studio.pause() } else { studio.resume() }
                    }
                }
                if let pair = studio.cue?.phrase {
                    let saved = studio.cards.saved.contains { $0.id == pair.id }
                    Disc(icon: saved ? "bookmark.fill" : "bookmark", label: saved ? "Sprachkarte entfernen" : "Satz speichern", id: "save") {
                        studio.cards.toggle(pair)
                    }
                } else if studio.session.canContinue {
                    Disc(icon: "forward.end.fill", label: "Nächster Schritt", id: "skip") { studio.advance() }
                } else {
                    Disc(icon: "rectangle.stack", label: "Karten öffnen", id: "cards") { studio.present(.cards) }
                }
            }
        }
        .padding(.horizontal, compact ? 6 : 12)
        .frame(maxWidth: .infinity)
    }
}

struct Disc: View {
    let icon: String
    let label: String
    let id: String
    var primary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: primary ? 21 : 18, weight: .medium))
                .foregroundStyle(primary ? Color.black : Color.white)
                .frame(minWidth: 38, maxWidth: primary ? 62 : 44, minHeight: 43)
                .background {
                    Capsule()
                        .fill(LinearGradient(colors: primary ? [Color(red: 1, green: 0.85, blue: 0.67), .coral] :
                                                [Color(white: 0.19), Color(white: 0.105)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay { Capsule().strokeBorder(.white.opacity(0.13), lineWidth: 0.8) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

private struct AudioProblem: View {
    let studio: Studio
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("Ton unterbrochen").font(.headline)
                Text(studio.cue?.text ?? "Kein Beispiel verfügbar.").font(.footnote)
                Button("Erneut versuchen") { studio.resume() }
                Button("Ohne Ton weiter") { studio.audible = false; studio.resume() }
                Button("Beenden") { studio.home() }
            }
            .padding(.horizontal, 10).padding(.vertical, 24)
            .multilineTextAlignment(.center)
        }
    }
}
