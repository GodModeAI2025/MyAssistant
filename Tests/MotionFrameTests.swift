import Foundation
import ImageIO
import Testing
@testable import LumiCore

struct MotionFrameTests {
    private let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Resources/Motion")
    private let poses: [Pose] = [.think, .read, .count, .build, .write, .joy, .shake]

    private func url(_ animal: Companion, _ pose: Pose) -> URL {
        folder.appendingPathComponent("\(animal.rawValue)/\(pose.rawValue).lumi")
    }

    @Test(arguments: Companion.allCases)
    func activitiesKeepFeathersAndTailInsideEveryDrawing(_ animal: Companion) throws {
        let parent = folder.deletingLastPathComponent()
        for pack in ["Motion", "MotionExtra"] {
            for pose in poses where pose.hasFrames {
                let path = "\(pack)/\(animal.rawValue)/\(pose.rawValue).lumi"
                let clip = try #require(MotionClip(url: parent.appendingPathComponent(path), pose: pose))
                for index in 0..<pose.sampleCount {
                    try autoreleasepool {
                        let image = try #require(clip.image(at: index))
                        try #require(clearBorder(image), "Cut edge in \(path) frame \(index)")
                    }
                }
            }
        }
    }

    // MotionClip composites to premultiplied BGRA. Allow minor JPEG ringing
    // around the transparent mask, but no visible drawing on the outer row.
    private func clearBorder(_ image: CGImage) -> Bool {
        guard image.bitsPerPixel == 32, let data = image.dataProvider?.data,
              CFDataGetLength(data) >= image.bytesPerRow * image.height,
              let bytes = CFDataGetBytePtr(data) else { return false }
        return withExtendedLifetime(data) {
            let last = (image.height - 1) * image.bytesPerRow
            let right = (image.width - 1) * 4
            for x in stride(from: 3, to: image.width * 4, by: 4) {
                if bytes[x] > 64 || bytes[last + x] > 64 { return false }
            }
            for y in 0..<image.height {
                let i = y * image.bytesPerRow + 3
                if bytes[i] > 64 || bytes[i + right] > 64 { return false }
            }
            return true
        }
    }

    @Test(arguments: Companion.allCases)
    func allDrawingsDecodeAndFitBudget(_ animal: Companion) throws {
        var total = 0
        var bytes = 0
        for pose in poses {
            let clip = try #require(MotionClip(url: url(animal, pose), pose: pose))
            bytes += clip.data.count
            let expectedWidth = pose == .shake ? 380 : 352
            let expectedHeight = pose == .shake ? 463 : 352
            for index in 0..<pose.sampleCount {
                try autoreleasepool {
                    let image = try #require(clip.image(at: index), "\(animal) \(pose) \(index)")
                    #expect(image.width == expectedWidth && image.height == expectedHeight)
                    #expect(image.bytesPerRow * image.height * MotionSample.capacity < 4_000_000)
                }
                total += 1
            }
            #expect(clip.image(at: -1) == nil)
            #expect(clip.image(at: pose.sampleCount) == nil)
        }
        #expect(total == 1152)
        #expect(bytes < 24_500_000)
    }

    @Test(arguments: Companion.allCases)
    func fullRatePhoneUsesActualIntermediateDrawings(_ animal: Companion) async throws {
        let decoder = MotionDecoder(root: folder)
        let extra = folder.deletingLastPathComponent().appendingPathComponent("MotionExtra")
        for pose in poses {
            let path = "\(animal.rawValue)/\(pose.rawValue).lumi"
            let clip = try #require(MotionClip(url: extra.appendingPathComponent(path), pose: pose))
            let base = try #require(MotionClip(url: folder.appendingPathComponent(path), pose: pose))
            #expect(clip.data != base.data)
            let duration = Double(pose.sampleCount) / 30
            for tick in 0..<(pose.sampleCount * 2) {
                let request = MotionSample(animal: animal, pose: pose, time: Double(tick) / 60,
                                           duration: duration, detailed: true)
                #expect(request.index == tick)
                let decoded = await decoder.image(request.track, at: request.index)
                let image = try #require(decoded, "\(animal) \(pose) \(tick)")
                #expect(image.width == (pose == .shake ? 380 : 352))
                #expect(image.height == (pose == .shake ? 463 : 352))
                if tick == 1 {
                    let actual = try #require(image.dataProvider?.data)
                    let expected = try #require(clip.image(at: 0)?.dataProvider?.data)
                    #expect(CFEqual(actual, expected))
                }
            }
        }
    }

    @Test func indexedFilesRejectInvalidHeadersAndOffsets() throws {
        let bytes = try Data(contentsOf: url(.bird, .read))
        #expect(MotionClip(data: bytes, pose: .idle) == nil)
        #expect(MotionClip(data: bytes, pose: .build) == nil)
        #expect(MotionClip(data: bytes.prefix(9), pose: .read) == nil)
        #expect(MotionClip(data: bytes.dropLast(), pose: .read) == nil)
        for offset in [0, 4, 8, 12, 216] {
            var damaged = bytes
            damaged.replaceSubrange(offset..<offset+4, with: [255, 255, 255, 255])
            #expect(MotionClip(data: damaged, pose: .read) == nil)
        }
    }

    @Test func everyThirtyHertzTickSelectsTheNextDrawing() {
        for pose in poses {
            let n = pose.sampleCount
            let duration = Double(n) / 30
            for tick in 0..<n {
                let request = MotionSample(animal: .bird, pose: pose, time: Double(tick) / 30, duration: duration)
                #expect(request.index == tick)
                #expect(request.window == Array(tick..<min(tick + MotionSample.capacity, n)))
            }
            let end = MotionSample(animal: .bird, pose: pose, time: duration + 2, duration: duration)
            #expect(end.window == [n - 1])
        }
    }

    @Test func shortCuesSkipUnusedImagesAndStillFramesNeverPrefetch() {
        for duration in [0.68, 0.88, 1.08, 1.1656, 1.24, 1.56, 1.66, 2.45] {
            let count = Int(ceil(duration * 30))
            let requests = (0..<count).map {
                MotionSample(animal: .squirrel, pose: .write, time: Double($0) / 30, duration: duration)
            }
            let indices = requests.map(\.index)
            #expect(indices.first == 0 && indices.last == Pose.write.sampleCount - 1)
            #expect(Set(indices).count == count)
            #expect(indices == indices.sorted())
            for (i, request) in requests.enumerated() {
                #expect(request.window == Array(indices.dropFirst(i).prefix(5)))
            }
            let still = MotionSample(animal: .bird, pose: .joy, time: duration * 0.28, duration: duration, fixed: true)
            #expect(still.window == [still.index])
        }
    }

    @Test @MainActor func aRetiringDrawingCanUseItsAlreadyDecodedNextFrame() async throws {
        let buffer = MotionBuffer(decoder: MotionDecoder(root: folder))
        let duration = Double(Pose.read.sampleCount) / MotionSample.rate
        func sample(_ index: Int, retiring: Bool) -> MotionSample {
            MotionSample(animal: .bird, pose: .read, time: Double(index) / 30,
                         duration: duration, fixed: retiring)
        }
        buffer.seek(sample(24, retiring: false))
        for _ in 0..<200 where !buffer.isBuffered { try await Task.sleep(for: .milliseconds(5)) }
        try #require(buffer.isBuffered)
        let first = try #require(buffer.image)
        buffer.seek(sample(24, retiring: true))
        buffer.seek(sample(25, retiring: true))
        // Synchronous hit. Starting another decode here competes with the next
        // gesture even though this image was already prepared during playback.
        #expect(buffer.image !== first && buffer.isBuffered)
        buffer.seek(sample(21, retiring: true))
        #expect(!buffer.isBuffered)
        buffer.stop()
    }

    @Test @MainActor func interruptedPlaybackDropsStaleFrames() async throws {
        let buffer = MotionBuffer(decoder: MotionDecoder(root: folder))
        let first = MotionSample(animal: .bird, pose: .read, time: 0.04, duration: 2.7)
        let second = MotionSample(animal: .squirrel, pose: .shake, time: 9.2, duration: 19.2)
        buffer.seek(first)
        await Task.yield()
        buffer.seek(second)
        for _ in 0..<200 where buffer.image == nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(buffer.image?.width == 380)
        #expect(buffer.image?.height == 463)
        buffer.stop()
        #expect(buffer.image == nil)
        buffer.seek(first)
        for _ in 0..<200 where buffer.image == nil { try await Task.sleep(for: .milliseconds(5)) }
        #expect(buffer.image?.width == 352)
        buffer.stop()
        await Task.yield()
        #expect(buffer.image == nil)
    }
}
