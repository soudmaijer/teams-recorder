import SwiftUI

/// A text field that looks like one inside a grouped Form: the label on the left, a bordered,
/// left-aligned box on the right. A plain Form text field shows right-aligned text without a border,
/// which does not read as something you can type in.
struct InputField: View {
    let label: LocalizedStringKey
    @Binding var text: String
    var prompt: Text?
    var monospaced = false

    var body: some View {
        LabeledContent(label) {
            InputBox(label: label, text: $text, prompt: prompt, monospaced: monospaced)
        }
    }
}

/// Only the bordered box, for rows that put their own controls next to it.
struct InputBox: View {
    let label: LocalizedStringKey
    @Binding var text: String
    var prompt: Text?
    var monospaced = false

    var body: some View {
        TextField(label, text: $text, prompt: prompt)
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.leading)
            .font(monospaced ? .body.monospaced() : .body)
    }
}
