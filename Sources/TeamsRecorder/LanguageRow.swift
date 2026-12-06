import SwiftUI
import TeamsRecorderCore

/// The language chosen in Settings, and whether a restart is needed to show it.
@MainActor
final class LanguageSetting: ObservableObject {
    private let launchedWith: LanguagePreference
    @Published var choice: LanguagePreference {
        didSet { choice.save(to: .standard) }
    }

    init() {
        let stored = LanguagePreference.load(from: .standard, domain: Bundle.main.bundleIdentifier ?? "")
        launchedWith = stored
        choice = stored
    }

    var needsRestart: Bool { choice != launchedWith }
}

struct LanguageRow: View {
    @StateObject private var setting = LanguageSetting()

    var body: some View {
        Picker("Taal", selection: $setting.choice) {
            Text("Systeem").tag(LanguagePreference.system)
            Text(verbatim: "Nederlands").tag(LanguagePreference.dutch)
            Text(verbatim: "English").tag(LanguagePreference.english)
        }
        if setting.needsRestart {
            HStack {
                Text("De nieuwe taal verschijnt na een herstart.").foregroundStyle(.secondary)
                Spacer()
                Button("Nu herstarten") { AppRelaunch.relaunch() }
            }
        }
    }
}
