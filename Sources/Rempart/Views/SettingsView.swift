import SwiftUI

/// Ce qui concerne la personne et sa protection. Chaque ligne mène à sa propre feuille.
struct SettingsSheet: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @ObservedObject private var health = SystemHealth.shared
    @ObservedObject private var link = AccountLink.shared

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        SheetFrame(title: "Réglages", height: 560) { // Tient dans la plus petite fenêtre.
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    title("Compte")
                    row("person.crop.circle.fill", "Tes coordonnées",
                        store.ownHandles.isEmpty ? "Ajoute ton courriel et ton numéro." : store.ownHandles.joined(separator: " · "),
                        store.profileComplete ? "Modifier" : "Compléter", .profile)
                    row("laptopcomputer.and.iphone", "Compte Immerseal",
                        link.session.map { "Relié à \($0.name.isEmpty ? $0.email : $0.name)." } ?? "Relie ce Mac au compte de ton iPhone.",
                        link.session == nil ? "Relier…" : "Voir", .link)

                    title("Protection")
                    row(health.problems.isEmpty ? "checkmark.shield.fill" : "exclamationmark.shield.fill", "État de la protection",
                        health.problems.isEmpty ? "Tout est en ordre."
                            : "\(Fmt.plural(health.problems.count, "réglage")) à compléter.", "Voir", .health)
                    row("clock.fill", "Historique", "Tes pauses et tes demandes.", "Voir", .history)

                    title("Comment ça marche")
                    VStack(alignment: .leading, spacing: 12) {
                        help("lock.fill", "Ajouter un blocage est libre. En retirer un demande une pause.")
                        help("person.2.fill", "Un proche accorde la pause. Sans réponse en 30 minutes, la demande expire.")
                        help("hourglass", "À la fin de la pause, le blocage revient seul.")
                    }
                    .glassCard(radius: 14)

                    title("À propos")
                    row("heart.fill", "Soutenir Immerseal", "L'app est gratuite. Contribuer est facultatif.", "Contribuer…", .support)
                    Text("Version \(version). Tes listes et ton historique restent sur ce Mac. Pour afficher les logos, le nom des sites bloqués est envoyé une fois à un service de logos.")
                        .font(.caption).faded().fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            .softEdges()
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { health.refresh() }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.headline).padding(.top, 8).accessibilityAddTraits(.isHeader)
    }

    private func row(_ symbol: String, _ name: String, _ detail: String, _ action: String, _ sheet: AppSheet) -> some View {
        ListRow(title: name, subtitle: detail) {
            Image(systemName: symbol).font(.system(size: 16)).frame(width: 22).accessibilityHidden(true)
        } trailing: {
            Button(action) { router.sheet = sheet }
                .buttonStyle(GlassPill(small: true))
                .accessibilityLabel("\(action), \(name)")
        }
        .glassCard(radius: 14)
    }

    private func help(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 22).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
