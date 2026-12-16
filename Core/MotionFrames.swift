import Foundation
import ImageIO
import Observation

extension Pose {
    /// Original-action time is followed by 16 returning drawings (32 on iPhone).
    static let exitCount = 16
    /// Each long performance gets at least one original drawing per 30 Hz tick.
    var sampleCount: Int {
        switch self {
        case .read: 81 + Self.exitCount
        case .build: 93 + Self.exitCount
        case .write: 84 + Self.exitCount
        case .think, .count, .joy: 74 + Self.exitCount
        case .shake: 576
        case .idle, .listen, .speak: 0
        }
    }
}

struct MotionTrack: Equatable, Sendable {
    let animal: Companion
    let pose: Pose
    let detailed: Bool

    var count: Int { pose.sampleCount * (detailed ? 2 : 1) }
}

struct MotionSample: Equatable, Sendable {
    static let rate = 30.0
    static let capacity = 5
    #if os(iOS)
    static let phoneDetail = true
    #else
    static let phoneDetail = false
    #endif
    let track: MotionTrack
    let index: Int
    private let tick: Int
    private let lastTick: Int
    let fixed: Bool

    init(animal: Companion, pose: Pose, time: Double, duration: Double, fixed: Bool = false,
         detailed: Bool = Self.phoneDetail) {
        track = MotionTrack(animal: animal, pose: pose, detailed: detailed)
        let count = track.count
        precondition(count > 0)
        self.fixed = fixed
        let rate = Self.rate * (detailed ? 2 : 1)
        let end = pose == .shake ? 19.2 : max(1 / rate, min(duration, 60))
        lastTick = max(1, Int((end * rate - 0.00001).rounded(.up)) - 1)
        let clamped = time.isFinite ? max(0, min(time, end)) : 0
        // Quantise once in display time. Short cues intentionally skip source
        // frames. A missed display update never delays the next gesture.
        tick = min(lastTick, Int((clamped * rate + 0.00001).rounded(.down)))
        index = Self.sourceIndex(tick, count, lastTick)
    }

    private static func sourceIndex(_ tick: Int, _ count: Int, _ lastTick: Int) -> Int {
        (tick * (count - 1) + lastTick / 2) / lastTick
    }

    var window: [Int] {
        if fixed { return [index] }
        let limit = min(lastTick, tick + Self.capacity - 1)
        return (tick...limit).map { Self.sourceIndex($0, track.count, lastTick) }
    }
}

/// LM02, little-endian frame count, count + 1 absolute offsets, independent
/// pictures. Each entry contains an RGB JPEG length, the JPEG and an optional
/// grayscale coverage mask. Only the active track is mapped.
struct MotionClip: Sendable {
    let data: Data
    private let offsets: [Int]

    init?(url: URL, pose: Pose) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        self.init(data: data, pose: pose)
    }

    init?(data: Data, pose: Pose) {
        let count = pose.sampleCount
        let header = 8 + (count + 1) * 4
        guard count > 0, data.startIndex == 0, data.count > header,
              data.prefix(4).elementsEqual("LM02".utf8) else { return nil }
        func word(_ i: Int) -> UInt32 {
            data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: i, as: UInt32.self)) }
        }
        guard word(4) == UInt32(count) else { return nil }
        var offsets = [Int]()
        offsets.reserveCapacity(count + 1)
        for i in 0...count {
            guard let offset = Int(exactly: word(8 + i * 4)), offset <= data.count else { return nil }
            if let previous = offsets.last {
                guard offset - previous >= 12, offset - previous < 512 * 1024 else { return nil }
            } else if offset != header { return nil }
            offsets.append(offset)
        }
        guard offsets.last == data.count else { return nil }
        self.data = data
        self.offsets = offsets
    }

    func image(at index: Int) -> CGImage? {
        guard index >= 0, index < offsets.count - 1 else { return nil }
        let start = offsets[index]
        let end = offsets[index+1]
        let word = data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: start, as: UInt32.self)) }
        guard let length = Int(exactly: word), length > 0, length <= end - start - 4 else { return nil }
        let split = start + 4 + length
        guard let color = jpeg(start + 4..<split) else { return nil }
        if split == end { return color }
        guard let alpha = jpeg(split..<end), alpha.width == color.width, alpha.height == color.height,
              alpha.colorSpace?.model == .monochrome, let masked = color.masking(alpha),
              let context = CGContext(data: nil, width: color.width, height: color.height,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue |
                                        CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.draw(masked, in: CGRect(x: 0, y: 0, width: color.width, height: color.height))
        return context.makeImage()
    }

    private func jpeg(_ range: Range<Int>) -> CGImage? {
        let payload = data.subdata(in: range)
        guard let source = CGImageSourceCreateWithData(payload as CFData, nil) else { return nil }
        return Self.decode(source)
    }

    static func decode(_ source: CGImageSource) -> CGImage? {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }
}

/// The active track is memory-mapped on demand, off the main actor.
actor MotionDecoder {
    private var loaded: (track: MotionTrack, base: MotionClip, extra: MotionClip?)?
    private let root: URL?

    init(root: URL? = Bundle.main.resourceURL?.appendingPathComponent("Motion")) {
        self.root = root
    }

    func image(_ track: MotionTrack, at index: Int) -> CGImage? {
        if loaded?.track != track {
            loaded = nil
            let path = "\(track.animal.rawValue)/\(track.pose.rawValue).lumi"
            guard let root,
                  let clip = MotionClip(url: root.appendingPathComponent(path), pose: track.pose) else {
                #if DEBUG && targetEnvironment(simulator)
                if index < 6 { NSLog("LumiMotion file unavailable %@", path) }
                #endif
                return nil
            }
            let other = root.deletingLastPathComponent().appendingPathComponent("MotionExtra/" + path)
            let extra = track.detailed ? MotionClip(url: other, pose: track.pose) : nil
            loaded = (track, clip, extra)
        }
        guard let loaded, index >= 0, index < track.count else { return nil }
        let enhanced = track.detailed && !index.isMultiple(of: 2)
        let clip = enhanced ? loaded.extra ?? loaded.base : loaded.base
        let image = autoreleasepool { clip.image(at: track.detailed ? index / 2 : index) }
        #if DEBUG && targetEnvironment(simulator)
        if image == nil, index < 6 { NSLog("LumiMotion image decode failed: %d", index) }
        #endif
        return image
    }
}

/// A single fill loop always reads the latest request. A seek or scene change
/// supersedes old work even when a decode has already started.
@MainActor @Observable
final class MotionBuffer {
    private(set) var image: CGImage?
    @ObservationIgnored private var current: MotionSample?
    @ObservationIgnored private var frames = [Int: CGImage]()
    @ObservationIgnored private var wanted = [Int]()
    @ObservationIgnored private var fill: Task<Void, Never>?
    @ObservationIgnored private let decoder: MotionDecoder

    init(decoder: MotionDecoder = MotionDecoder()) { self.decoder = decoder }

    func seek(_ sample: MotionSample) {
        if current == sample { return }
        if current?.track != sample.track {
            frames.removeAll(keepingCapacity: true)
            if current?.track.animal != sample.track.animal { image = nil }
        }
        current = sample
        wanted = sample.window
        // A retiring layer only requests the current frame. Do not evict
        // its already-decoded neighbours and pay to decode them again.
        if sample.fixed {
            let reuse = sample.index..<(sample.index + MotionSample.capacity)
            frames = frames.filter { reuse.contains($0.key) }
        } else {
            frames = frames.filter { wanted.contains($0.key) }
        }
        if let ready = frames[sample.index] { image = ready }
        guard fill == nil, !isBuffered else { return }
        fill = Task(priority: .userInitiated) { [weak self, decoder] in
            while let track = self?.current?.track, let index = self?.next {
                let frame = await decoder.image(track, at: index)
                guard !Task.isCancelled, let self else { return }
                guard current?.track == track, wanted.contains(index) else { continue }
                guard let frame else { break }
                frames[index] = frame
                if current?.index == index { image = frame }
            }
            self?.fill = nil
        }
    }

    var isBuffered: Bool { current != nil && next == nil }
    private var next: Int? { wanted.first { frames[$0] == nil } }

    func stop() {
        fill?.cancel()
        fill = nil
        current = nil
        image = nil
        frames.removeAll()
        wanted.removeAll()
    }
}
