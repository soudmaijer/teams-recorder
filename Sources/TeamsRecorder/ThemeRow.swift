import AppKit
import SwiftUI
import TeamsRecorderCore

/// Chooses the look of the app: System, Dark or Light. Applies at once to every window.
struct ThemeRow: View {
    @AppStorage(AppTheme.key) private var theme = AppTheme.system

    var body: some View {
        Picker("Thema", selection: $theme) {
            Text("Systeem").tag(AppTheme.system)
            Text("Donker").tag(AppTheme.dark)
            Text("Licht").tag(AppTheme.light)
        }
        .pickerStyle(.segmented)
        .onChange(of: theme) { ThemeRow.apply(theme) }
    }

    @MainActor
    static func apply(_ theme: AppTheme = AppTheme.stored()) {
        switch theme {
        case .system: NSApp.appearance = nil
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        }
    }
}
