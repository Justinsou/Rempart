import ManagedSettings
import ManagedSettingsUI
import UIKit

/// L'écran qui s'affiche à la place d'une app ou d'un site bloqué.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        screen(application.localizedDisplayName, site: false)
    }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        screen(application.localizedDisplayName, site: false)
    }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { screen(webDomain.domain, site: true) }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        screen(webDomain.domain, site: true)
    }

    /// Le calme blanc : fond clair, Nimbus tranquille, deux mots, un seul bouton pour partir.
    /// Pas de bouton de pause ici : pour en demander une, on ouvre Immerseal soi-même.
    private func screen(_ name: String?, site: Bool) -> ShieldConfiguration {
        let ink = UIColor(cgColor: NimbusArt.ink)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialLight,
            backgroundColor: UIColor(red: 0.97, green: 0.96, blue: 1, alpha: 1),
            icon: NimbusArt.portrait(.calm, pixels: 300),
            title: .init(text: String(localized: "Pas maintenant"), color: ink),
            subtitle: .init(text: name.map { String(localized: "\($0) est fermé pour l'instant.") } ?? (site ? String(localized: "Ce site est fermé pour l'instant.") : String(localized: "Cette app est fermée pour l'instant.")), color: ink.withAlphaComponent(0.75)),
            primaryButtonLabel: .init(text: site ? String(localized: "Quitter le site") : name.map { String(localized: "Quitter \($0)") } ?? String(localized: "Quitter l'app"), color: .white),
            primaryButtonBackgroundColor: ink)
    }
}
