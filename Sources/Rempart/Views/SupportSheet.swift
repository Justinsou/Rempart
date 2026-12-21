import SwiftUI
import AppKit

/// Contribution volontaire sur Mac. L'app n'y passe pas par l'App Store : elle ouvre une page de paiement externe.
/// L'adresse se règle à un seul endroit, dans scripts/build-app.sh. Sans adresse, l'app ne propose rien d'elle-même.
enum SupportPage {
    static let url: URL? = {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "ContributionURL") as? String,
              let url = URL(string: raw), url.scheme == "https" else { return nil }
        return url
    }()
}

struct SupportSheet: View {
    @State private var opened = false

    var body: some View {
        SheetFrame(title: "", height: 500, close: String(localized: "Fermer")) {
            VStack(spacing: 12) {
                // Trois nuages, du plus petit au plus grand : on choisit le montant sur la page.
                HStack(alignment: .bottom, spacing: 14) {
                    Nimbus(mood: .calm, size: 64)
                    Nimbus(mood: opened ? .pause : .calm, size: 96)
                    Nimbus(mood: .waiting, size: 76)
                }
                .accessibilityHidden(true)
                Text(opened ? String(localized: "Merci !") : String(localized: "Offre un nuage à Nimbus").tied)
                    .font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text(opened ? "La page s'est ouverte dans ton navigateur. Tu peux fermer cette fenêtre."
                     : "L'app est gratuite et complète. Une contribution ne débloque rien : c'est juste un merci. Une fois ou chaque mois, tu choisis.")
                    .faded()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    SupportBadge()
                    Text("Une pastille apparaîtra dans ton profil. Rien d'autre ne change.")
                        .font(.callout).faded()
                    Spacer(minLength: 0)
                }
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.25)))
                .accessibilityElement(children: .combine)
                .padding(.top, 4)
                Spacer(minLength: 8)
                Button(opened ? "Rouvrir la page" : "Choisir un montant", action: open)
                    .buttonStyle(BigButton())
                    .keyboardShortcut(.defaultAction)
                    .disabled(SupportPage.url == nil)
                Text(SupportPage.url?.host().map { "Ouvre \($0) dans ton navigateur. Immerseal ne voit jamais ton paiement." }
                     ?? "La page de contribution n'est pas encore en ligne.")
                    .font(.caption).faded()
            }
            .padding(.horizontal, 40).padding(.bottom, 24)
        }
    }

    private func open() {
        guard let url = SupportPage.url, NSWorkspace.shared.open(url) else { return }
        // On ne sait pas si la personne a payé : on cesse quand même de le proposer.
        SupportState.shared.thank()
        opened = true
    }
}

/// Une fois par mois, sur l'accueil, quand tout va bien. Se ferme d'un clic.
struct SupportCard: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        HStack(spacing: 12) {
            Nimbus(mood: .calm, size: 40).accessibilityHidden(true)
            Text("Un petit nuage pour Nimbus ?").fontWeight(.semibold)
            Spacer(minLength: 8)
            Button("Contribuer") { router.sheet = .support }.buttonStyle(GlassPill(small: true))
            Button { SupportState.shared.remindLater() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).frame(width: 24, height: 24)
            }
            .buttonStyle(HoverStyle(radius: 12))
            .accessibilityLabel("Fermer")
            .help("Me le redemander dans un mois")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .group(radius: 18, opacity: 0.14)
    }
}
