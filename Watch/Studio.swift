import Foundation
import CoreMotion
import Observation
import WatchKit

enum Panel: String, Identifiable {
    case setup, translation, cards, addItem, live, voice, draft
    var id: String { rawValue }
}

@Observable @MainActor
final class Studio {
    private let source: any DialogueSource
    let player = Playback()
    let conversation = Conversation()
    let call = VoiceCall()
    private let motion = CMMotionManager()
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private var detector = ShakeDetector()
    private(set) var session = Session()
    private(set) var began = Date.now
    private(set) var elapsedAtPause = 0.0
    private(set) var playingSound = false
    private(set) var visibility: LiveVisibility = .background
    var foreground: Bool { visibility == .awake }
    private(set) var reaction = 0
    private var bag: [Int] = []
    private var lastReaction = -1
    private var oneShot = false
    private(set) var draft = ""
    var sheet: Panel? {
        didSet {
            if oldValue == .draft && sheet != .draft { draft = "" }
            if oldValue == .live && sheet != .live { conversation.end() }
            if oldValue == .voice && sheet != .voice { call.end() }
            adjustSensor()
        }
    }
    var animal: Companion {
        didSet { UserDefaults.standard.set(animal.rawValue, forKey: "companion") }
    }
    var audible: Bool {
        didSet {
            UserDefaults.standard.set(audible, forKey: "audible")
            if !audible, call.active { call.finish("Live ist beendet. Der Ton ist aus.") }
        }
    }
    var reactToMotion: Bool {
        didSet { UserDefaults.standard.set(reactToMotion, forKey: "shake"); adjustSensor() }
    }
    var cards: Cards {
        didSet {
            if let data = try? JSONEncoder().encode(cards) { UserDefaults.standard.set(data, forKey: "cards.v1") }
        }
    }

    var hasSensor: Bool { motion.isDeviceMotionAvailable }
    var isHome: Bool { session.status == .home }
    var isRunning: Bool { session.status == .running }
    var cue: Cue? { session.current }
    var isChoice: Bool { session.example == .talk && cue?.sound == "prompt" && session.status != .failed }
    var isShaking: Bool { cue?.pose == .shake && session.status != .failed }
    var clockOffset: Double { oneShot ? Self.bounds[reaction] : 0 }
    var shakeEnd: Double { oneShot ? Self.bounds[reaction + 1] : Self.bounds.last ?? 19.2 }
    static let bounds = ShakeSegment.bounds

    init(source: any DialogueSource = LocalDialogue()) {
        self.source = source
        let preferences = UserDefaults.standard
        self.animal = Companion(rawValue: preferences.string(forKey: "companion") ?? "") ?? .bird
        self.audible = preferences.object(forKey: "audible") as? Bool ?? true
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["LUMI_SILENT"] == "1" { self.audible = false }
        #endif
        self.reactToMotion = preferences.bool(forKey: "shake")
        self.cards = preferences.data(forKey: "cards.v1").flatMap { try? JSONDecoder().decode(Cards.self, from: $0) } ?? Cards()
        conversation.studio = self
        conversation.relay.studio = self
        call.studio = self
    }

    func setVisibility(_ value: LiveVisibility) {
        visibility = value
        if !foreground {
            pause()
            if sheet == .live, value == .background || !conversation.awaitingPermission {
                conversation.suspend()
            }
            if sheet == .voice, call.active, !call.canContinue(in: value),
               value == .background || call.phase != .permission {
                call.end(value == .background ? "Lumi wurde verlassen. Mikrofon aus." :
                    "Arm gesenkt. Mikrofon aus. Mit „Länger aktiv“ bleibt ein lokales Gespräch offen.",
                    step: value == .background ? .background : .lowered)
            }
        } else {
            conversation.relay.update()
        }
        adjustSensor()
    }

    var showSentenceNotice = false

    func chat(language: TravelLanguage? = nil, cloud: Bool = false, sentenceMode: Bool = false) {
        pause()
        showSentenceNotice = sentenceMode
        conversation.begin(language, cloud: cloud)
        sheet = .live
    }

    func showVoice(language: TravelLanguage? = nil) {
        pause()
        conversation.relay.update()
        call.prepare(language: language)
        sheet = .voice
    }

    func receive(_ incoming: WatchDraft) -> Bool {
        let text = incoming.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard foreground, isHome, sheet == nil, !text.isEmpty, text.count <= 600 else { return false }
        draft = text
        present(.draft)
        return true
    }

    func acceptDraft() {
        guard foreground, sheet == .draft, !draft.isEmpty else { return }
        let text = draft
        chat()
        conversation.useWatchForDraft(text)
    }

    func present(_ panel: Panel) {
        pause()
        sheet = panel
    }

    func start(_ example: Example, single: Bool = false) {
        stopOutput()
        session.start(example, from: source)
        oneShot = single && example == .shake
        if oneShot {
            if bag.isEmpty {
                bag = [0,1,2,3].shuffled()
                if bag.last == lastReaction { bag.swapAt(0,3) }
            }
            reaction = bag.removeLast()
            lastReaction = reaction
        }
        sheet = nil
        WKInterfaceDevice.current().play(.click)
        presentCue()
    }

    func sayAgain(_ saved: Phrase) {
        guard saved.clip != nil else { return }
        stopOutput()
        session.start(.english, from: SavedDialogue(pair: saved))
        oneShot = false
        sheet = nil
        presentCue()
    }

    func finishPackingTurn(_ additions: [String]) {
        guard !additions.isEmpty else { return }
        stopOutput()
        session.start(.london, from: PackingReply(additions: additions))
        oneShot = false
        sheet = nil
        presentCue()
    }

    func home() {
        stopOutput()
        session.reset()
        oneShot = false
        sheet = nil
    }

    func pause() {
        guard isRunning else { return }
        elapsedAtPause = playTime(.now)
        session.pause()
        stopOutput()
    }

    func resume() {
        guard !isHome else { return }
        if session.status == .failed && cue == nil { start(session.example); return }
        session.replay()
        presentCue()
    }

    func playTime(_ date: Date) -> Double {
        if session.status == .paused { return elapsedAtPause }
        return playingSound ? max(clockOffset, player.position) : clockOffset + max(0, date.timeIntervalSince(began))
    }

    func advance() {
        guard cue != nil else { return }
        if !isRunning { session.replay() }
        complete(session.generation, success: true)
    }

    private func stopOutput() {
        timeout?.cancel()
        timeout = nil
        player.stop()
        playingSound = false
    }

    private func complete(_ generation: Int, success: Bool) {
        guard session.advance(generation, success: success) else { return }
        stopOutput()
        if isRunning { presentCue(); return }
        if session.status == .finished {
            switch session.example {
            case .greeting, .shake: home()
            case .london:
                session.reset()
                present(.cards)
            default: break
            }
        }
    }

    private func presentCue() {
        stopOutput()
        adjustSensor()
        guard let cue else { return }
        if !cue.additions.isEmpty { cards.append(cue.additions) }
        began = .now
        elapsedAtPause = 0
        let generation = session.generation
        let shake = cue.pose == .shake
        let duration = oneShot ? Self.bounds[reaction+1] - clockOffset : cue.seconds
        var clip = cue.sound
        if shake { clip = animal.rawValue + "/shake" }
        if cue.pose == .joy {
            clip = animal.rawValue
            WKInterfaceDevice.current().play(.success)
        }
        if let clip, audible, foreground {
            let soundControlsTime = cue.pose != .joy
            playingSound = soundControlsTime
            player.play(clip, from: clockOffset, length: oneShot ? duration : nil) { [weak self] success in
                guard let self, self.session.generation == generation, soundControlsTime else { return }
                self.complete(generation, success: success)
            }
            if soundControlsTime { return }
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(duration)) } catch { return }
            self?.complete(generation, success: true)
        }
    }

    private func adjustSensor() {
        motion.stopDeviceMotionUpdates()
        detector = ShakeDetector()
        guard foreground, sheet == nil, isHome, reactToMotion, hasSensor else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] value, _ in
            guard let value else { return }
            let a = value.userAcceleration
            let time = value.timestamp
            Task { @MainActor in
                guard let self, self.foreground, self.sheet == nil, self.reactToMotion, self.isHome else { return }
                if self.detector.sample(at: time, x: a.x, y: a.y, z: a.z) {
                    self.start(.shake, single: true)
                }
            }
        }
    }
}

private struct SavedDialogue: DialogueSource {
    let pair: Phrase
    func cues(for example: Example) -> [Cue] {
        [Cue(.speak, pair.direction, pair.translated, 4, sound: pair.clip, phrase: pair)]
    }
}
