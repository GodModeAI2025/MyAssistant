import SwiftUI

@main
struct LumiApp: App {
    var body: some Scene {
        WindowGroup { LumiRoot() }
    }
}

struct LumiRoot: View {
    @State private var studio = Studio()
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var launched = false

    var body: some View {
        let awake = phase == .active && !dimmed
        ZStack {
            Color.black.ignoresSafeArea()
            if awake {
                if studio.sheet == nil {
                    Stage(studio: studio)
                        .privacySensitive()
                }
            } else {
                Image(systemName: "moon.stars.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Color.mint)
                    .accessibilityLabel("Lumi pausiert")
            }
        }
        .sheet(item: $studio.sheet) { panel in
            // Keep the draft and navigation path while watchOS presents its input panel.
            Library(studio: studio, panel: panel)
                .privacySensitive()
                .opacity(awake ? 1 : 0)
                .accessibilityHidden(!awake)
        }
        .onChange(of: awake, initial: true) {
            studio.setForeground(awake)
            #if DEBUG
            if awake && !launched {
                launched = true
                let env = ProcessInfo.processInfo.environment
                if let name = env["LUMI_ANIMAL"], let value = Companion(rawValue: name) { studio.animal = value }
                if let route = env["LUMI_EXAMPLE"] {
                    if let demo = Example(rawValue: route) { studio.start(demo) }
                    else if let panel = Panel(rawValue: route) { studio.present(panel) }
                }
            }
            #endif
        }
        .onOpenURL { url in
            guard url.scheme == "lumi" else { return }
            if studio.sheet == .live || studio.sheet == .voice { return }
            switch url.host {
            case "talk": studio.chat()
            case "live": studio.showVoice()
            case "translate": studio.present(.translation)
            case "cards": studio.present(.cards)
            default: break
            }
        }
    }
}
