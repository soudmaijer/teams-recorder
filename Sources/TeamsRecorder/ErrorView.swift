import SwiftUI
import TeamsRecorderCore

/// One error on screen: a short red title with the fix, "Details" for the redacted detail and "Kopiëren".
struct ErrorView: View {
    let error: AppError
    @StateObject private var details = SheetFlag()
    @StateObject private var feedback = CopyFeedback()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(error.title, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .lineLimit(2)
                Spacer(minLength: 0)
                if !error.detail.isEmpty {
                    Button(details.isShown ? "Verberg details" : "Details") { details.isShown.toggle() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                Button(feedback.copied ? "Gekopieerd" : "Kopiëren") { feedback.copy(error.copyText) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Kopieer naar het klembord")
            }
            if let fix = error.fix {
                Text(fix)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if details.isShown {
                Text(error.detail)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
