import SwiftUI

/// La feuille de partage d'iOS : Messages, Messenger, WhatsApp, courriel… La personne choisit.
struct ShareSheet: UIViewControllerRepresentable {
    let text: String
    var done: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in done() }
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

extension View {
    /// Ouvre le partage quand `message` reçoit une valeur.
    func share(_ message: Binding<Outgoing?>) -> some View {
        sheet(item: message) { m in
            ShareSheet(text: m.text) { message.wrappedValue = nil }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }
}
