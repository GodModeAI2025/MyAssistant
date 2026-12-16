import CoreGraphics
import Foundation
import ImageIO

/// Export only the original local drawings used by the app. A sheet has
/// ten columns and is decoded once per action by the static web preview.
@main
struct ExportMotion {
    enum Failure: Error { case directory, image, encode }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw Failure.directory }
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        for animal in Companion.allCases {
            for act in Act.allCases where act.pose.hasFrames {
                try autoreleasepool {
                    let pose = act.pose
                    let base = "Resources/Motion/\(animal.rawValue)/\(pose.rawValue).lumi"
                    let target = out.appending(path: "\(animal.rawValue)-\(pose.rawValue).png")
                    let edge = 240
                    let height = ((pose.sampleCount + 9) / 10) * edge
                    guard let clip = MotionClip(url: URL(fileURLWithPath: base), pose: pose),
                          let canvas = CGContext(data: nil, width: 10 * edge, height: height,
                                                 bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                    else { throw Failure.image }
                    canvas.interpolationQuality = .high
                    for frame in 0..<pose.sampleCount {
                        try autoreleasepool {
                            guard let image = clip.image(at: frame) else { throw Failure.image }
                            canvas.draw(image, in: CGRect(x: (frame % 10) * edge, y: height - (1 + frame / 10) * edge,
                                                          width: edge, height: edge))
                        }
                    }
                    guard let image = canvas.makeImage(),
                          let dst = CGImageDestinationCreateWithURL(target as CFURL, "public.png" as CFString, 1, nil)
                    else { throw Failure.encode }
                    CGImageDestinationAddImage(dst, image, nil)
                    guard CGImageDestinationFinalize(dst) else { throw Failure.encode }
                    print(animal.rawValue, pose.rawValue, pose.sampleCount)
                }
            }
        }
    }
}
