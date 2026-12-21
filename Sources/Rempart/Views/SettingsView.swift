import SwiftUI

/// Les réglages de l'iPhone : l'état en haut, puis des lignes à tuiles colorées. Chaque ligne ouvre sa feuille.
struct SettingsSheet: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @ObservedObject private var health = SystemHealth.shared
    @ObservedObject private var link = AccountLink.shared

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        SheetFrame(title: String(localized: "Réglages"), height: 580) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    profile
                    state

                    title(String(localized: "Protection"))
                    RowGroup {
                        TileRow(icon: "checkmark.shield.fill", color: 0x30B55B, title: String(localized: "État de la protection"),
                                value: health.problems.isEmpty ? String(localized: "En ordre") : String(localized: "\(health.problems.count) à régler")) { router.sheet = .health }
                        RowDivider()
                        TileRow(icon: "person.2.fill", color: 0x7457E8, title: String(localized: "Proches"),
                                value: "\(store.eligibleContacts.count)") { router.sheet = nil; router.tab = .circle }
                        RowDivider()
                        TileRow(icon: "clock.fill", color: 0xF29A2E, title: String(localized: "Historique")) { router.sheet = .history }
                    }

                    title(String(localized: "Appareils"))
                    RowGroup {
                        TileRow(icon: "laptopcomputer.and.iphone", color: 0x2F8CF0, title: String(localized: "Relier à un autre appareil"),
                                value: link.session == nil ? nil : String(localized: "Relié")) { router.sheet = .link }
                    }

                    title(String(localized: "Langue"))
                    LanguagePicker()

                    title(String(localized: "À propos"))
                    RowGroup {
                        TileRow(icon: "heart.fill", color: 0xFF6F9E, title: String(localized: "Soutenir l'app")) { router.sheet = .support }
                        RowDivider()
                        HowItWorks()
                    }
                    Text("Version \(version). Tes listes et ton historique restent sur ce Mac. Pour afficher les logos, le nom des sites bloqués est envoyé une fois à un service de logos.")
                        .font(.caption).faded().fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
            }
            .softEdges()
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { health.refresh() }
    }

    /// Le profil en tête, comme dans les Réglages de l'iPhone.
    private var profile: some View {
        Button { router.sheet = .profile } label: {
            HStack(spacing: 14) {
                if let s = link.session {
                    Avatar(name: s.name.isEmpty ? s.email : s.name, size: 52)
                } else {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 46)).frame(width: 52, height: 52)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(link.session.map { $0.name.isEmpty ? String(localized: "Ton profil") : $0.name } ?? String(localized: "Tes coordonnées"))
                        .font(.system(size: 17, weight: .bold))
                    Text(store.profileComplete ? store.ownHandles.joined(separator: " · ") : String(localized: "Ajoute ton courriel et ton numéro"))
                        .font(.callout).faded().lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.55)
                    .accessibilityHidden(true)
            }
            .padding(14).contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle(radius: 18))
        .group()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// Une seule carte d'état : la chose à régler, ou « tout est en place ».
    @ViewBuilder private var state: some View {
        if let p = health.problems.first {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xFFD27A))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.title).font(.headline)
                    Text(p.detail).font(.callout).faded().fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if let fix = p.fix {
                    Button(HealthSheet.buttonTitle(fix)) { health.apply(fix) }.buttonStyle(GlassPill(small: true))
                }
            }
            .padding(14)
            .group(opacity: 0.16)
        } else {
            Label { Text("**Tout est en place.** Protection, Messages et proches.") } icon: {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Color(hex: 0x7CF2C4))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .group()
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.headline).padding(.top, 8).accessibilityAddTraits(.isHeader)
    }
}

/// « Comment ça marche », qui se déplie sur place.
private struct HowItWorks: View {
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { Motion.run { open.toggle() } } label: {
                HStack(spacing: 12) {
                    Tile(icon: "questionmark.circle.fill", color: 0x5B6273)
                    Text("Comment ça marche")
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.55)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14).frame(minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(HoverStyle(radius: 12))
            .accessibilityValue(open ? String(localized: "Déplié") : String(localized: "Replié"))
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    line("lock.fill", String(localized: "Ajouter un blocage est libre. En retirer un demande une pause."))
                    line("person.2.fill", String(localized: "Un proche accorde la pause. Sans réponse en 30 minutes, la demande expire."))
                    line("hourglass", String(localized: "À la fin de la pause, le blocage revient seul."))
                }
                .padding(.horizontal, 14).padding(.bottom, 12).padding(.leading, 40)
                .transition(Motion.rise)
            }
        }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 18).accessibilityHidden(true)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// La langue d'Immerseal : celle du Mac, ou forcée en français ou en anglais.
/// macOS lit ce choix au lancement : il s'applique la prochaine fois qu'Immerseal s'ouvre.
struct LanguagePicker: View {
    @State private var choice: String = LanguagePicker.saved
    @State private var changed = false

    private static var saved: String {
        let domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) }
        return (domain?["AppleLanguages"] as? [String])?.first.map { $0.hasPrefix("en") ? "en" : "fr" } ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(String(localized: "Langue de l'app"), selection: $choice) {
                Text("Celle du Mac").tag("")
                Text(verbatim: "Français").tag("fr")
                Text(verbatim: "English").tag("en")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel(String(localized: "Langue de l'app"))
            .onChange(of: choice) {
                if choice.isEmpty { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
                else { UserDefaults.standard.set([choice], forKey: "AppleLanguages") }
                changed = choice != Self.current
            }
            if changed {
                Text("La nouvelle langue s'appliquera au prochain lancement d'Immerseal.")
                    .font(.caption).faded().transition(Motion.rise)
            }
        }
        .padding(14)
        .group()
        .fading(Motion.enter, value: changed)
    }

    /// La langue affichée en ce moment.
    private static var current: String { Bundle.main.preferredLocalizations.first == "en" ? "en" : "fr" }
}
