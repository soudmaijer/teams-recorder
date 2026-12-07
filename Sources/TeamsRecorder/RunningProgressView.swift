import SwiftUI

/// A spinner, or a bar when the fraction is known, with a text that is redrawn every second for the elapsed time.
struct RunningProgressView: View {
    let fraction: Double?
    let text: (Date) -> String

    var body: some View {
        if let fraction {
            ProgressView(value: fraction).frame(width: 80)
        } else {
            ProgressView().controlSize(.small)
        }
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(text(context.date)).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
