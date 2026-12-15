import Foundation

/// Avoid a WatchConnectivity message for every individual text token. The
/// first fragment is immediate and the final transcript always wins.
struct LiveCaptions: Sendable {
    private var draft = ""
    private var sent = ""
    private var last: ContinuousClock.Instant?

    mutating func update(delta: String? = nil, transcript: String? = nil,
                         final: Bool = false, now: ContinuousClock.Instant = .now) -> String? {
        draft = String((transcript ?? (draft + (delta ?? ""))).prefix(2400))
        guard !draft.isEmpty, draft != sent else { return nil }
        if !final, let last, last.duration(to: now) < .milliseconds(150) { return nil }
        sent = draft
        last = now
        return draft
    }
}

/// Configuration shared with the contract tests. Keep all transport credentials
/// in the iPhone app and never include the local conversation or pack list.
enum RealtimeEvents {
    static let model = "gpt-realtime-2.1"

    struct Server: Decodable, Sendable {
        struct Response: Decodable, Sendable {
            let id: String
            let status: String?
        }
        struct Issue: Decodable, Sendable { let code: String? }
        let type: String
        let delta: String?
        let transcript: String?
        let response_id: String?
        let item_id: String?
        let content_index: Int?
        let response: Response?
        let error: Issue?
    }

    static func encoded(_ event: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: event), as: UTF8.self)
    }

    static func configure(animal: String) throws -> String {
        let identity = animal == "squirrel" ? "das Eichhörnchen" : "der Vogel"
        let instructions = """
            Du bist Lumi, \(identity) auf einer Apple Watch. Du sprichst direkt mit einem Menschen.
            Sprich zunächst natürliches Deutsch und duze ihn. Wechsle die Sprache, wenn er es wünscht.
            Sei herzlich, aufmerksam und bei passender Gelegenheit leise humorvoll. Kein Vortrag.
            Antworte meist in einem oder zwei kurzen Sätzen. Lass Raum für Rückfragen. Verzichte
            auf wiederkehrende Einleitungen und auf eine routinemäßige Rückfrage nach jeder Antwort.
            Wenn du die Person nicht verstehst, frage knapp nach. Bei einer Übersetzung sage nur
            die Übersetzung. Erfinde keine Fakten. Du hörst nur das laufende Gespräch.
            Du hast keine Werkzeuge, keine Live-Daten, keinen Zugriff auf die Uhr oder Listen.
            Behaupte niemals, etwas gespeichert, gesendet, ausgeführt oder das Mikrofon ausgeschaltet zu haben.
            Falls man das Gespräch beenden möchte, verweise kurz auf die rote Taste.
            """
        let format: [String: Any] = ["type": "audio/pcm", "rate": 24_000]
        let input: [String: Any] = [
            "format": format,
            "noise_reduction": ["type": "near_field"],
            "turn_detection": ["type": "semantic_vad", "eagerness": "medium",
                               "create_response": true, "interrupt_response": true] as [String: Any]
        ]
        let output: [String: Any] = ["format": format, "voice": "marin"]
        let session: [String: Any] = [
            "type": "realtime", "output_modalities": ["audio"], "instructions": instructions,
            "max_output_tokens": 640, "reasoning": ["effort": "minimal"],
            "audio": ["input": input, "output": output], "tools": [] as [String]
        ]
        return try encoded(["type": "session.update", "session": session])
    }

    static func interruption(_ response: LiveResponse, milliseconds: Int, autoCancelled: Bool) throws -> [String] {
        var events: [String] = []
        if !autoCancelled && !response.complete {
            events.append(try encoded(["type": "response.cancel", "response_id": response.id]))
        }
        if let item = response.item {
            events.append(try encoded(["type": "conversation.item.truncate", "item_id": item,
                                       "content_index": response.contentIndex,
                                       "audio_end_ms": response.audibleMilliseconds(milliseconds)]))
        }
        return events
    }
}
