import AppKit

/// Vérifie la chaîne dont dépend la promesse d'Immerseal. Ne déclenche aucune demande d'autorisation :
/// pour l'automatisation, on se fie au résultat des vrais envois et redirections.
@MainActor
final class SystemHealth: ObservableObject {
    enum State: Equatable { case ok, problem, unknown }

    struct Check: Identifiable {
        enum Fix { case installHelper, addContact, profile, fullDiskAccess, automation, loginItem }
        let id: String
        let title: String
        let detail: String
        let state: State
        var fix: Fix?
        /// La protection ne tient plus : la fenêtre passe au gris.
        var critical = false
    }

    static let shared = SystemHealth()

    @Published private(set) var checks: [Check] = []

    var problems: [Check] { checks.filter { $0.state == .problem } }
    var critical: [Check] { problems.filter(\.critical) }
    var minor: [Check] { problems.filter { !$0.critical } }

    func refresh() {
        var list: [Check] = []

        let outdated = HostsHelperInstaller.needsInstallOrUpdate
        list.append(Check(
            id: "helper", title: "Protection permanente",
            detail: !outdated ? "Le blocage tient même si Immerseal est quitté."
                : HostsHelperInstaller.isInstalled ? "Une mise à jour du service système est disponible."
                : "Sans elle, les apps bloquées s'ouvrent quand Immerseal est fermé.",
            state: outdated ? .problem : .ok, fix: outdated ? .installHelper : nil,
            critical: !HostsHelperInstaller.isInstalled))

        let store = RulesStore.shared
        let complete = store.profileComplete
        list.append(Check(
            id: "profile", title: "Tes coordonnées",
            detail: complete ? "Elles ne peuvent pas servir de proche."
                : "Ajoute ton courriel et ton numéro pour ne pas pouvoir t'approuver toi-même.",
            state: complete ? .ok : .problem, fix: complete ? nil : .profile))

        let contacts = store.eligibleContacts
        list.append(Check(
            id: "contact", title: "Proche de confiance",
            detail: contacts.isEmpty ? "Sans proche, tu ne pourras rien débloquer."
                : contacts.map(\.name).joined(separator: ", "),
            state: contacts.isEmpty ? .problem : .ok, fix: contacts.isEmpty ? .addContact : nil,
            critical: true))

        let canRead = ApprovalService.shared.canReadMessages()
        list.append(Check(
            id: "read", title: "Lecture des réponses",
            detail: canRead ? "Immerseal peut trouver les OUI et NON dans Messages."
                : "Ajoute Immerseal à l'accès complet au disque, puis relance-le.",
            state: canRead ? .ok : .problem, fix: canRead ? nil : .fullDiskAccess,
            critical: true))

        let send = ApprovalService.automationAllowed
        list.append(Check(
            id: "send", title: "Envoi par Messages",
            detail: send == true ? "Le dernier envoi a réussi."
                : send == false ? "Autorise Immerseal à contrôler Messages, puis envoie un test."
                : "Pas encore vérifié : envoie un test depuis Proches.",
            state: send == true ? .ok : send == false ? .problem : .unknown,
            fix: send == false ? .automation : nil, critical: true))

        let refused = WebBlocker.shared.denied.keys.compactMap {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.deletingPathExtension().lastPathComponent
        }.sorted()
        let browserState: State = !refused.isEmpty ? .problem
            : WebBlocker.shared.allowed.isEmpty ? .unknown : .ok
        list.append(Check(
            id: "browsers", title: "Navigateurs",
            detail: !refused.isEmpty ? "Contrôle refusé pour \(refused.joined(separator: ", "))."
                : browserState == .ok ? "Les onglets bloqués sont redirigés."
                : "Pas encore vérifié : macOS demandera l'autorisation au premier navigateur ouvert.",
            state: browserState, fix: refused.isEmpty ? nil : .automation, critical: true))

        let login = LoginItem.isEnabled
        list.append(Check(
            id: "login", title: "Ouverture au démarrage",
            detail: login ? "Immerseal se lance avec ton Mac." : "Immerseal ne se lance pas tout seul.",
            state: login ? .ok : .problem, fix: login ? nil : .loginItem))

        checks = list
    }

    func apply(_ fix: Check.Fix) {
        switch fix {
        case .installHelper: _ = HostsHelperInstaller.install()
        case .addContact: AppRouter.shared.showMain(tab: .circle)
        case .profile:
            AppRouter.shared.showMain(tab: .circle)
            AppRouter.shared.sheet = .profile
        case .fullDiskAccess: Self.openPrivacy("Privacy_AllFiles")
        case .automation: Self.openPrivacy("Privacy_Automation")
        case .loginItem: LoginItem.set(true)
        }
        refresh()
    }

    static func openPrivacy(_ pane: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(u)
        }
    }
}
