import Foundation
import ImageIO
import Testing
@testable import LumiCore

struct CharacterTests {
    private let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Resources")

    @Test(arguments: Companion.allCases)
    func variedWorkAndRest(_ animal: Companion) {
        for action in [Pose.think, .read, .write, .count, .build] {
            var lengths = Set<Double>()
            for variant in 0..<3 {
                let first = WorkingGesture(action, animal: animal, variant: variant, elapsed: 0)
                #expect(first.pose == action)
                lengths.insert(first.duration)
                let moments = (0...450).map {
                    WorkingGesture(action, animal: animal, variant: variant, elapsed: Double($0) / 10)
                }
                #expect(moments.contains { $0.pose == .idle })
                #expect(moments.allSatisfy { $0.time >= 0 && $0.time <= $0.duration && $0.duration > 0 })
                #expect(moments.allSatisfy { [.idle, .read, .think, action].contains($0.pose) })
            }
            #expect(lengths.count == 3)
        }
    }

    @Test func eachCompanionHasItsOwnTiming() {
        let bird = WorkingGesture(.think, animal: .bird, variant: 1, elapsed: 0)
        let squirrel = WorkingGesture(.think, animal: .squirrel, variant: 1, elapsed: 0)
        #expect(squirrel.duration < bird.duration)
        let steady = WorkingGesture(.think, animal: .squirrel, variant: 1, elapsed: 0.4)
        #expect(steady.duration == squirrel.duration)
    }

    @Test(arguments: Companion.allCases)
    func layers(_ animal: Companion) throws {
        let expressions = ["body", "blink", "drowsy", "kind", "left", "right"] + (animal == .squirrel ? ["tail"] : [])
        let mouths = (0..<8).map { "mouth\($0)" }
        let frames = [Pose.joy, .read, .think, .write, .count, .build].flatMap { pose in
            (0..<12).map { pose.rawValue + String($0) }
        }
        let base = folder.appendingPathComponent("Characters/\(animal.rawValue)")
        for name in expressions + mouths + frames {
            let path = base.appendingPathComponent(name + ".png")
            try checkImage(path, width: 352, height: 352)
        }
    }

    @Test(arguments: Companion.allCases)
    func shake(_ animal: Companion) throws {
        let base = folder.appendingPathComponent("Shake/\(animal.rawValue)")
        for index in 0...230 {
            try checkImage(base.appendingPathComponent(String(format: "%03d.jpg", index)), width: 380, height: 463)
        }
    }

    private func checkImage(_ path: URL, width: Int, height: Int) throws {
        let source = try #require(CGImageSourceCreateWithURL(path as CFURL, nil), "Missing image at \(path)")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == width && image.height == height)
    }
}
