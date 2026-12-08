import SwiftUI

/// A sheet with the options of a long task (transcribing, summarizing) and Cancel / Start below.
struct StartDialog<Options: View>: View {
    let title: String
    let startTitle: String
    let canStart: Bool
    let onStart: () -> Void
    @ViewBuilder let options: Options
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.headline)
            // Grouped form: labels on the left, the choices aligned on the right, as in Settings.
            Form {
                options
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .padding(.horizontal, -20)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Annuleren") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(startTitle) {
                    onStart()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canStart)
            }
        }
        .padding(20)
        .frame(width: 600)
    }
}
