import Foundation

enum AnswerDevice: String, CaseIterable, Identifiable, Sendable {
    case watch, automatic, phone
    var id: String { rawValue }
}

struct PhoneAvailability: Sendable {
    let connected: Bool
    let allowed: Bool?
    let modelReady: Bool?
    static let offline = Self(connected: false, allowed: nil, modelReady: nil)

    var maySend: Bool { connected && allowed == true }
}

/// Decide only on the first *free* question. A link change must never export
/// earlier Watch turns, replay a prompt or silently discard conversation context.
struct AnswerRouting: Sendable {
    enum Target: Sendable { case watch, phone }
    private var selected: Target?

    func resolve(_ preference: AnswerDevice, phone: PhoneAvailability) -> Target {
        switch preference {
        case .watch: .watch
        case .phone: .phone
        case .automatic: selected ?? (phone.maySend && phone.modelReady == true ? .phone : .watch)
        }
    }

    mutating func begin(_ preference: AnswerDevice, phone: PhoneAvailability) -> Target {
        let target = resolve(preference, phone: phone)
        selected = target
        return target
    }

    mutating func reset() { selected = nil }
}

struct WatchDraft: Codable, Sendable {
    let id: UUID
    let text: String
}

struct DraftReceipt: Codable, Sendable {
    let id: UUID
    let accepted: Bool
}

struct RelayMessage: Codable, Sendable, Identifiable {
    let id: UUID
    let user: Bool
    let text: String

    init(user: Bool, text: String) {
        id = UUID()
        self.user = user
        self.text = text
    }
}

struct RelayRequest: Codable, Sendable {
    enum Kind: String, Codable, Sendable { case transcribe, interpret, translate, chat }
    let id: UUID
    let kind: Kind
    let text: String
    let audio: Data?
    let source: String
    let target: String
    let history: [RelayMessage]
    let cloud: Bool

    init(kind: Kind, text: String = "", audio: Data? = nil, source: String = "de-DE",
         target: String = "de-DE", history: [RelayMessage] = [], cloud: Bool = false) {
        id = UUID()
        self.kind = kind
        self.text = text
        self.audio = audio
        self.source = source
        self.target = target
        self.history = history
        self.cloud = cloud
    }

    var valid: Bool {
        let locales = ["de-DE", "en-GB", "es-ES"]
        guard locales.contains(source), locales.contains(target), text.count <= 1200,
              history.count <= 8, history.allSatisfy({ $0.text.count <= 1200 }) else { return false }
        switch kind {
        case .chat: return audio == nil && !text.isEmpty
        case .translate: return audio == nil && !text.isEmpty && history.isEmpty && source != target && !cloud
        case .interpret:
            return source == "de-DE" && BilingualTranscript.otherLocales.contains(target)
                && text.isEmpty && history.isEmpty && (1...52_000).contains(audio?.count ?? 0) && !cloud
        case .transcribe: return text.isEmpty && history.isEmpty && (1...52_000).contains(audio?.count ?? 0) && !cloud
        }
    }
}

struct RelayReply: Codable, Sendable {
    let id: UUID
    var text = ""
    var problem: String? = nil
    var pair: BilingualTranscript? = nil
}

struct RelayFailure: LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Wire {
    static func pack<T: Encodable>(_ value: T) throws -> Data {
        let coder = PropertyListEncoder()
        coder.outputFormat = .binary
        let data = try coder.encode(value)
        guard data.count <= 60_000 else { throw RelayFailure("Der Beitrag ist zu lang. Bitte kürzer versuchen.") }
        return data
    }

    static func unpack<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        guard data.count <= 60_000 else { throw RelayFailure("Die Nachricht ist zu groß.") }
        return try PropertyListDecoder().decode(type, from: data)
    }
}

struct RelayCancel: Codable, Sendable {
    let id: UUID
}

#if os(iOS) || os(macOS)
/// Keep the file alive for every asynchronous reader of a single submission.
/// The scope owns cleanup, including failed writes, errors and cancellation.
enum TemporaryInput {
    @MainActor
    static func withFile<Value>(_ bytes: Data, extension fileExtension: String,
                                read: @MainActor (URL) async throws -> Value) async throws -> Value {
        try Task.checkCancellation()
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString).appendingPathExtension(fileExtension)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            #if os(iOS)
            try bytes.write(to: url, options: [.atomic, .completeFileProtection])
            #else
            try bytes.write(to: url, options: .atomic)
            #endif
        } catch {
            throw RelayFailure("Das iPhone konnte die Eingabe nicht bereitstellen.")
        }
        let value = try await read(url)
        try Task.checkCancellation()
        return value
    }
}
#endif
