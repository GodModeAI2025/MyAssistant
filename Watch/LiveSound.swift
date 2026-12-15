import AVFoundation
import Foundation
import Synchronization

#if os(iOS)
private typealias LiveAudioSession = PhoneTurnAudio
#else
private typealias LiveAudioSession = WatchTurnAudio
#endif

/// Read from the input tap without taking a lock. Odd generations are muted.
/// A fast mute/unmute must not release any already queued fragment.
private final class CaptureState: Sendable {
    private let epoch = Atomic<UInt>(0)

    var generation: UInt? {
        let value = epoch.load(ordering: .acquiring)
        return value.isMultiple(of: 2) ? value : nil
    }

    @MainActor func setMuted(_ muted: Bool) {
        let value = epoch.load(ordering: .relaxed)
        if value.isMultiple(of: 2) == muted {
            epoch.store(value &+ 1, ordering: .releasing)
        }
    }
}

private struct CaptureBlock: Sendable {
    let generation: UInt
    let buffer: OwnedBuffer
}

/// A callback may reuse its storage immediately after returning. Only an owned
/// copy crosses the executor boundary. The receiver is the sole reader.
private struct OwnedBuffer: @unchecked Sendable {
    let value: AVAudioPCMBuffer

    @available(iOS 27, watchOS 27, *)
    init(_ input: AVReadOnlyAudioPCMBuffer) {
        value = AVAudioPCMBuffer(copying: input)
    }

    init?(copying input: AVAudioPCMBuffer) {
        guard input.frameLength > 0 else { return nil }
        if #available(iOS 27, watchOS 27, *) {
            value = AVAudioPCMBuffer(copying: input)
            return
        }
        guard let copy = AVAudioPCMBuffer(pcmFormat: input.format, frameCapacity: input.frameLength) else { return nil }
        copy.frameLength = input.frameLength
        let source = UnsafeMutableAudioBufferListPointer(input.mutableAudioBufferList)
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        guard source.count == target.count else { return nil }
        for i in source.indices {
            guard let from = source[i].mData, let to = target[i].mData,
                  source[i].mDataByteSize <= target[i].mDataByteSize else { return nil }
            to.copyMemory(from: from, byteCount: Int(source[i].mDataByteSize))
        }
        value = copy
    }
}

private enum LiveSoundError: LocalizedError {
    case preparation, conversion, lag, noVoice, empty

    var errorDescription: String? {
        switch self {
        case .preparation: "Live kann das Mikrofon nicht öffnen. Prüfe die Audioverbindung."
        case .conversion: "Dieses Tonformat ist für Live gerade nicht verfügbar."
        case .lag: "Die Verarbeitung kommt nicht hinterher. Bitte starte erneut."
        case .noVoice: "Keine passende Stimme. Wähle eine andere Stimme in Lumi."
        case .empty: "Die Systemstimme hat keine Antwort geliefert."
        }
    }
}

/// One converter per stream, rather than resetting the resampler at packet
/// boundaries. The AVAudioConverter input block only runs during convert().
private final class PCMStream {
    private let rate: Double
    private var converter: AVAudioConverter?

    init(rate: Double) { self.rate = rate }

    private final class Input: @unchecked Sendable {
        let buffer: AVAudioPCMBuffer
        var consumed = false
        init(_ value: AVAudioPCMBuffer) { buffer = value }
    }

    func convert(_ buffer: AVAudioPCMBuffer) throws -> Data {
        guard buffer.format.sampleRate > 0, buffer.frameLength > 0 else { return Data() }
        if converter?.inputFormat != buffer.format {
            guard let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: rate,
                                             channels: 1, interleaved: true) else { throw LiveSoundError.conversion }
            converter = AVAudioConverter(from: buffer.format, to: target)
            converter?.primeMethod = .none
        }
        let count = ceil(Double(buffer.frameLength) * rate / buffer.format.sampleRate) + 128
        guard count.isFinite, (1...1_500_000).contains(count), let converter,
              let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: AVAudioFrameCount(count))
        else { throw LiveSoundError.conversion }
        let input = Input(buffer)
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { @Sendable _, state in
            if input.consumed {
                state.pointee = .noDataNow
                return nil
            }
            input.consumed = true
            state.pointee = .haveData
            return input.buffer
        }
        guard status != .error, error == nil, let samples = out.int16ChannelData?[0] else {
            throw LiveSoundError.conversion
        }
        return Data(bytes: samples, count: Int(out.frameLength) * 2)
    }
}

/// One audio graph for mic, echo reference and assistant playback. Retains the
/// route between turns and never plays the mic back through the mixer.
@MainActor
final class LiveSound {
    private let audio = LiveAudioSession()
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var input: Task<Void, Never>?
    private var source: AsyncThrowingStream<CaptureBlock, Error>.Continuation?
    private var capture: CaptureState?
    private var synthesizer: AVSpeechSynthesizer?
    private var speech: Task<Void, Never>?
    private var speechSource: AsyncThrowingStream<OwnedBuffer, Error>.Continuation?
    private var outputID = UUID()
    private var runningID = UUID()
    private var installed = false
    private var queued = 0
    private var scheduled = 0
    private var completed = 0
    private var playbackBase = 0
    private var ending: (@MainActor () -> Void)?
    private var bins: [Float] = []
    private var failure: (@MainActor (String) -> Void)?
    private var binFrames = 0
    private var binPower: Float = 0
    private(set) var hasEchoControl = false
    private(set) var outputPlaying = false
    private var engineChange: NSObjectProtocol?
    private var changeCheck: Task<Void, Never>?

    private static let rate = 24_000
    private static let binSize = 960

    func muteInput(_ muted: Bool) {
        capture?.setMuted(muted)
        if hasEchoControl { engine?.inputNode.isVoiceProcessingInputMuted = muted }
    }

    func start(
        rate: Int, voiceProcessing: Bool, onFrame: @escaping @MainActor (Data, Double) -> Void,
        configurationChanged: @escaping @MainActor () -> Void,
        onFailure: @escaping @MainActor (String) -> Void
    ) async throws {
        stop()
        failure = onFailure
        let instance = runningID
        let interrupted: @MainActor @Sendable (LiveAudioSession.Stop) -> Void = { [weak self] reason in
            guard let self, self.runningID == instance else { return }
            self.failure?(reason.message)
        }
        if voiceProcessing {
            do {
                try await audio.begin(.playAndRecord, mode: .voiceChat, interrupted: interrupted)
                guard instance == runningID, !Task.isCancelled else { throw CancellationError() }
                let graph = AVAudioEngine()
                try graph.inputNode.setVoiceProcessingEnabled(true)
                try run(graph, rate: rate, instance: instance, onFrame: onFrame, changed: configurationChanged)
                return
            } catch {
                guard instance == runningID, !Task.isCancelled, !(error is CancellationError) else {
                    throw CancellationError()
                }
                clearGraph()
                audio.end()
            }
        }
        // Some routes have no voice processing unit. Gate input during playback.
        try await audio.begin(.playAndRecord, interrupted: interrupted)
        guard instance == runningID, !Task.isCancelled else { throw CancellationError() }
        try run(AVAudioEngine(), rate: rate, instance: instance, onFrame: onFrame, changed: configurationChanged)
    }

    private func run(_ graph: AVAudioEngine, rate: Int, instance: UUID,
                     onFrame: @escaping @MainActor (Data, Double) -> Void,
                     changed: @escaping @MainActor () -> Void) throws {
        engine = graph
        let mic = graph.inputNode
        let format = mic.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0,
              graph.outputNode.outputFormat(forBus: 0).channelCount > 0,
              let playback = AVAudioFormat(standardFormatWithSampleRate: Double(Self.rate), channels: 1) else {
            throw LiveSoundError.preparation
        }
        let player = AVAudioPlayerNode()
        self.player = player
        graph.attach(player)
        graph.connect(player, to: graph.mainMixerNode, format: playback)
        let state = CaptureState()
        capture = state
        let (stream, continuation) = AsyncThrowingStream<CaptureBlock, Error>.makeStream(
            bufferingPolicy: .bufferingOldest(10))
        source = continuation
        let size = AVAudioFrameCount(max(256, format.sampleRate * 0.04))
        if #available(iOS 27, watchOS 27, *) {
            try mic.installAudioTap(onBus: 0, bufferSize: size, format: nil) { @Sendable readOnly, _ in
                guard let token = state.generation, readOnly.frameLength > 0 else { return }
                let part = CaptureBlock(generation: token, buffer: OwnedBuffer(readOnly))
                if case .dropped = continuation.yield(part) {
                    continuation.finish(throwing: LiveSoundError.lag)
                }
            }
        } else {
            mic.installTap(onBus: 0, bufferSize: size, format: nil) { @Sendable buffer, _ in
                guard let token = state.generation, let owned = OwnedBuffer(copying: buffer) else { return }
                if case .dropped = continuation.yield(CaptureBlock(generation: token, buffer: owned)) {
                    continuation.finish(throwing: LiveSoundError.lag)
                }
            }
        }
        installed = true
        graph.prepare()
        try graph.start()
        hasEchoControl = mic.isVoiceProcessingEnabled
        engineChange = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: graph, queue: nil
        ) { @Sendable [weak self] _ in
            Task { @MainActor in
                guard let self, self.runningID == instance else { return }
                // A configuration notification can arrive after the initial
                // route has already settled. Check the actual running graph.
                self.changeCheck?.cancel()
                self.changeCheck = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
                    guard let self, self.runningID == instance, self.engine?.isRunning == false else { return }
                    changed()
                }
            }
        }
        input = Task { [weak self] in
            var conversion = PCMStream(rate: Double(rate))
            var generation: UInt = 0
            let bytesPerSlice = rate * 2 / 25
            var buffer = Data()
            do {
                for try await part in stream {
                    guard !Task.isCancelled, self?.runningID == instance else { return }
                    guard state.generation == part.generation else { continue }
                    if generation != part.generation {
                        // This callback can still straddle the unmute boundary.
                        generation = part.generation
                        conversion = PCMStream(rate: Double(rate))
                        buffer = Data()
                        continue
                    }
                    buffer.append(try conversion.convert(part.buffer.value))
                    while buffer.count >= bytesPerSlice {
                        guard !Task.isCancelled, self?.runningID == instance else { return }
                        let packet = Data(buffer.prefix(bytesPerSlice))
                        buffer.removeFirst(bytesPerSlice)
                        let power = packet.withUnsafeBytes { bytes in
                            var sum: Double = 0
                            for offset in stride(from: 0, to: bytes.count, by: 2) {
                                let value = Double(bytes.loadUnaligned(fromByteOffset: offset, as: Int16.self)) / 32768
                                sum += value * value
                            }
                            return 10 * log10(max(1e-10, sum * 2 / Double(bytes.count)))
                        }
                        onFrame(packet, power)
                    }
                }
            } catch {
                if self?.runningID == instance, !Task.isCancelled { self?.failure?(error.localizedDescription) }
            }
        }
    }

    /// Synthesize into the same player used for speech-to-speech. This gives
    /// the device echo cancellation a reference for the spoken reply.
    func synthesize(_ text: String, language: String, first: @escaping @MainActor () -> Void,
                    rendered: @escaping @MainActor () -> Void) {
        guard let voice = SpeechVoices.voice(for: language) else {
            failure?(LiveSoundError.noVoice.localizedDescription)
            return
        }
        let id = outputID
        let phrase = AVSpeechUtterance(string: text)
        phrase.voice = voice
        let tempo = UserDefaults.standard.integer(forKey: "speech.tempo")
        phrase.rate = AVSpeechUtteranceDefaultSpeechRate * (tempo == -1 ? 0.88 : tempo == 1 ? 1.10 : 1)
        let (stream, continuation) = AsyncThrowingStream<OwnedBuffer, Error>.makeStream(
            bufferingPolicy: .bufferingOldest(256))
        let synth = AVSpeechSynthesizer()
        synthesizer = synth
        speechSource = continuation
        speech = Task { [weak self] in
            let converter = PCMStream(rate: Double(Self.rate))
            var received = false
            do {
                for try await part in stream {
                    guard !Task.isCancelled, let self, self.outputID == id else { return }
                    let data = try converter.convert(part.value)
                    guard !data.isEmpty else { continue }
                    try self.play(data)
                    if !received { received = true; first() }
                }
                guard !Task.isCancelled, let self, self.outputID == id else { return }
                guard received else { throw LiveSoundError.empty }
                self.synthesizer = nil
                self.speechSource = nil
                self.speech = nil
                rendered()
            } catch {
                if self?.outputID == id, !Task.isCancelled { self?.failure?(error.localizedDescription) }
            }
        }
        synth.write(phrase) { @Sendable buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else {
                continuation.finish(throwing: LiveSoundError.conversion)
                return
            }
            if pcm.frameLength <= 1 { continuation.finish(); return }
            guard let copy = OwnedBuffer(copying: pcm) else {
                continuation.finish(throwing: LiveSoundError.conversion)
                return
            }
            if case .dropped = continuation.yield(copy) { continuation.finish(throwing: LiveSoundError.lag) }
        }
    }

    func play(_ bytes: Data) throws {
        let frames = bytes.count / 2
        guard frames > 0, bytes.count.isMultiple(of: 2), frames <= Self.rate * 60 - scheduled,
              let player, engine?.isRunning == true,
              let format = AVAudioFormat(standardFormatWithSampleRate: Double(Self.rate), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let samples = buffer.floatChannelData?[0] else { throw LiveSoundError.conversion }
        buffer.frameLength = AVAudioFrameCount(frames)
        bytes.withUnsafeBytes { raw in
            for i in 0..<frames {
                let sample = Float(raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) / 32768
                samples[i] = sample
                binPower += sample * sample
                binFrames += 1
                if binFrames == Self.binSize {
                    bins.append(min(1, sqrt(binPower / Float(binFrames)) * 7))
                    binPower = 0
                    binFrames = 0
                }
            }
        }
        if queued == 0 && player.isPlaying {
            // Restart the player clock after a gap between phrases. Idle time
            // must not advance the mouth or the provider's interruption point.
            player.stop()
            playbackBase = completed
        }
        scheduled += frames
        queued += 1
        let id = outputID
        let through = scheduled
        let played: @Sendable () -> Void = { [weak self] in
            Task { @MainActor in
                guard let self, self.outputID == id else { return }
                self.completed = max(self.completed, through)
                self.queued -= 1
                self.checkEnd()
            }
        }
        if #available(iOS 27, watchOS 27, *) {
            player.scheduleBuffer(buffer, atTime: nil, completionCallbackType: .dataPlayedBack, completionHandler: played)
        } else {
            player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { @Sendable _ in played() }
        }
        if !player.isPlaying { player.play() }
        outputPlaying = true
    }

    private var playedFrames: Int {
        guard outputPlaying, let player, let now = player.lastRenderTime,
              let position = player.playerTime(forNodeTime: now) else { return completed }
        let delay = Int(player.outputPresentationLatency * Double(Self.rate))
        return min(scheduled, max(completed, playbackBase + Int(clamping: position.sampleTime) - delay))
    }

    var milliseconds: Int { playedFrames / 24 }

    var amplitude: Double {
        guard outputPlaying else { return 0 }
        let bin = playedFrames / Self.binSize
        return bins.indices.contains(bin) ? Double(bins[bin]) : 0
    }

    func whenDrained(_ done: @escaping @MainActor () -> Void) {
        ending = done
        checkEnd()
    }

    private func checkEnd() {
        guard queued == 0, let done = ending else { return }
        cancelOutput()
        done()
    }

    func cancelOutput() {
        outputID = UUID()
        speech?.cancel()
        speech = nil
        speechSource?.finish()
        speechSource = nil
        synthesizer?.stopSpeaking(at: .immediate)
        synthesizer = nil
        ending = nil
        player?.stop()
        queued = 0
        outputPlaying = false
        scheduled = 0
        completed = 0
        playbackBase = 0
        bins.removeAll(keepingCapacity: true)
        binPower = 0
        binFrames = 0
    }

    private func clearGraph() {
        if let engineChange { NotificationCenter.default.removeObserver(engineChange) }
        engineChange = nil
        changeCheck?.cancel()
        changeCheck = nil
        input?.cancel()
        input = nil
        capture?.setMuted(true)
        capture = nil
        source?.finish()
        source = nil
        if installed { engine?.inputNode.removeTap(onBus: 0) }
        installed = false
        cancelOutput()
        engine?.stop()
        engine = nil
        player = nil
        hasEchoControl = false
    }

    func stop() {
        runningID = UUID()
        failure = nil
        clearGraph()
        audio.end()
    }

    isolated deinit { stop() }
}
