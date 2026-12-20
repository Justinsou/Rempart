import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

extension DeviceActivityName { static let pause = Self("pause") }

/// Pose et lève le blocage d'iOS.
enum Blocker {
    private static let store = ManagedSettingsStore(named: .init("rempart"))

    static func block(_ selection: FamilyActivitySelection, sites: [String]) {
        let apps = selection.applicationTokens, categories = selection.categoryTokens, web = selection.webDomainTokens
        store.shield.applications = apps.isEmpty ? nil : apps
        store.shield.applicationCategories = categories.isEmpty ? nil : .specific(categories)
        store.shield.webDomains = web.isEmpty ? nil : web
        store.shield.webDomainCategories = categories.isEmpty ? nil : .specific(categories)
        // Les adresses écrites à la main n'ont pas de jeton : elles passent par le filtre Web.
        store.webContent.blockedByFilter = sites.isEmpty ? nil : .specific(Set(sites.map { WebDomain(domain: $0) }))
    }

    /// Programme d'abord le retour du blocage, puis le lève. Si iOS refuse le programme,
    /// rien n'est levé : une pause ne doit jamais devenir permanente.
    static func open(_ pause: Pause) throws {
        let calendar = Calendar.current
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        // Départ une minute plus tôt : 15 minutes pile seraient parfois jugées trop courtes.
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: pause.start.addingTimeInterval(-60)),
            intervalEnd: calendar.dateComponents(parts, from: pause.end), repeats: false)
        try DeviceActivityCenter().startMonitoring(.pause, during: schedule)
        store.clearAllSettings()
    }

    static func stopMonitoring() { DeviceActivityCenter().stopMonitoring([.pause]) }

    /// Remet le blocage enregistré. Si la lecture échoue, ne touche à rien.
    static func restore(now: Date = .now) {
        guard let data = Vault.loadData(), data.onboarded, !data.isPaused(now) else { return }
        guard let selection = Vault.loadSelection() else { return }
        block(selection, sites: data.sites)
    }
}
