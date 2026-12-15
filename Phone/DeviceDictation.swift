import AVFoundation
import Foundation
import Speech

/// On-device recovery for a complete sentence if the streaming recognizer
/// is unavailable or stops early. Nothing is installed during a conversation.
enum DeviceDictation {
    enum Source: Sendable { case utterance(Data), file(URL) }

    static func installed() async -> [String: Locale] {
        let locales = await DictationTranscriber.installedLocales
        var result: [String: Locale] = [:]
        for key in ["de-DE", "en-GB", "es-ES"] {
            guard let match = OfflineLocale.best(for: key, installed: locales.map(\.identifier)) else { continue }
            let locale = Locale(identifier: match)
            let module = DictationTranscriber(locale: locale, preset: .longDictation)
            if await AssetInventory.status(forModules: [module]) == .installed {
                result[key] = locale
            }
        }
        return result
    }

    /// Called only from the user's explicit language download button.
    static func install(_ language: PhoneLanguage) async throws {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.rawValue)),
              locale.language.languageCode == language.language.languageCode else {
            throw RelayFailure("Für \(language.name) ist auf diesem iPhone kein lokales Diktat verfügbar.")
        }
        let modules = [DictationTranscriber(locale: locale, preset: .longDictation)]
        if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) {
            try await request.downloadAndInstall()
        }
        guard await AssetInventory.status(forModules: modules) == .installed else {
            throw RelayFailure("Die Sprache ist noch nicht verfügbar. Bitte prüfe sie später erneut.")
        }
    }

    static func recognize(_ source: Source, locale: Locale) async throws -> RecognitionCandidate? {
        try await withThrowingTaskGroup(of: RecognitionCandidate?.self) { tasks in
            tasks.addTask { try await transcribe(source, locale: locale) }
            tasks.addTask {
                try await Task.sleep(for: .seconds(5))
                throw RelayFailure("Das lokale Diktat dauert zu lange. Bitte versuche einen kürzeren Satz.")
            }
            defer { tasks.cancelAll() }
            guard let value = try await tasks.next() else { throw CancellationError() }
            return value
        }
    }

    private static func transcribe(_ source: Source, locale: Locale) async throws -> RecognitionCandidate? {
        try Task.checkCancellation()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw RelayFailure("Erlaube die Spracherkennung für Lumi auf dem iPhone.")
        }
        let module = DictationTranscriber(locale: locale, preset: .longDictation)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw RelayFailure("Öffne „Lokale Spracherkennung“ in Lumi und lade die fehlende Sprache.")
        }
        let analyzer = SpeechAnalyzer(modules: [module])
        return try await withTaskCancellationHandler {
            async let result = collect(module)
            do {
                try Task.checkCancellation()
                switch source {
                case .utterance(let bytes):
                    let input = try await prepare(bytes, module: module)
                    let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
                    continuation.yield(input)
                    continuation.finish()
                    try await analyzer.start(inputSequence: stream)
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                case .file(let url):
                    let file = try AVAudioFile(forReading: url)
                    try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
                }
                let candidate = try await result
                try Task.checkCancellation()
                return candidate
            } catch {
                await analyzer.cancelAndFinishNow()
                throw error
            }
        } onCancel: { Task { await analyzer.cancelAndFinishNow() } }
    }

    private static func collect(_ module: DictationTranscriber) async throws -> RecognitionCandidate? {
        var parts = [String]()
        for try await result in module.results where result.isFinal {
            try Task.checkCancellation()
            let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { parts.append(text) }
        }
        guard !parts.isEmpty else { return nil }
        let candidate = RecognitionCandidate(parts.joined(separator: " "))
        guard candidate.valid else { throw RelayFailure("Bitte stelle eine kürzere Frage.") }
        return candidate
    }

    // Only the synchronous converter callback reads this one-shot buffer.
    private final class Input: @unchecked Sendable {
        var buffer: AVAudioPCMBuffer?
        init(_ value: AVAudioPCMBuffer) { buffer = value }
    }

    private static func prepare(_ bytes: Data, module: DictationTranscriber) async throws -> AnalyzerInput {
        let error = RelayFailure("Das Mikrofonformat passt nicht zum lokalen Diktat.")
        guard bytes.count.isMultiple(of: 2), (2...832_000).contains(bytes.count),
              let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                         channels: 1, interleaved: true),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(bytes.count / 2)),
              let samples = buffer.int16ChannelData?[0] else { throw error }
        buffer.frameLength = buffer.frameCapacity
        bytes.copyBytes(to: UnsafeMutableRawBufferPointer(start: samples, count: bytes.count))
        guard let target = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module],
                                                                          considering: format) else { throw error }
        if target == format { return AnalyzerInput(buffer: buffer) }
        let capacity = ceil(Double(buffer.frameLength) * target.sampleRate / format.sampleRate) + 256
        guard capacity.isFinite, (1...3_000_000).contains(capacity),
              let converter = AVAudioConverter(from: format, to: target),
              let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(capacity))
        else { throw error }
        let input = Input(buffer)
        var issue: NSError?
        let status = converter.convert(to: output, error: &issue) { @Sendable _, state in
            guard let data = input.buffer else { state.pointee = .endOfStream; return nil }
            input.buffer = nil
            state.pointee = .haveData
            return data
        }
        guard status != .error, issue == nil, output.frameLength > 0 else { throw error }
        return AnalyzerInput(buffer: output)
    }
}
