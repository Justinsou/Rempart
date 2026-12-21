import ManagedSettings

/// Le seul bouton de l'écran de blocage ferme l'app ou le site.
/// Pour demander une pause, on ouvre Immerseal soi-même : ce petit effort fait partie de l'idée.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { completionHandler(.close) }
    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { completionHandler(.close) }
    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) { completionHandler(.close) }
}
