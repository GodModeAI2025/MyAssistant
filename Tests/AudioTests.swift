import AVFAudio
import Foundation
import Testing
@testable import LumiCore

private let resources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")

private let clipNames = Set(Example.allCases.flatMap { LocalDialogue().cues(for: $0).compactMap(\.sound) })
    .union(Companion.allCases.map(\.rawValue))

struct AudioTests {
    let audio = resources.appendingPathComponent("Audio")
    let levels: [String: [Double]]

    init() throws {
        let json = try Data(contentsOf: audio.appendingPathComponent("levels.json"))
        levels = try JSONDecoder().decode([String: [Double]].self, from: json)
    }

    @Test func `Every referenced clip has a file and an envelope`() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: audio.path)
        #expect(Set(files.filter { $0.hasSuffix(".mp3") }) == Set(clipNames.map { $0 + ".mp3" }))
        #expect(Set(levels.keys) == clipNames)
    }

    @Test(arguments: clipNames.sorted())
    func `Audio decodes and mouth movement spans the recording`(name: String) throws {
        let bars = try #require(levels[name])
        #expect(bars.allSatisfy { $0.isFinite && (0...1).contains($0) })
        #expect(bars.contains { $0 > 0.1 })
        let seconds = try decodedDuration(audio.appendingPathComponent(name + ".mp3"))
        // ffmpeg trims MP3 priming and padding, AVFAudio may retain up to
        // three 24 ms packets. The last envelope window may be partial.
        let difference = seconds - Double(bars.count) / 40
        #expect((-0.025...0.072).contains(difference))
    }

    @Test(arguments: Companion.allCases)
    func `Both companions have a complete shake recording`(animal: Companion) throws {
        let sound = resources.appendingPathComponent("Shake/\(animal.rawValue)/shake.mp3")
        let expected = try #require(LocalDialogue().cues(for: .shake).first)
        let duration = try decodedDuration(sound)
        #expect(abs(duration - expected.seconds) < 0.15)
    }

    private func decodedDuration(_ url: URL) throws -> Double {
        let file = try AVAudioFile(forReading: url)
        let length = try #require(AVAudioFrameCount(exactly: file.length))
        try #require(length > 0)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: length))
        try file.read(into: buffer)
        try #require(buffer.frameLength > 0)
        let first = try #require(buffer.floatChannelData?[0])
        let samples = UnsafeBufferPointer(start: first, count: Int(buffer.frameLength))
        #expect(samples.contains { abs($0) > 0.01 })
        return Double(buffer.frameLength) / file.processingFormat.sampleRate
    }
}
