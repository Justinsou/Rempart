import SwiftUI
import VisionKit

/// Scanne le code QR affiché par Immerseal sur le Mac, puis lui envoie la session, chiffrée.
struct LinkMacView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var state = Phase.scanning
    enum Phase: Equatable { case scanning, sending, done, failed(String) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                switch state {
                case .scanning:
                    if DataScannerViewController.isSupported {
                        QRScanner { code in send(code) }
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                            .frame(maxHeight: 420)
                        Text("Vise le code QR affiché sur ton Mac.").note()
                    } else {
                        ContentUnavailableView("Caméra indisponible", systemImage: "camera.fill",
                                               description: Text("Le scan demande l'appareil photo d'un vrai iPhone."))
                    }
                case .sending: ProgressView("Liaison…")
                case .done:
                    ContentUnavailableView("Mac relié", systemImage: "checkmark.circle.fill",
                                           description: Text("Ton Mac utilise maintenant le même compte."))
                case .failed(let message):
                    ContentUnavailableView("Ça n'a pas marché", systemImage: "exclamationmark.triangle.fill", description: Text(message))
                    Button("Réessayer") { state = .scanning }.buttonStyle(BigButton())
                }
            }
            .padding(20)
            .navigationTitle("Relier mon Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Terminé") { dismiss() } } }
            .sheetBackground()
        }
    }

    private func send(_ code: String) {
        guard state == .scanning else { return }
        state = .sending
        Task {
            do { try await store.linkMac(code); state = .done }
            catch { state = .failed(error.localizedDescription) }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    var found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in items {
                if let value = code.payloadStringValue, value.hasPrefix("immerseal-link:") { found(value); return }
            }
        }
    }
}
