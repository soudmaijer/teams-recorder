import SwiftUI
import TeamsRecorderCore

extension JobStatus {
    /// The progress bar and elapsed time while running, for the line above the result.
    var progressView: AnyView? {
        progress.map { AnyView(RunningProgressView(progress: $0)) }
    }
}

/// A spinner, or a bar when the fraction is known, with a text that is redrawn every second for the elapsed time.
struct RunningProgressView: View {
    let fraction: Double?
    let text: (Date) -> String

    init(fraction: Double?, text: @escaping (Date) -> String) {
        self.fraction = fraction
        self.text = text
    }

    init(progress: some JobProgress) {
        self.init(fraction: progress.fraction) { progress.text(at: $0) }
    }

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
