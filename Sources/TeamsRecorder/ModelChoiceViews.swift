import SwiftUI
import TeamsRecorderCore

/// Picks one of the models configured in Settings, grouped as Lokaal, then Remote.
struct EngineChoicePicker: View {
    var title: LocalizedStringKey = "Model"
    let groups: [EngineChoiceGroup]
    @Binding var selection: EngineChoice?
    /// True in a Form (Settings): the row fills the width and the picker sits on the right.
    var fillsRow = false

    var body: some View {
        if groups.isEmpty {
            Text("Geen modellen. Voeg ze toe in Instellingen.").foregroundStyle(.secondary)
        } else {
            Picker(title, selection: $selection) {
                ForEach(groups) { group in
                    Section(group.title) {
                        ForEach(group.choices) { choice in
                            Text(AutomaticEngine.isAutomatic(choice) ? AutomaticEngine.title : choice.model).tag(Optional(choice))
                        }
                    }
                }
            }
            .fixedSize(horizontal: !fillsRow, vertical: false)
        }
    }
}

/// Edits a list of model IDs in Settings: remove a model, or add one (typed or from suggestions).
struct ModelListEditor: View {
    @Binding var models: [String]
    let suggestions: [String]
    @StateObject private var draft = ModelDraft()

    var body: some View {
        ForEach(models, id: \.self) { model in
            HStack {
                Text(model)
                Spacer()
                Button {
                    models.removeAll { $0 == model }
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
            }
        }
        HStack {
            InputBox(label: "Model-ID", text: $draft.text, prompt: Text("Model-ID, bijvoorbeeld claude-haiku-5-5"), monospaced: true)
                .onSubmit(add)
            let remaining = suggestions.filter { !models.contains($0) }
            if !remaining.isEmpty {
                Menu("Suggesties") {
                    ForEach(remaining, id: \.self) { suggestion in
                        Button(suggestion) { models.append(suggestion) }
                    }
                }
                .fixedSize()
            }
            Button("Voeg toe", action: add)
                .disabled(draft.text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func add() {
        let model = draft.text.trimmingCharacters(in: .whitespaces)
        guard !model.isEmpty, !models.contains(model) else { return }
        models.append(model)
        draft.text = ""
    }
}

final class ModelDraft: ObservableObject {
    @Published var text = ""
}
