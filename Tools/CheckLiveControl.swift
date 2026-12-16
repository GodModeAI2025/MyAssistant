#if os(macOS)
import Foundation

// Compile only with PhoneLive.swift and its shared protocol types. This drives
// the shipping iPhone state machine with control messages and no user content.
// Each unused device dependency fails the check immediately if reached.
enum PhoneLanguage: String {
    case german = "de-DE", english = "en-GB", spanish = "es-ES"
    var name: String { rawValue }
}

@MainActor
final class OnDevice {
    var speechLanguages: [PhoneLanguage] = []
    let dictationLocales: [String: Locale] = [:]
    private(set) var refreshes = 0
    func refreshSpeech() { refreshes += 1 }
}

@MainActor
final class LiveUtterance {
    init(turn: UUID, language: String, interpreting: Bool, dictation: [String: Locale],
         diagnose: @escaping RecognitionDiagnostic,
         send: @escaping @MainActor (LivePacket.Event, String, BilingualTranscript?) -> Void) throws {
        fatalError("Control messages must not open a recognizer")
    }
    func append(_ bytes: Data) throws { fatalError() }
    func commit() { fatalError() }
    func cancel() { fatalError() }
}

@MainActor
final class LiveChannel {
    init(id: UUID, route: LiveRoute, failure: @escaping @MainActor (String) -> Void) {
        fatalError("Local setup must not require a separate reverse channel")
    }
    var healthy: Bool { fatalError() }
    func take(_ packet: LivePacket) -> Bool { fatalError() }
    func post(_ event: LivePacket.Event, text: String) { fatalError() }
}

@MainActor
final class RealtimeConnection {
    init(animal: String, channel: LiveChannel, failure: @escaping @MainActor (String) -> Void) {
        fatalError("Cloud connections are outside this check")
    }
    func connect() { fatalError() }
    func accept(_ packet: LivePacket) throws { fatalError() }
    func close() { fatalError() }
}

@main
struct CheckLiveControl {
    @MainActor static func main() throws {
        let phone = PhoneLive()
        let device = OnDevice()

        func send(_ event: LivePacket.Event, _ id: UUID, _ number: Int = 0,
                  diagnostics: Data? = nil, text: String = "", enabled: Bool = true, onPhone: Bool = false) throws -> LivePacket.Event? {
            var packet = LivePacket(id, event, text: text)
            packet.sequence = number
            packet.diagnostics = diagnostics
            precondition(packet.valid && !packet.addressedToWatch && LiveRoute.local.allows(packet))
            let received = try Wire.unpack(LivePacket.self, Wire.pack(packet))
            var answers = [Data]()
            phone.receive(received, enabled: enabled, allowOpenAI: false, device: device, phoneInUse: onPhone) {
                answers.append($0)
            }
            precondition(answers.count == 1)
            if answers[0] == Data([0]) { return .close }
            return try LocalLiveReply.unpack(answers[0], id: id, sequence: number, request: event, turn: nil)?.event
        }

        let check = try send(.check, UUID(), enabled: false)
        precondition(check == .ready && phone.route == nil && device.refreshes == 0)
        let occupied = try send(.local, UUID(), text: "de-DE", onPhone: true)
        let occupiedPair = try send(.interpret, UUID(), text: "en-GB", onPhone: true)
        let pressureCheck = try send(.check, UUID(), onPhone: true)
        precondition(occupied == .problem && occupiedPair == .problem && pressureCheck == .ready)
        precondition(phone.route == nil && device.refreshes == 0)
        let denied = try send(.local, UUID(), text: "de-DE", enabled: false)
        precondition(denied == .problem && phone.route == nil && device.refreshes == 0)
        let unavailable = try send(.local, UUID(), text: "de-DE")
        precondition(unavailable == .problem && phone.route == nil && device.refreshes == 1)
        device.speechLanguages = [.german]
        let badPair = try send(.interpret, UUID(), text: "en-GB")
        precondition(badPair == .problem && phone.route == nil)
        let id = UUID()
        let start = try send(.local, id, text: "de-DE")
        precondition(start == .ready && phone.localID == id)
        let checkDuringCall = try send(.check, UUID())
        precondition(checkDuringCall == .ready && phone.localID == id)
        var trace = VoiceTrace(id: id, device: .watch, mode: .live)
        trace.mark(.listening)
        let heartbeat = try send(.ping, id, 1, diagnostics: Wire.pack(trace))
        let log = VoiceHistory.shared
        precondition(log.attempts.first(where: { $0.id == id })?.traces.count == 2)
        precondition(heartbeat == nil && phone.localID == id)
        func voiceSteps() -> [VoiceStep] {
            log.attempts.first(where: { $0.id == id })?.traces.first(where: { $0.device == .relay })?.events.map(\.step) ?? []
        }
        phone.noteVoice(.voiceRequest, session: UUID())
        precondition(!voiceSteps().contains(.voiceRequest))
        phone.noteVoice(.voiceRequest, session: id)
        phone.noteVoice(.voiceCancelled, session: id)
        precondition(voiceSteps().suffix(2) == [.voiceRequest, .voiceCancelled])
        let missing = try send(.ping, id, 3)
        precondition(missing == .problem && phone.localID == nil)
        phone.noteVoice(.voiceReady, session: id)
        precondition(!voiceSteps().contains(.voiceReady))
        let stale = try send(.local, id, text: "de-DE")
        precondition(stale == .close && phone.localID == nil)
        for available in [PhoneLanguage.german, .english] {
            device.speechLanguages = [available]
            let one = InterpreterInput(other: "en-GB", installed: [available.rawValue])
            let locale = one.oneWayLocale(other: "en-GB")
            precondition(locale == available.rawValue)
            let direction = UUID()
            let activated = try send(.local, direction, text: locale!)
            precondition(activated == .ready && phone.localID == direction)
            // A delayed report for an old call must not affect a newer one.
            let closed = try send(.close, direction, 1, diagnostics: Wire.pack(trace))
            precondition(log.attempts.first(where: { $0.id == direction })?.traces.count == 1)
            precondition(closed == nil && phone.localID == nil)
        }
        device.speechLanguages = [.german, .english]
        let next = UUID()
        let interpreter = try send(.interpret, next, text: "en-GB")
        precondition(interpreter == .ready && phone.localID == next)
        let lateStop = try send(.close, id, 4)
        precondition(lateStop == .close && phone.localID == next)
        let ended = try send(.close, next, 1)
        precondition(ended == nil && phone.route == nil)
        let postClose = try send(.ping, next, 2)
        precondition(postClose == .close && phone.route == nil)
        print("20 local control exchanges passed. No recognizer, second channel, microphone or cloud.")
    }
}
#endif
