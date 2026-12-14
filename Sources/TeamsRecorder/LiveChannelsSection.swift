import SwiftUI
import TeamsRecorderCore

/// Shows what a running recording records: per channel the device and a level meter.
struct LiveChannelsSection: View {
    @ObservedObject var channels: LiveChannels

    var body: some View {
        DetailSection(title: "Opgenomen kanalen") {
            VStack(alignment: .leading, spacing: 12) {
                ChannelRow(title: "Teams-audio", systemImage: "speaker.wave.2", state: channels.teams)
                ChannelRow(title: "Microfoon", systemImage: "mic", state: channels.microphone)
                MicrophonePicker(title: "Opnemen van")
                    .frame(maxWidth: 472)
            }
        }
    }
}

private struct ChannelRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let state: ChannelState

    var body: some View {
        HStack(spacing: 12) {
            Label(title, systemImage: systemImage)
                .frame(width: 140, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                LevelMeter(level: state.level)
                Text(device)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                switch state.teamsMute {
                case .muted:
                    Text("Gedempt in Teams: microfoon wordt niet opgenomen")
                        .font(.caption)
                        .foregroundStyle(.orange)
                case .unrecognisedLabel:
                    Text("Dempstatus onbekend: microfoon wordt gewoon opgenomen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .unmuted, .unknown:
                    EmptyView()
                }
            }
        }
    }

    private var device: String {
        guard let name = state.deviceName else { return String(localized: "Wacht op audio…") }
        guard let sampleRate = state.sampleRate else { return name }
        return "\(name) · \((sampleRate / 1000).formatted(.number.precision(.fractionLength(0...1)))) kHz"
    }
}

private struct LevelMeter: View {
    let level: Float

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(.green)
                    .frame(width: geometry.size.width * CGFloat(level))
                    .animation(.linear(duration: 0.1), value: level)
            }
        }
        .frame(height: 6)
        .frame(maxWidth: 320)
    }
}
