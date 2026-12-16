import AVFoundation
import CoreML
import Foundation

/// iPhone only. All graph work, sample conversion and encoding is isolated
/// from the UI, the microphone tap and the WatchConnectivity delegate.
actor NeuralVoice {
    static let shared = NeuralVoice()
    private var graphs: Graphs?
    private var idle: Task<Void, Never>?

    enum Failure: Error { case unavailable, invalid, length }

    private func ready() throws -> Graphs {
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["LUMI_SILENT"] != "1" else { throw Failure.unavailable }
        #endif
        try Task.checkCancellation()
        idle?.cancel()
        idle = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(75)) } catch { return }
            await self?.purgeIfIdle()
        }
        if let graphs { return graphs }
        guard let root = Bundle.main.resourceURL?.appending(path: "LumiVoice/Data") else { throw Failure.unavailable }
        let loaded = try Graphs(root: root)
        try Task.checkCancellation()
        graphs = loaded
        return loaded
    }

    private func purgeIfIdle() {
        if !Task.isCancelled { purge() }
    }

    func purge() {
        idle?.cancel()
        idle = nil
        graphs = nil
    }

    func prepare() { _ = try? ready() }

    func render(_ request: VoiceRequest, forWatch: Bool) throws -> Data {
        guard request.valid, request.page == 0,
              let text = VoiceText.tagged(request.text, language: request.language) else { throw Failure.invalid }
        let engine = try ready()
        let buffer = try engine.makeBuffer(text, style: request.style, tempo: request.tempo)
        try Task.checkCancellation()
        if !forWatch { return try PCMStream(rate: 24_000).convert(buffer) }
        return try Self.encode(buffer)
    }

    /// Keep a sentence short enough for interactive replies. The protected
    /// temporary file exists only while the system AAC encoder finalizes it.
    private static func encode(_ buffer: AVAudioPCMBuffer) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        try file.write(from: buffer)
        file.close()
        try Task.checkCancellation()
        let data = try Data(contentsOf: url)
        guard !data.isEmpty, data.count <= VoiceRequest.pageLimit * VoiceRequest.pageBytes else { throw Failure.length }
        return data
    }

    private struct Style: Decodable {
        struct Tensor: Decodable {
            let dims: [Int]
            let data: [[[Float]]]

            func array(rows: Int, columns: Int) throws -> MLMultiArray {
                guard dims == [1, rows, columns], data.count == 1, data[0].count == rows,
                      data[0].allSatisfy({ $0.count == columns }) else { throw Failure.invalid }
                return MLMultiArray(MLShapedArray<Float>(scalars: data[0].flatMap { $0 }, shape: dims))
            }
        }
        let style_ttl: Tensor
        let style_dp: Tensor
    }

    private final class Graphs {
        let root: URL
        let duration: MLModel
        let encoder: MLModel
        let vector: MLModel
        let vocoder: MLModel
        let tokens: [Int32]
        var profile: (name: String, dp: MLMultiArray, ttl: MLMultiArray)?

        init(root: URL) throws {
            self.root = root
            let config = MLModelConfiguration()
            config.computeUnits = .cpuAndNeuralEngine
            func model(_ name: String) throws -> MLModel {
                try Task.checkCancellation()
                return try MLModel(contentsOf: root.appending(path: name + ".mlmodelc"), configuration: config)
            }
            duration = try model("DurationPredictor_v2")
            encoder = try model("TextEncoder_v2")
            vector = try model("VectorEstimator_v2")
            vocoder = try model("Vocoder")
            tokens = try JSONDecoder().decode([Int32].self, from: Data(contentsOf: root.appending(path: "unicode_indexer.json")))
            guard tokens.count > 127, tokens[32] >= 0 else { throw Failure.invalid }
        }

        func evaluate(_ graph: MLModel, _ inputs: [String: MLMultiArray], output: String) throws -> MLMultiArray {
            try Task.checkCancellation()
            return try autoreleasepool {
                let provider = try MLDictionaryFeatureProvider(dictionary: inputs)
                let result = try graph.prediction(from: provider)
                guard let array = result.featureValue(for: output)?.multiArrayValue,
                      array.dataType == .float32, array.count > 0 else { throw Failure.invalid }
                return array
            }
        }

        func makeBuffer(_ text: String, style: String, tempo: Int) throws -> AVAudioPCMBuffer {
            guard VoiceProfile.styles.contains(style), text.unicodeScalars.count <= 128 else { throw Failure.invalid }
            if profile?.name != style {
                let url = root.appending(path: "voice_styles/\(style).json")
                let file = try JSONDecoder().decode(Style.self, from: Data(contentsOf: url))
                profile = (style, try file.style_dp.array(rows: 8, columns: 16),
                           try file.style_ttl.array(rows: 50, columns: 256))
            }
            guard let profile else { throw Failure.invalid }
            var ids = [Int32](repeating: 0, count: 128)
            var mask = [Float](repeating: 0, count: 128)
            for (index, scalar) in text.unicodeScalars.enumerated() {
                let cp = Int(scalar.value)
                ids[index] = cp < tokens.count && tokens[cp] >= 0 ? tokens[cp] : tokens[32]
                mask[index] = 1
            }
            func floats(_ values: [Float], _ shape: [Int]) -> MLMultiArray {
                MLMultiArray(MLShapedArray<Float>(scalars: values, shape: shape))
            }
            let input = MLMultiArray(MLShapedArray<Int32>(scalars: ids, shape: [1, 128]))
            let textMask = floats(mask, [1, 1, 128])
            let length = try evaluate(duration, ["text_ids": input, "text_mask": textMask,
                                                 "style_dp": profile.dp], output: "duration")
            let speed = tempo < 0 ? 0.9 : tempo > 0 ? 1.12 : 1.0
            let seconds = length[0].doubleValue / speed
            guard seconds.isFinite, (0.03...28).contains(seconds) else { throw Failure.length }
            let count = Int(seconds * 44_100)
            let embedding = try evaluate(encoder, ["text_ids": input, "text_mask": textMask,
                                                   "style_ttl": profile.ttl], output: "text_emb")

            // Supertonic 3 compresses six 512-sample frames into 144 channels.
            // Core ML requires at least 17 positions even for a single word.
            let valid = (count + 3071) / 3072
            let width = max(17, valid)
            guard width <= 512 else { throw Failure.length }
            let positions = (0..<width).map { $0 < valid ? Float(1) : 0 }
            let latentMask = floats(positions, [1, 1, width])
            var noise = [Float](repeating: 0, count: 144 * width)
            for row in stride(from: 0, to: 144, by: 2) {
                try Task.checkCancellation()
                for column in 0..<valid {
                    let radius = sqrt(-2 * log(1 - Float.random(in: 0..<1)))
                    let angle = Float.random(in: 0..<(2 * .pi))
                    noise[row * width + column] = radius * cos(angle)
                    noise[(row + 1) * width + column] = radius * sin(angle)
                }
            }
            var state = floats(noise, [1, 144, width])
            let steps = 8
            let total = floats([Float(steps)], [1])
            for i in 0..<steps {
                state = try evaluate(vector, [
                    "noisy_latent": state, "latent_mask": latentMask, "style_ttl": profile.ttl,
                    "text_emb": embedding, "text_mask": textMask, "current_step": floats([Float(i)], [1]),
                    "total_step": total
                ], output: "denoised_latent")
            }
            let wave = try evaluate(vocoder, ["latent": state], output: "wav")
            guard wave.count >= count, wave.strides.last?.intValue == 1,
                  let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let dst = buffer.floatChannelData?[0] else { throw Failure.invalid }
            buffer.frameLength = AVAudioFrameCount(count)
            try wave.withUnsafeBufferPointer(ofType: Float.self) { samples in
                guard samples.count >= count else { throw Failure.invalid }
                for i in 0..<count {
                    guard samples[i].isFinite else { throw Failure.invalid }
                    let fade = min(1, Float(min(i, count - i - 1)) / 192)
                    dst[i] = max(-1, min(1, samples[i])) * fade
                }
            }
            return buffer
        }
    }
}
