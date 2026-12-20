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
        SheetFrame(title: "Soutenir Immerseal", height: 440) {
            VStack(spacing: 12) {
                Nimbus(mood: opened ? .pause : .calm, size: 130)
                Text(opened ? "Merci !" : "L'app est gratuite et complète".tied)
                    .font(.system(size: 24, weight: .semibold))
                Text(opened ? "La page s'est ouverte dans ton navigateur. Tu peux fermer cette fenêtre."
                     : "Si elle t'aide, tu peux contribuer à la garder en vie. Tu choisis le montant, une fois ou chaque mois. Une contribution ne débloque rien.")
                    .faded()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(opened ? "Rouvrir la page" : "Choisir un montant", action: open)
                    .buttonStyle(PrimaryPill())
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

/// Discrète, sur l'accueil seulement, quand tout va bien et après deux semaines.
struct SupportCard: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Immerseal t'aide ?").fontWeight(.semibold)
                Text("Tu peux soutenir l'app, si tu en as envie.").font(.caption).faded()
            }
            Spacer(minLength: 8)
            Button("Plus tard") { SupportState.shared.remindLater() }.buttonStyle(GlassPill(small: true))
            Button("Soutenir l'app") { router.sheet = .support }.buttonStyle(GlassPill(small: true))
        }
        .glassCard()
    }
}
