import Foundation

/// Only created by an explicit "Mit OpenAI starten" on the watch. Both
/// directions have a single reader, so input, cancellation and truncation
/// cannot overtake one another on the WebSocket.
@MainActor
final class RealtimeConnection {
    private let channel: LiveChannel
    private let fail: @MainActor (String) -> Void
    private let animal: String
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var reader: Task<Void, Never>?
    private var sender: Task<Void, Never>?
    private var outbound: AsyncStream<String>.Continuation?
    private var active: LiveResponse?
    private var interrupted: [UUID: LiveResponse] = [:]
    private var captions = LiveCaptions()
    private var ready = false
    private var closed = false

    init(animal: String, channel: LiveChannel, fail: @escaping @MainActor (String) -> Void) {
        self.channel = channel
        self.animal = animal
        self.fail = fail
    }

    func connect() {
        reader = Task { [weak self] in
            do {
                let key = try await CloudService.voice.liveAccess()
                try Task.checkCancellation()
                guard let socket = self?.open(key) else { return }
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    try Task.checkCancellation()
                    guard let self, !self.closed else { return }
                    let data: Data
                    switch message {
                    case .string(let value): data = Data(value.utf8)
                    case .data(let value): data = value
                    @unknown default: throw RelayFailure("Unbekannte OpenAI-Antwort.")
                    }
                    try self.receive(JSONDecoder().decode(RealtimeEvents.Server.self, from: data))
                }
            } catch is CancellationError {
            } catch let problem as RelayFailure {
                self?.failed(problem.message)
            } catch {
                self?.failed("OpenAI Live ist nicht erreichbar. Prüfe Internet und Zugang auf dem iPhone.")
            }
        }
    }

    private func open(_ secret: String) -> URLSessionWebSocketTask? {
        guard !closed, let url = URL(string: "wss://api.openai.com/v1/realtime?model=" + RealtimeEvents.model) else { return nil }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        self.session = session
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        let socket = session.webSocketTask(with: request)
        socket.maximumMessageSize = 1_048_576
        self.socket = socket
        let (stream, continuation) = AsyncStream<String>.makeStream(bufferingPolicy: .bufferingOldest(24))
        outbound = continuation
        socket.resume()
        sender = Task { [weak self] in
            do {
                for await message in stream {
                    try Task.checkCancellation()
                    try await socket.send(.string(message))
                }
            } catch {
                self?.failed("Die Verbindung zu OpenAI wurde unterbrochen.")
            }
        }
        return socket
    }

    private func enqueue(_ string: String) throws {
        guard !closed, let outbound, case .enqueued = outbound.yield(string) else {
            throw RelayFailure("Die Internetverbindung ist für Live gerade zu langsam.")
        }
    }

    func accept(_ packet: LivePacket) throws {
        guard ready, !closed else { throw RelayFailure("Die Live-Verbindung ist noch nicht bereit.") }
        switch packet.event {
        case .input:
            guard let data = packet.payload else { return }
            try enqueue(RealtimeEvents.encoded(["type": "input_audio_buffer.append", "audio": data.base64EncodedString()]))
        case .discard:
            try enqueue(RealtimeEvents.encoded(["type": "input_audio_buffer.clear"]))
        case .interrupt:
            if let id = packet.turn, let response = interrupted.removeValue(forKey: id) {
                try cut(response, milliseconds: packet.milliseconds, autoCancelled: true)
            } else if let response = active, packet.turn == response.turn {
                active = nil
                try cut(response, milliseconds: packet.milliseconds, autoCancelled: false)
            }
        case .played:
            if packet.turn == active?.turn { active = nil }
            if let id = packet.turn { interrupted[id] = nil }
        default: break
        }
    }

    private func cut(_ response: LiveResponse, milliseconds: Int, autoCancelled: Bool) throws {
        for event in try RealtimeEvents.interruption(response, milliseconds: milliseconds, autoCancelled: autoCancelled) {
            try enqueue(event)
        }
    }

    private func receive(_ event: RealtimeEvents.Server) throws {
        switch event.type {
        case "session.created":
            try enqueue(RealtimeEvents.configure(animal: animal))
        case "session.updated" where !ready:
            ready = true
            channel.post(.ready)
        case "input_audio_buffer.speech_started":
            let previous = active
            if let previous {
                guard interrupted.count < 4 else { throw RelayFailure("Antworten konnten nicht unterbrochen werden.") }
                interrupted[previous.turn] = previous
                active = nil
            }
            channel.post(.onset, turn: previous?.turn)
        case "input_audio_buffer.speech_stopped":
            channel.post(.waiting)
        case "response.created":
            guard let response = event.response else { throw RelayFailure("Antwort ohne Kennung.") }
            if let previous = active {
                guard interrupted.count < 4 else { throw RelayFailure("Bitte starte OpenAI Live erneut.") }
                interrupted[previous.turn] = previous
                channel.post(.onset, turn: previous.turn)
            }
            let next = LiveResponse(id: response.id)
            active = next
            captions = LiveCaptions()
            channel.post(.response, turn: next.turn)
        case "response.output_audio_transcript.delta", "response.output_audio_transcript.done":
            guard let response = active, response.id == event.response_id, !response.complete else { return }
            if let text = captions.update(delta: event.delta, transcript: event.transcript,
                                          final: event.type.hasSuffix(".done")) {
                channel.post(.caption, turn: response.turn, text: text)
            }
        case "response.output_audio.delta":
            guard var response = active, response.id == event.response_id, !response.complete else { return }
            guard let item = event.item_id, let part = event.content_index,
                  let encoded = event.delta, let data = Data(base64Encoded: encoded),
                  data.count.isMultiple(of: 2), !data.isEmpty,
                  response.noteOutput(item: item, index: part, frames: data.count / 2) else {
                throw RelayFailure("Die Antwort war unvollständig. Bitte starte erneut.")
            }
            active = response
            // Split unusually large deltas without changing sample boundaries.
            for start in stride(from: 0, to: data.count, by: 12_000) {
                guard !closed else { return }
                channel.post(.output, turn: response.turn,
                             payload: data.subdata(in: start..<min(start + 12_000, data.count)))
            }
        case "response.done":
            guard let result = event.response, var response = active, response.id == result.id else { return }
            if result.status == "failed" { throw RelayFailure("OpenAI konnte gerade nicht antworten.") }
            if let text = captions.update(final: true) {
                channel.post(.caption, turn: response.turn, text: text)
            }
            response.complete = true
            active = response
            channel.post(.finished, turn: response.turn)
        case "error":
            if event.error?.code == "response_cancel_not_active" { return }
            throw RelayFailure("OpenAI hat die Anfrage abgelehnt. Bitte prüfe API-Zugang und Kontingent.")
        default: break
        }
    }

    private func failed(_ message: String) {
        guard !closed else { return }
        close()
        fail(message)
    }

    func close() {
        guard !closed else { return }
        closed = true
        outbound?.finish()
        sender?.cancel()
        reader?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        session?.invalidateAndCancel()
        socket = nil
        session = nil
        outbound = nil
        sender = nil
        reader = nil
        active = nil
        interrupted.removeAll()
        captions = LiveCaptions()
    }

    isolated deinit { close() }
}
