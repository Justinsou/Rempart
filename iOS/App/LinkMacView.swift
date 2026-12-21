import SwiftUI
import VisionKit

/// Scanne le code QR affiché par Immerseal sur le Mac, puis lui envoie la session, chiffrée.
struct LinkMacView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var state = Phase.explain
    enum Phase: Equatable { case explain, scanning, sending, done, failed(String) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                switch state {
                case .explain: explain
                case .scanning:
                    if DataScannerViewController.isSupported {
                        QRScanner { code in send(code) }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .overlay { Viewfinder().accessibilityHidden(true) }
                            .frame(maxHeight: 420)
                            .accessibilityLabel("Caméra")
                            .accessibilityHint("Vise le code QR affiché sur ton Mac.")
                        Text("Vise le code QR affiché sur ton Mac.").note()
                    } else {
                        ContentUnavailableView("Caméra indisponible", systemImage: "camera.fill",
                                               description: Text("Le scan demande l'appareil photo d'un vrai iPhone."))
                    }
                case .sending: ProgressView("Liaison…")
                case .done:
                    Spacer()
                    NimbusView(mood: .pause, size: 170)
                    Text("Mac relié !").bigTitle()
                    Text("Ton Mac utilise maintenant le même compte et les mêmes proches.").multilineTextAlignment(.center).note()
                    Spacer()
                    Button("Terminé") { dismiss() }.buttonStyle(BigButton())
                case .failed(let message):
                    ContentUnavailableView("Ça n'a pas marché", systemImage: "exclamationmark.triangle.fill", description: Text(message))
                    Button("Réessayer") { state = .scanning }.buttonStyle(BigButton())
                }
            }
            .padding(20)
            .animation(Motion.reduced ? nil : Motion.scene, value: state)
            .navigationTitle(state == .done ? "" : "Relier un autre appareil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { if state != .done { Button("Fermer") { dismiss() } } } }
            .sheetBackground()
        }
        .sensoryFeedback(.success, trigger: state == .done)
        .onChange(of: state) { _, s in if s == .done { AccessibilityNotification.Announcement(String(localized: "Mac relié")).post() } }
    }

    /// Trois étapes, avant d'ouvrir la caméra.
    private var explain: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "laptopcomputer.and.iphone").font(.system(size: 56)).frame(maxWidth: .infinity).accessibilityHidden(true)
            Text("Relier ton Mac").font(.title.bold()).accessibilityAddTraits(.isHeader)
            step(1, String(localized: "Sur ton Mac, ouvre \(AppInfo.name)."))
            step(2, String(localized: "Va dans Réglages, puis « Relier à mon iPhone »."))
            step(3, String(localized: "Scanne le code qui s'affiche."))
            Spacer()
            Button("Scanner le code", systemImage: "qrcode.viewfinder") { state = .scanning }.buttonStyle(BigButton())
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.headline).frame(width: 32, height: 32).background(.white.opacity(0.18), in: Circle())
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Étape \(n) : \(text)")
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

/// Quatre coins blancs, au centre de la caméra.
private struct Viewfinder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [40, 1000]))
            .frame(width: 220, height: 220)
            .shadow(color: .black.opacity(0.3), radius: 6)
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
