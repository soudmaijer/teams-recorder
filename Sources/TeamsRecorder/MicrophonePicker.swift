import SwiftUI
import TeamsRecorderCore

/// Chooses the microphone that is recorded: automatic (the one Teams uses) or a fixed device.
/// A change applies at once, also to a recording that is running.
struct MicrophonePicker: View {
    @AppStorage(MicrophonePreference.key) private var deviceUID = ""
    @StateObject private var list = InputDeviceList()
    var title: LocalizedStringKey = "Microfoon"

    var body: some View {
        Picker(title, selection: $deviceUID) {
            Text("Automatisch (zoals Teams)").tag("")
            ForEach(list.devices) { device in
                Text(device.name).tag(device.uid)
            }
            // A chosen device that is not connected now stays visible, so the choice is not lost.
            if !deviceUID.isEmpty && !list.devices.contains(where: { $0.uid == deviceUID }) {
                Text("Niet verbonden apparaat").tag(deviceUID)
            }
        }
        .onAppear { list.refresh() }
        .onChange(of: deviceUID) {
            NotificationCenter.default.post(name: .microphoneChoiceChanged, object: nil)
        }
    }
}

/// The input devices, read when the picker appears.
final class InputDeviceList: ObservableObject {
    @Published private(set) var devices: [InputDevice] = []

    func refresh() {
        devices = AudioDevices.inputDevices().map(\.device)
    }
}
