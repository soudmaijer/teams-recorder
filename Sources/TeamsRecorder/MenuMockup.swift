import SwiftUI

/// A drawing of the menu bar menu during a recording, for the README. macOS builds the real menu only
/// when it is clicked, so it cannot be rendered off screen. Uses the same texts as `MenuContent`.
struct MenuMockup: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 18) {
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Image(systemName: "record.circle.fill")
                    .foregroundStyle(.red)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.12)))
                Text("10:32")
            }
            .font(.system(size: 13))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: 26)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.9))

            VStack(alignment: .leading, spacing: 0) {
                item("Opname loopt sinds \(Text("10:15"))", enabled: false)
                item("Opname stoppen")
                item("Opname stoppen en verwijderen")
                divider
                item("Opnames tonen")
                item("Opnamemap openen")
                divider
                item("Instellingen…")
                item("Controleer op updates")
                divider
                item("Over Teams Recorder")
                item("Teams Recorder stoppen")
            }
            .padding(5)
            .frame(width: 270)
            .background(RoundedRectangle(cornerRadius: 10).fill(.background))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.15)))
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.trailing, 60)
        }
        .padding(.bottom, 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(LinearGradient(colors: [Color(red: 0.55, green: 0.68, blue: 0.86), Color(red: 0.78, green: 0.72, blue: 0.88)], startPoint: .top, endPoint: .bottom))
    }

    private func item(_ title: LocalizedStringKey, enabled: Bool = true) -> some View {
        Text(title)
            .font(.system(size: 13))
            .foregroundStyle(enabled ? .primary : .secondary)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
    }

    private var divider: some View {
        Divider().padding(.horizontal, 9).padding(.vertical, 5)
    }
}
