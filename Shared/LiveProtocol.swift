import Foundation

/// Round trip for the setup screen. No session, permission request, tokens or
/// user content. The distinct key cannot match a relay request or cancellation.
struct LiveProbe: Codable, Sendable {
    static let version = 3
    static var installedBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
    }
    let checkID: UUID
    let protocolVersion: Int

    init() {
        checkID = UUID()
        protocolVersion = Self.version
    }
}

struct LiveReadiness: Codable, Sendable {
    let probeID: UUID
    let protocolVersion: Int
    let enabled: Bool
    let locales: [String]
    let model: Bool
    let openAI: Bool
    let neuralVoice: String?

    init(for check: LiveProbe, enabled: Bool, locales: [String], model: Bool, openAI: Bool, neuralVoice: String? = nil) {
        probeID = check.checkID
        protocolVersion = LiveProbe.version
        self.enabled = enabled
        self.locales = enabled ? LivePacket.languages.filter { OfflineLocale.best(for: $0, installed: locales) != nil } : []
        self.model = enabled && model
        self.openAI = enabled && openAI
        self.neuralVoice = enabled ? neuralVoice.flatMap { VoiceProfile.styles.contains($0) ? $0 : nil } : nil
    }

    func answers(_ check: LiveProbe) -> Bool {
        probeID == check.checkID && protocolVersion == check.protocolVersion
            && locales == LivePacket.languages.filter(locales.contains)
            && (neuralVoice.map { VoiceProfile.styles.contains($0) } ?? true)
            && (enabled || (!model && !openAI && locales.isEmpty && neuralVoice == nil))
    }
}

/// A live stream never goes through updateApplicationContext or transferUserInfo.
/// The stream identifier changes on each start. The turn identifier changes on
/// interruption, independently for input and for generated responses.
struct LivePacket: Codable, Sendable {
    enum Event: String, Codable, Sendable {
        case check, local, interpret, openAI, input, commit, discard, interrupt, played, ping, close
        case ready, partial, recognized, interpreted, empty, onset, waiting, response, caption, output, finished, problem
    }

    let liveID: UUID
    let event: Event
    let turn: UUID?
    let text: String
    let pair: BilingualTranscript?
    let payload: Data?
    let milliseconds: Int
    var sequence: Int = 0
    // Separate from the stream payload. Older peers can ignore this optional field.
    var diagnostics: Data?

    init(_ liveID: UUID, _ event: Event, turn: UUID? = nil, text: String = "",
         payload: Data? = nil, milliseconds: Int = 0, pair: BilingualTranscript? = nil) {
        self.liveID = liveID
        self.event = event
        self.turn = turn
        self.text = text
        self.payload = payload
        self.pair = pair
        self.milliseconds = milliseconds
    }

    static let languages = ["de-DE", "en-GB", "es-ES"]
    var addressedToWatch: Bool {
        switch event {
        case .ready, .partial, .recognized, .interpreted, .empty, .onset, .waiting, .response, .caption,
             .output, .finished, .problem: true
        default: false
        }
    }

    var valid: Bool {
        guard sequence >= 0, sequence < 100_000, text.utf8.count <= 9_600,
              event == .interrupt || milliseconds == 0 else { return false }
        if let diagnostics, (event != .ping && event != .close) || diagnostics.count > 8192 { return false }
        if event != .interpreted && pair != nil { return false }
        if event != .input && event != .output && payload != nil { return false }
        switch event {
        case .check: return sequence == 0 && turn == nil && text.isEmpty
        case .interpret: return turn == nil && BilingualTranscript.otherLocales.contains(text)
        case .interpreted: return turn != nil && text.isEmpty && pair?.valid == true
        case .local: return turn == nil && Self.languages.contains(text)
        case .openAI: return turn == nil && ["bird", "squirrel"].contains(text)
        case .input, .output:
            guard let payload, (2...24_000).contains(payload.count),
                  payload.count.isMultiple(of: 2), turn != nil else { return false }
            return event == .output ? text.isEmpty : Self.languages.contains(text)
        case .interrupt: return turn != nil && text.isEmpty && (0...60_000).contains(milliseconds)
        case .partial, .recognized: return turn != nil && (1...1200).contains(text.count)
        case .caption: return turn != nil && (1...2400).contains(text.count)
        case .commit, .played, .response, .finished, .empty: return turn != nil && text.isEmpty
        case .discard: return text.isEmpty
        case .problem: return turn == nil && (1...240).contains(text.count)
        case .onset: return text.isEmpty
        case .ping, .close, .ready, .waiting: return turn == nil && text.isEmpty
        }
    }
}

/// Ignore messages from an earlier connection. Never splice a damaged stream
/// into a new one or replay an old message after a reconnect.
struct LiveSequence: Sendable {
    enum Result { case accept, stale, gap }
    let id: UUID
    private(set) var next = 0

    init(_ id: UUID) { self.id = id }

    mutating func receive(_ packet: LivePacket) -> Result {
        guard id == packet.liveID, packet.sequence >= next else { return .stale }
        guard packet.sequence == next, packet.valid else { return .gap }
        next += 1
        return .accept
    }
}

enum LiveRoute: Sendable {
    case local, openAI

    func allows(_ packet: LivePacket) -> Bool {
        switch packet.event {
        case .check, .local, .interpret, .partial, .recognized, .interpreted, .commit, .empty: return self == .local
        case .openAI, .onset, .waiting, .response, .caption, .output, .finished, .played,
             .interrupt: return self == .openAI
        default: return true
        }
    }
}

/// A tap can come between server turn detection and response creation.
/// Only a fresh speech onset may re-arm an explicitly discarded exchange.
struct LiveRemoteInput: Sendable {
    private(set) var acceptsResponse = false
    mutating func onset(muted: Bool) { acceptsResponse = !muted }
    mutating func discard() { acceptsResponse = false }
}

/// Pin each response to a single item. A cancelled response can still deliver
/// events after a new utterance began. Only truncate what was actually played.
struct LiveResponse: Sendable {
    let id: String
    let turn = UUID()
    private(set) var item: String?
    private(set) var contentIndex: Int = 0
    private(set) var generatedFrames = 0
    var complete = false

    init(id: String) { self.id = id }

    mutating func noteOutput(item: String, index: Int, frames: Int) -> Bool {
        guard !item.isEmpty, (0...32).contains(index), !complete, frames > 0,
              frames <= 24_000 * 60 - generatedFrames else { return false }
        if let original = self.item, original != item || index != contentIndex { return false }
        self.item = item
        contentIndex = index
        generatedFrames += frames
        return true
    }

    func audibleMilliseconds(_ reported: Int) -> Int {
        min(max(0, reported), generatedFrames / 24)
    }
}
