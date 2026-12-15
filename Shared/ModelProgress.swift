import Foundation
import SwiftUI

/// The transfer owns a Progress instance and updates it on a background queue.
/// Sample scalar counts on the main actor. No KVO subscription crosses into SwiftUI.
struct ModelProgress: View {
    let progress: Progress

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.4)) { _ in
            let count = max(0, progress.completedUnitCount)
            let total = progress.totalUnitCount
            VStack(alignment: .leading, spacing: 5) {
                if total > 0 {
                    let fraction = min(1.0, Double(count) / Double(total))
                    ProgressView(value: fraction)
                    Text(fraction.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                    Text("Übertragung wird vorbereitet …")
                        .font(.caption)
                }
            }
        }
    }
}
