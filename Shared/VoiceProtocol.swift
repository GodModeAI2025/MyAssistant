import Foundation

enum VoiceProfile {
    static let styles = ["F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5"]
    static let revision = "supertonic-3-2b5b939d-0d944a91"

    static func selected(style: String?, accepted: String?) -> String? {
        guard accepted == revision, let style, styles.contains(style) else { return nil }
        return style
    }
}

/// A watch-initiated pull, separate from the numbered live microphone stream.
/// No utterance, transcript or file is queued for background delivery.
struct VoiceRequest: Codable, Sendable {
    static let pageLimit = 6
    static let pageBytes = 46_000
    let voiceID: UUID
    let session: UUID
    let style: String
    let language: String
    let tempo: Int
    let page: Int
    let text: String

    init(session: UUID, style: String, text: String, language: String, tempo: Int,
         voiceID: UUID = UUID(), page: Int = 0) {
        self.voiceID = voiceID
        self.session = session
        self.style = style
        self.language = language
        self.tempo = tempo
        self.page = page
        self.text = text
    }

    var valid: Bool {
        guard VoiceProfile.styles.contains(style), LivePacket.languages.contains(language),
              (-1...1).contains(tempo), (-1..<Self.pageLimit).contains(page) else { return false }
        if page == 0 { return VoiceText.tagged(text, language: language) != nil }
        return text.isEmpty
    }

    func allowed(session: UUID?, style: String?) -> Bool {
        valid && session == self.session && style == self.style
    }

    func next(_ number: Int) -> Self {
        Self(session: session, style: style, text: "", language: language, tempo: tempo,
             voiceID: voiceID, page: number)
    }

    var cancel: Self { next(-1) }
}

struct VoiceFragment: Codable, Sendable {
    let voiceID: UUID
    let page: Int
    let last: Bool
    let bytes: Data

    func matches(_ request: VoiceRequest) -> Bool {
        request.voiceID == voiceID && request.page == page && page >= 0 &&
            (1...VoiceRequest.pageBytes).contains(bytes.count) &&
            (last || (bytes.count == VoiceRequest.pageBytes && page + 1 < VoiceRequest.pageLimit))
    }
}
