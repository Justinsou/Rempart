import SwiftUI

/// Champ vérifié au bon moment : l'erreur attend qu'on ait quitté le champ,
/// disparaît dès que la valeur est bonne, et un crochet confirme que c'est bon.
struct CheckedField: View {
    let title: String
    @Binding var text: String
    let prompt: String
    var bare = false
    /// nil : la valeur est bonne.
    let problem: (String) -> String?
    var submit: () -> Void = {}

    @FocusState private var focused: Bool
    @State private var left = false

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let issue = isEmpty ? nil : problem(text)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if bare { field.labelsHidden().glassField() } else { field }
                if !isEmpty, issue == nil {
                    Image(systemName: "checkmark.circle.fill").accessibilityLabel("\(title) : valide")
                        .transition(Motion.popIn)
                }
            }
            .motion(Motion.pop, value: !isEmpty && issue == nil)
            if left, let issue {
                Label(issue, systemImage: "exclamationmark.circle.fill")
                    .font(.caption).foregroundStyle(Color.fieldError)
                    .transition(.opacity)
            }
        }
        .fading(Motion.enter, value: left && issue != nil)
        .onChange(of: focused) { if !focused { left = true } }
        .onChange(of: text) { if isEmpty { left = false } }
    }

    private var field: some View {
        TextField(title, text: $text, prompt: Text(prompt))
            .focused($focused)
            .onSubmit { left = true; submit() }
    }
}

extension Color {
    /// Le rouge du système est illisible sur l'indigo.
    static let fieldError = Color(hex: 0xFFC9C9)
}
