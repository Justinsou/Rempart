import CoreImage.CIFilterBuiltins
import SwiftUI

/// Relier le Mac au compte de l'iPhone : un code QR à scanner depuis l'app iPhone.
struct LinkSheet: View {
    @ObservedObject private var link = AccountLink.shared

    var body: some View {
        SheetFrame(title: String(localized: "Relier à mon iPhone"), height: 520) {
            VStack(spacing: 16) {
                if let s = link.session {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).accessibilityHidden(true)
                    Text("Relié au compte de \(s.name.isEmpty ? s.email : s.name)").font(.title3.bold())
                    Text(s.email).faded()
                    Button("Délier ce Mac") { link.unlink() }.buttonStyle(GlassPill(small: true))
                } else if !AccountLink.isReady {
                    Text("Cette version de l'app n'est pas reliée au serveur.").faded()
                } else if let code = link.pending {
                    QRCode(text: code).frame(width: 220, height: 220)
                        .accessibilityLabel("Code QR de liaison")
                    Text("Sur ton iPhone : Immerseal → Réglages → Relier mon Mac, puis vise ce code.")
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text("Le code est valable 10 minutes.").font(.caption).faded()
                } else {
                    Image(systemName: "laptopcomputer.and.iphone").font(.system(size: 44)).accessibilityHidden(true)
                    Text("Utilise le même compte que sur ton iPhone.").font(.title3.bold())
                    if let problem = link.problem { Text(problem).faded() }
                    Button("Afficher le code") { link.start() }.buttonStyle(GlassPill())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
        }
        .onDisappear { link.stop() }
    }
}

private struct QRCode: View {
    let text: String

    var body: some View {
        if let image = render() {
            Image(nsImage: image).interpolation(.none).resizable().scaledToFit()
                .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func render() -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: out.extent.width, height: out.extent.height))
    }
}
