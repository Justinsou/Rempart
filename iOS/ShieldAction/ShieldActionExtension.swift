import ManagedSettings
import UserNotifications

/// Les deux boutons de l'écran de blocage.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { respond(action, completionHandler) }
    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { respond(action, completionHandler) }
    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { respond(action, completionHandler) }

    private func respond(_ action: ShieldAction, _ done: @escaping (ShieldActionResponse) -> Void) {
        guard action == .secondaryButtonPressed else { return done(.close) }
        Vault.requestAskScreen()
        if #available(iOS 26.5, *) { return done(.openParentalControlsApp) }
        // Avant iOS 26.5, une extension ne peut pas ouvrir l'app : on passe par une notification.
        let content = UNMutableNotificationContent()
        content.title = "Demander une pause"
        content.body = "Touche ici pour écrire à ton proche."
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "ask", content: content, trigger: nil)) { _ in done(.defer) }
    }
}
