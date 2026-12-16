import SwiftUI

@main
struct LumiApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator)
            if let animal = GalleryCheck.animal {
                NavigationStack { ActScene(animal: animal, performance: .activity(.idle)) }
            } else {
                LumiRoot()
            }
            #else
            LumiRoot()
            #endif
        }
    }
}

struct LumiRoot: View {
    @State private var studio = Studio()
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed
    @State private var launched = false

    var body: some View {
        let visibility = LiveVisibility.resolve(active: phase == .active, dimmed: dimmed, background: phase == .background)
        let awake = visibility == .awake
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
            ZStack {
                Library(studio: studio, panel: panel)
                    .privacySensitive()
                    .opacity(awake ? 1 : 0)
                    .allowsHitTesting(awake)
                    .accessibilityHidden(!awake)
                if panel == .voice, visibility == .lowered, studio.call.active,
                   studio.call.canContinue(in: visibility) {
                    DimmedLive(call: studio.call, animal: studio.animal)
                }
            }
        }
        .onChange(of: visibility, initial: true) {
            studio.setVisibility(visibility)
            #if DEBUG
            if awake && !launched {
                launched = true
                let env = ProcessInfo.processInfo.environment
                if let name = env["LUMI_ANIMAL"], let value = Companion(rawValue: name) { studio.animal = value }
                if let route = env["LUMI_EXAMPLE"] {
                    if let demo = Example(rawValue: route) { studio.start(demo) }
                    else if let panel = Panel(rawValue: route) { studio.present(panel) }
                    #if targetEnvironment(simulator)
                    if ["pairLayout", "oneWayLayout", "pairBlockedLayout"].contains(route),
                       !studio.audible, env["LUMI_SILENT"] == "1" {
                        studio.showVoice(language: .english)
                    } else if ["listenLayout", "manualLayout"].contains(route), !studio.audible, env["LUMI_SILENT"] == "1" {
                        studio.showVoice()
                        studio.call.showTapPreview(manual: route == "manualLayout")
                    } else if route == "startingLayout", !studio.audible, env["LUMI_SILENT"] == "1" {
                        studio.showVoice()
                        studio.call.showStartingPreview()
                    } else if route == "sentenceLayout", !studio.audible, env["LUMI_SILENT"] == "1" {
                        studio.chat()
                        studio.conversation.showStartingPreview()
                    } else if route == "failureLayout", !studio.audible {
                        studio.showVoice()
                        studio.call.showFailurePreview()
                    }
                    #endif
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
