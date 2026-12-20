import ManagedSettings
import ManagedSettingsUI
import UIKit

/// L'écran qui s'affiche à la place d'une app ou d'un site bloqué.
final class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        screen(application.localizedDisplayName)
    }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        screen(application.localizedDisplayName)
    }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { screen(webDomain.domain) }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        screen(webDomain.domain)
    }

    private func screen(_ name: String?) -> ShieldConfiguration {
        ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: UIColor(cgColor: NimbusArt.color(0x6E1F45)),
            icon: NimbusArt.portrait(.blocked, pixels: 300),
            title: .init(text: "\(name ?? "Cette app") attend un proche", color: .white),
            subtitle: .init(text: "Tu as choisi de la bloquer. Un proche peut t'accorder une pause.",
                            color: UIColor.white.withAlphaComponent(0.85)),
            primaryButtonLabel: .init(text: "Fermer", color: UIColor(cgColor: NimbusArt.ink)),
            primaryButtonBackgroundColor: .white,
            secondaryButtonLabel: .init(text: "Demander une pause", color: .white))
    }
}
