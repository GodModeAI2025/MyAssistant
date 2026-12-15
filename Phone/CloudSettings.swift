import Foundation
import Security
import SwiftUI

final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor CloudService {
    fileprivate static let shared = CloudService(account: "watch-chat")
    static let voice = CloudService(account: "watch-live")
    private let account: String

    fileprivate struct Status: Sendable {
        let origin: String
        let enabled: Bool
    }

    fileprivate enum Change: Sendable {
        case load, save(origin: String, token: String), enable(Bool), delete
    }

    private struct Credentials: Codable {
        let origin: String
        let token: String
        var enabled: Bool
    }

    private struct Body: Encodable {
        struct Turn: Encodable {
            let user: Bool
            let text: String
        }
        let text: String
        let history: [Turn]
    }

    private struct Reply: Decodable { let text: String }

    private var active: URLSession?
    private init(account: String) { self.account = account }

    func voiceEnabled() -> Bool { account == "watch-live" && (try? read()?.enabled) == true }

    static func answer(_ request: RelayRequest) async throws -> String {
        try await shared.send(request)
    }

    fileprivate func configure(_ change: Change) throws -> Status? {
        var credentials: Credentials
        switch change {
        case .load:
            guard let stored = try read() else { return nil }
            credentials = stored
        case .save(let origin, let token):
            let address = try Self.origin(origin)
            try Self.checkToken(token)
            credentials = Credentials(origin: address.absoluteString, token: token, enabled: false)
            try store(credentials)
        case .enable(let enabled):
            guard let stored = try read() else { return nil }
            credentials = stored
            credentials.enabled = enabled
            try store(credentials)
        case .delete:
            stop()
            let result = SecItemDelete(key as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else {
                throw RelayFailure("Die Zugangsdaten konnten nicht gelöscht werden.")
            }
            return nil
        }
        return Status(origin: credentials.origin, enabled: credentials.enabled)
    }

    private func stop() {
        active?.invalidateAndCancel()
        active = nil
    }

    private static func origin(_ input: String) throws -> URL {
        var raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasSuffix("/") { raw.removeLast() }
        guard !raw.contains("%"), !raw.contains("\\"), !raw.hasSuffix(":"),
              let parts = URLComponents(string: raw, encodingInvalidCharacters: false),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.port.map({ (1...65535).contains($0) }) ?? true,
              parts.user == nil, parts.password == nil, parts.path.isEmpty,
              parts.query == nil, parts.fragment == nil, let url = parts.url else {
            throw RelayFailure("Gib nur die HTTPS-Adresse deines Dienstes ein, ohne Pfad oder Anmeldedaten.")
        }
        return url
    }

    private static func checkToken(_ value: String) throws {
        let prefixes = ["sk-", "sk_", "ek_", "gsk_", "xai-", "aiza", "hf_", "github_pat_", "ghp_"]
        let lower = value.lowercased()
        guard (32...256).contains(value.utf8.count),
              value.range(of: #"\A[A-Za-z0-9._~+/-]+=*\z"#, options: .regularExpression) != nil,
              !prefixes.contains(where: { lower.hasPrefix($0) }) else {
            throw RelayFailure("Verwende einen eigenen Geräte-Token mit 32 bis 256 Zeichen. Anbieter-Schlüssel gehören auf deinen Server.")
        }
    }

    // One device-only item binds the token, destination and opt-in atomically.
    private var key: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "de.lumi.studio.cloud",
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }

    private func read() throws -> Credentials? {
        var query = key
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let result = SecItemCopyMatching(query as CFDictionary, &item)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let data = item as? Data,
              let credentials = try? JSONDecoder().decode(Credentials.self, from: data) else {
            throw RelayFailure("Die Zugangsdaten im iPhone-Schlüsselbund sind nicht verfügbar.")
        }
        return credentials
    }

    private func store(_ credentials: Credentials) throws {
        stop()
        let values: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(credentials),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var result = SecItemUpdate(key as CFDictionary, values as CFDictionary)
        if result == errSecItemNotFound {
            let item = key.merging(values) { _, value in value }
            result = SecItemAdd(item as CFDictionary, nil)
        }
        guard result == errSecSuccess else {
            throw RelayFailure("Die Zugangsdaten konnten nicht im iPhone-Schlüsselbund gespeichert werden.")
        }
    }

    private func send(_ request: RelayRequest) async throws -> String {
        try Task.checkCancellation()
        guard request.cloud, request.kind == .chat, request.audio == nil, request.valid,
              !request.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              request.text.utf16.count <= 1200, request.history.count <= 8,
              request.history.allSatisfy({
                  !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  $0.text.utf16.count <= ($0.user ? 1200 : 2400)
              }) else {
            throw RelayFailure("Dieser Beitrag ist für den Cloud-Chat ungültig oder zu lang.")
        }
        guard let credentials = try read(), credentials.enabled else {
            throw RelayFailure("Gib deinen Cloud-Dienst in Lumi auf dem iPhone frei.")
        }
        let origin = try Self.origin(credentials.origin)
        try Self.checkToken(credentials.token)
        let endpoint = origin.appending(path: "v1/chat")
        let body = Body(text: request.text, history: request.history.map { .init(user: $0.user, text: $0.text) })
        guard let data = try? JSONEncoder().encode(body), data.count <= 65_536 else {
            throw RelayFailure("Dieser Beitrag ist zu lang. Bitte starte ein neues Gespräch.")
        }

        let response = try await requestData(data, endpoint: endpoint, token: credentials.token)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: response),
              reply.text.utf16.count <= 2400,
              !reply.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RelayFailure("Dein Dienst hat keine gültige Textantwort gesendet.")
        }
        return reply.text
    }

    /// Ask the private service only for a short-lived access credential. The
    /// service never sees the microphone, captions, model history or device ID.
    func liveAccess() async throws -> String {
        guard account == "watch-live", let credentials = try read(), credentials.enabled else {
            throw RelayFailure("Richte OpenAI Live in Lumi auf dem iPhone ein.")
        }
        try Self.checkToken(credentials.token)
        let url = try Self.origin(credentials.origin).appending(path: "v1/live")
        let data = try await requestData(Data("{}".utf8), endpoint: url, token: credentials.token)
        struct Access: Decodable { let value: String }
        guard let result = try? JSONDecoder().decode(Access.self, from: data),
              result.value.hasPrefix("ek_"), (12...4096).contains(result.value.utf8.count),
              result.value.range(of: #"\Aek_[A-Za-z0-9._~+/-]{9,}=*\z"#, options: .regularExpression) != nil else {
            throw RelayFailure("Der Dienst hat keine gültige Live-Freigabe gesendet.")
        }
        return result.value
    }

    private func requestData(_ data: Data, endpoint: URL, token: String) async throws -> Data {
        var post = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
        post.httpMethod = "POST"
        post.httpBody = data
        post.setValue("application/json", forHTTPHeaderField: "Content-Type")
        post.setValue("application/json", forHTTPHeaderField: "Accept")
        post.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        post.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 18
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        stop()
        active = session
        defer { if active === session { stop() } }
        do {
            try Task.checkCancellation()
            let (bytes, response) = try await session.bytes(for: post)
            guard let http = response as? HTTPURLResponse, http.url == endpoint else {
                throw RelayFailure("Die Antwort stammt nicht vom eingestellten Dienst.")
            }
            switch http.statusCode {
            case 200...299: break
            case 300...399: throw RelayFailure("Der Dienst leitet die Anfrage um. Bitte prüfe die Server-Adresse.")
            case 401, 403: throw RelayFailure("Der Dienst hat den Geräte-Token abgelehnt.")
            case 429: throw RelayFailure("Bitte warte kurz, bevor du erneut fragst.")
            default: throw RelayFailure("Dein Cloud-Dienst konnte diese Anfrage nicht beantworten.")
            }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 32_768 else { throw RelayFailure("Die Antwort des Dienstes ist zu groß.") }
                data.append(byte)
            }
            try Task.checkCancellation()
            guard active === session else { throw CancellationError() }
            return data
        } catch let failure as RelayFailure {
            throw failure
        } catch {
            guard active === session, !Task.isCancelled else { throw CancellationError() }
            if (error as? URLError)?.code == .timedOut {
                throw RelayFailure("Der Dienst hat nicht rechtzeitig geantwortet.")
            }
            throw RelayFailure("Dein Cloud-Dienst ist gerade nicht erreichbar.")
        }
    }
}

struct CloudSettings: View {
    var liveRelay: PhoneRelay? = nil
    private var voice: Bool { liveRelay != nil }
    @State private var status: CloudService.Status?
    @State private var origin = ""
    @State private var token = ""
    @State private var working = false
    @State private var problem: String?
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                if voice {
                    Label("OpenAI Live", systemImage: "waveform").font(.headline)
                    Text("Nur wenn du auf der Watch „Mit OpenAI starten“ wählst, sendet dieses iPhone den laufenden Mikrofonton an OpenAI. Die Antwort kommt als KI-Stimme zurück. Es fallen API-Kosten an. Dein ChatGPT-Abo genügt dafür nicht.")
                    Text("Dein eigener Dienst stellt den kurzlebigen Zugang aus. Den OpenAI-Schlüssel legst du nur dort ab. Die lokale Variante braucht diesen Zugang nicht.")
                    Link("Anleitung für den Live-Dienst", destination: URL(string: "https://github.com/GodModeAI2025/MyAssistant/blob/main/Service/LIVE.md")!)
                } else {
                    Label("Claude über deinen Dienst", systemImage: "cloud").font(.headline)
                    Text("Wenn du auf der Watch „Claude“ wählst, gehen dein Text und bis zu acht vorherige Beiträge über deinen Dienst an Claude. In diesem Modus bleiben Aufnahmen und Übersetzungen lokal.")
                        .font(.subheadline)
                }
            }
            if let status {
                Section {
                    LabeledContent("Server", value: status.origin)
                    Toggle(voice ? "OpenAI Live freigeben" : "Cloud-Chat freigeben", isOn: Binding(
                        get: { status.enabled },
                        set: { update(.enable($0)) }
                    ))
                } footer: {
                    Text(voice ? "Jedes Gespräch mit OpenAI startest du ausdrücklich auf der Uhr." : "Die Watch wechselt nie automatisch in den Cloud-Chat.")
                }
            }
            Section {
                TextField("https://dein-server.de", text: $origin)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("HTTPS-Adresse des Dienstes")
                SecureField("Geräte-Token", text: $token)
                    .keyboardType(.asciiCapable)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .privacySensitive()
                Button(status == nil ? "Zugang speichern" : "Zugang ersetzen") {
                    update(.save(origin: origin, token: token))
                }
                .disabled(origin.isEmpty || token.isEmpty)
            } header: {
                Text(status == nil ? "Dienst einrichten" : "Neuer Zugang")
            } footer: {
                Text("Nur die HTTPS-Basisadresse und einen eigenen Geräte-Token mit 32 bis 256 Zeichen eingeben. Verwende niemals einen Anbieter-Schlüssel. Der Zugang bleibt auf diesem iPhone und ist nach dem Speichern ausgeschaltet.")
            }
            if let problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle") }
            }
            if status != nil {
                Section {
                    Button("Zugang löschen", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Zugang von diesem iPhone löschen?", isPresented: $confirmDelete,
                                            titleVisibility: .visible) {
                            Button("Zugang löschen", role: .destructive) { update(.delete) }
                        }
                }
            }
        }
        .disabled(working)
        .navigationTitle(voice ? "OpenAI Live" : "Cloud-Dienst")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { update(.load) }
        .onDisappear { token = "" }
    }

    private func update(_ change: CloudService.Change) {
        guard !working else { return }
        working = true
        problem = nil
        Task {
            defer { working = false }
            do {
                let service = voice ? CloudService.voice : CloudService.shared
                status = try await service.configure(change)
                liveRelay?.setLiveAccess(status?.enabled == true)
                origin = ""
                token = ""
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
