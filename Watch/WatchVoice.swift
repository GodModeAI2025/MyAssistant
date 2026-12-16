import Foundation
#if os(watchOS)
import AVFoundation
import WatchConnectivity
#endif

/// Replies use the Watch-initiated channel, even if the phone can't initiate
/// a return message. No large app-context or offline transfers.
@MainActor
enum WatchVoice {
    static func render(_ request: VoiceRequest) async throws -> Data {
        guard request.valid, request.page == 0 else { throw Failure.unavailable }
        var result = Data()
        do {
            for number in 0..<VoiceRequest.pageLimit {
                let part = number == 0 ? request : request.next(number)
                let payload = try Wire.pack(part)
                let data = try await DeviceStartup<Data>().run(
                    timeout: .milliseconds(number == 0 ? 3800 : 1600), on: .global(qos: .userInitiated)
                ) { done in
                    let link = WCSession.default
                    guard link.activationState == .activated && link.isReachable else { throw Failure.unavailable }
                    link.sendMessageData(payload) { @Sendable answer in
                        done(.success(answer))
                    } errorHandler: { @Sendable error in
                        done(.failure(error))
                    }
                }
                try Task.checkCancellation()
                let response = try Wire.unpack(VoiceFragment.self, data)
                guard response.matches(part) else { throw Failure.invalid }
                result.append(response.bytes)
                if response.last {
                    let bytes = result
                    let worker = Task.detached(priority: .userInitiated) { try Self.decode(bytes) }
                    return try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
                }
            }
            throw Failure.invalid
        } catch {
            let link = WCSession.default
            if link.activationState == .activated, link.isReachable, let cancel = try? Wire.pack(request.cancel) {
                // Cancellation uses the iPhone's request/reply delegate too.
                // WCSession invokes both blocks off-main, even for an empty receipt.
                link.sendMessageData(cancel, replyHandler: { @Sendable _ in }, errorHandler: { @Sendable _ in })
            }
            throw error
        }
    }

    private enum Failure: Error { case unavailable, invalid }

    #if os(watchOS)
    nonisolated private static func decode(_ encoded: Data) throws -> Data {
        try Task.checkCancellation()
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        try encoded.write(to: url, options: [.atomic, .completeFileProtection])
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        defer { file.close() }
        guard file.processingFormat.channelCount == 1, file.processingFormat.sampleRate == 44_100,
              (1...1_323_000).contains(file.length),
              let block = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 8192) else {
            throw Failure.invalid
        }
        let converter = PCMStream(rate: 24_000)
        var samples = Data()
        while file.framePosition < file.length {
            try Task.checkCancellation()
            try file.read(into: block, frameCount: block.frameCapacity)
            if block.frameLength == 0 { break }
            samples.append(try converter.convert(block))
            guard samples.count <= 1_440_000 else { throw Failure.invalid }
        }
        guard !samples.isEmpty else { throw Failure.invalid }
        return samples
    }
    #endif
}
