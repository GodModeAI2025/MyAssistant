import Foundation
import ImageIO

/// Run from the repository root. Measures file decoding on this Mac, not
/// display refresh rate or device performance. No app, UI, sound or network.
@main
struct MeasureMotion {
    private struct UnreadableFrame: Error {
        let path: String
        let index: Int
    }

    static func main() throws {
        let poses: [Pose] = [.think, .read, .count, .build, .write, .joy, .shake]
        print("pack,images,median_ms,p95_ms,max_ms,max_bytes_per_image")
        for pack in ["Motion", "MotionExtra"] {
            var samples: [UInt64] = []
            var largest = 0
            for animal in Companion.allCases {
                for pose in poses {
                    let path = "Resources/\(pack)/\(animal.rawValue)/\(pose.rawValue).lumi"
                    guard let clip = MotionClip(url: URL(fileURLWithPath: path), pose: pose) else {
                        throw UnreadableFrame(path: path, index: -1)
                    }
                    for index in 0..<pose.sampleCount {
                        let before = DispatchTime.now().uptimeNanoseconds
                        let size = try autoreleasepool {
                            guard let image = clip.image(at: index) else {
                                throw UnreadableFrame(path: path, index: index)
                            }
                            return image.bytesPerRow * image.height
                        }
                        samples.append(DispatchTime.now().uptimeNanoseconds - before)
                        largest = max(largest, size)
                    }
                }
            }
            samples.sort()
            func ms(_ index: Int) -> String {
                String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), Double(samples[index]) / 1e6)
            }
            let n = samples.count
            print("\(pack),\(n),\(ms(n / 2)),\(ms(n * 95 / 100)),\(ms(n - 1)),\(largest)")
        }
    }
}
