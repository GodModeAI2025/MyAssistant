import Foundation
#if arch(arm64)
import NobodyWho
#endif
#if os(watchOS)
import os
#endif

extension AnswerDevice {
    var name: String {
        switch self {
        case .watch: "Apple Watch"
        case .automatic: "Automatisch"
        case .phone: "iPhone"
        }
    }
    var icon: String {
        switch self {
        case .watch: "applewatch"
        case .automatic: "arrow.triangle.2.circlepath"
        case .phone: "iphone"
        }
    }
    var detail: String {
        switch self {
        case .watch: WatchWeights.modelTitle
        case .automatic: "iPhone, sonst Watch"
        case .phone: "Apple Intelligence"
        }
    }
}

enum WatchWeights {
    #if arch(arm64)
    static let supported = true
    #else
    static let supported = false
    #endif
    static let modelTitle = supported ? "LFM2.5" : "Lokale Befehle"
    static let route = supported ? "Watch · LFM2.5" : "Watch · Befehle"
    static var file: URL? {
        let package = ModelPackage.current
        #if os(watchOS)
        return supported ? package.installed(in: package.folder) : nil
        #else
        return package.bundled
        #endif
    }
}

/// Full message lists ensure an interrupted generation never enters the next prompt.
actor WatchModel {
    enum Event: Sendable { case loading, generating, partial(String) }
    typealias Report = @MainActor @Sendable (Event) -> Void
    #if arch(arm64)
    private var chat: RustChat?
    private var loading: Task<RustChat, Error>?
    private var loadID: UUID?
    private var activeID: UUID?
    private var releaseTask: Task<Void, Never>?

    func release() {
        releaseTask?.cancel()
        releaseTask = nil
        activeID = nil
        chat?.stopGeneration()
        chat = nil
        loading?.cancel()
        loading = nil
        loadID = nil
    }

    /// Begin mapping only when a live user actually starts a turn. A later
    /// answer joins this load. Normal error reporting remains in answer().
    func prepareForSpeech() async {
        guard activeID == nil, chat == nil, loading == nil, !Task.isCancelled,
              ProcessInfo.processInfo.thermalState == .nominal else { return }
        _ = try? await acquire()
        if activeID == nil, chat != nil { retireAfterIdle() }
    }

    private func retireAfterIdle() {
        releaseTask?.cancel()
        releaseTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(35)) } catch { return }
            await self?.releaseIfIdle()
        }
    }

    private func releaseIfIdle() {
        guard !Task.isCancelled, activeID == nil else { return }
        release()
    }

    private func acquire() async throws -> RustChat {
        if let chat { return chat }
        #if os(watchOS) && !targetEnvironment(simulator)
        let available = os_proc_available_memory()
        if available > 0 && available < 64 * 1024 * 1024 {
            throw RelayFailure("Zu wenig Speicher auf der Uhr. Bitte später versuchen oder das iPhone wählen.")
        }
        #endif
        guard let path = WatchWeights.file?.path else {
            throw RelayFailure("Für freie Fragen fehlt noch das Watch-Modell.")
        }
        if loading == nil {
            loadID = UUID()
            loading = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                let model = try await NobodyWho.loadModel(modelPath: path, useGpu: false,
                    projectionModelPath: nil, draftModelPath: nil, onDownloadProgress: nil)
                try Task.checkCancellation()
                let system = "Du bist Lumi. Antworte in einem kurzen Satz auf Deutsch."
                let sampler = SamplerBuilder()
                    .penalties(penaltyLastN: 64, penaltyRepeat: 1.07, penaltyFreq: 0.04, penaltyPresent: 0.01)
                    .topK(topK: 50).temperature(temperature: 0.1).dist()
                return try RustChat(model: model, systemPrompt: system, contextSize: 512,
                    templateVariables: nil, tools: nil, sampler: sampler,
                    mtp: nil, threadCount: 2, contextShift: nil)
            }
        }
        guard let task = loading, let id = loadID else { throw CancellationError() }
        defer { if id == loadID { loading = nil } }
        let loaded = try await task.value
        guard id == loadID else { throw CancellationError() }
        chat = loaded
        return loaded
    }

    private func abort(_ id: UUID) {
        guard activeID == id else { return }
        activeID = nil
        chat?.stopGeneration()
        retireAfterIdle()
    }

    private func check(_ id: UUID) throws {
        try Task.checkCancellation()
        guard activeID == id else { throw CancellationError() }
    }

    func answer(_ text: String, history: [RelayMessage], report: @escaping Report) async throws -> String {
        try Task.checkCancellation()
        guard ProcessInfo.processInfo.thermalState != .critical else {
            release()
            throw RelayFailure("Die Uhr ist zu warm. Warte kurz oder wähle das iPhone.")
        }
        releaseTask?.cancel()
        if activeID != nil { chat?.stopGeneration() }
        let id = UUID()
        activeID = id
        defer {
            if activeID == id {
                activeID = nil
                retireAfterIdle()
            }
        }
        do {
            return try await withTaskCancellationHandler {
                if chat == nil { await report(.loading) }
                let session = try await acquire()
                try check(id)
                await report(.generating)
                let inputTokens = try await session.tokenize(message: text).count
                guard inputTokens <= 300 else {
                    throw RelayFailure("Bitte kürze die Frage oder wähle das iPhone für längere Texte.")
                }
                var messages: [NobodyWho.Message] = []
                // Reserve room for the system prompt, the chat template and the response.
                var budget = 336 - inputTokens
                var tail = history.suffix(4)
                while tail.count >= 2 {
                    let response = tail.removeLast()
                    let prompt = tail.removeLast()
                    guard prompt.user, !response.user else { break }
                    let needed = try await session.tokenize(message: prompt.text + "\n" + response.text).count + 24
                    guard needed <= budget else { break }
                    budget -= needed
                    messages.insert(contentsOf: [.user(content: .text(text: prompt.text)),
                        .assistant(content: .text(text: response.text), toolCalls: nil)], at: 0)
                }
                messages.append(.user(content: .text(text: text)))
                try check(id)
                let stream = try await session.complete(messages: messages, options: NobodyWho.Options())
                return try await read(stream, question: text, session: session, id: id, report: report)
            } onCancel: {
                Task { await self.abort(id) }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as RelayFailure {
            throw failure
        } catch {
            try check(id)
            let loadingFailed = chat == nil
            chat = nil
            throw RelayFailure(loadingFailed ? "Das Watch-Modell konnte nicht geladen werden. Versuche es erneut oder wähle das iPhone." : "Die Watch konnte nicht antworten. Bitte versuche eine kürzere Frage.")
        }
    }

    private func read(_ stream: RustTokenStream, question: String, session: RustChat, id: UUID, report: Report) async throws -> String {
        var reply = ReplyText(question: question)
        var lastUpdate = ContinuousClock.now
        var sent = false
        var complete = false
        defer { if !complete && activeID == id { session.stopGeneration() } }
        for _ in 0..<72 {
            try check(id)
            let token = try await stream.nextToken()
            try check(id)
            complete = token == nil
            switch reply.receive(token ?? "", final: complete) {
            case .unusable:
                throw RelayFailure("Die Antwort war unklar. Frag bitte anders oder wähle das iPhone.")
            case .sentence(let value):
                return value
            case .partial(let visible):
                if !visible.isEmpty && (!sent || lastUpdate.duration(to: .now) >= .milliseconds(130)) {
                    await report(.partial(visible))
                    sent = true
                    lastUpdate = .now
                }
            }
        }
        try check(id)
        if case .sentence(let value) = reply.receive("", final: true),
           let last = value.last, ".!?…".contains(last) { return value }
        throw RelayFailure("Die Antwort wurde zu lang. Frag bitte kürzer oder wähle das iPhone.")
    }
    #else
    func release() {}
    func prepareForSpeech() async {}

    func answer(_ text: String, history: [RelayMessage], report: @escaping Report) async throws -> String {
        try Task.checkCancellation()
        throw RelayFailure("Auf dieser Watch funktionieren lokale Befehle. Wähle für freie Fragen das iPhone.")
    }
    #endif
}
