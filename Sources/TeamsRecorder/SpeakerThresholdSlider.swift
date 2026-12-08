import SwiftUI
import TeamsRecorderCore

/// Sets how easily two voices count as one speaker, from "more speakers" to "fewer speakers".
struct SpeakerThresholdSlider: View {
    @Binding var threshold: Double

    var body: some View {
        LabeledContent("Sprekers samenvoegen") {
            HStack {
                Slider(value: $threshold, in: SpeakerSeparation.range) {
                    Text("Sprekers samenvoegen")
                } minimumValueLabel: {
                    Text("Meer sprekers").font(.caption)
                } maximumValueLabel: {
                    Text("Minder sprekers").font(.caption)
                }
                .labelsHidden()
                Button("Standaard") { threshold = SpeakerSeparation.defaultThreshold }
                    .controlSize(.small)
                    .disabled(threshold == SpeakerSeparation.defaultThreshold)
            }
        }
    }
}
