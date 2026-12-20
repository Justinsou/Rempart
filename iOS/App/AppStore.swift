import FamilyControls
import SwiftUI
import UserNotifications

/// Porte la demande jusqu'aux proches. Le serveur (Firebase) prendra cette place.
protocol PauseGateway { func send(_ request: PauseRequest) async throws }

struct NotConnectedGateway: PauseGateway {
    struct NotConnected: LocalizedError {
        var errorDescription: String? { "L'envoi aux proches n'est pas encore branché dans cette version." }
    }
    func send(_ request: PauseRequest) async throws { throw NotConnected() }
}

#if DEBUG
/// Version de développement : rien n'est envoyé, on répond à la place du proche dans l'app.
struct DemoGateway: PauseGateway { func send(_ request: PauseRequest) async throws {} }
#endif

@MainActor
final class AppStore: ObservableObject {
    enum Tab: Hashable { case home, blocks, pause, circle }

    @Published private(set) var data: AppData
    @Published private(set) var selection: FamilyActivitySelection
    @Published private(set) var authorized = false
    @Published var tab: Tab = .home
    @Published var alert: String?

    #if DEBUG
    static let isDemo = true
    private let gateway: PauseGateway = DemoGateway()
    #else
    static let isDemo = false
    private let gateway: PauseGateway = NotConnectedGateway()
    #endif

    init() {
        data = Vault.loadData() ?? AppData()
        selection = Vault.loadSelection() ?? FamilyActivitySelection()
        refresh()
    }

    var blockedCount: Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count + data.sites.count
    }

    func mood(_ now: Date) -> MascotMood {
        if !authorized { return .broken }
        if data.isPaused(now) { return .pause }
        if let r = data.request, r.status == .pending, !r.isExpired(now) { return .waiting }
        return .calm
    }

    /// À chaque retour au premier plan, et quand une échéance passe.
    func refresh(now: Date = .now) {
        authorized = AuthorizationCenter.shared.authorizationStatus != .notDetermined
            && AuthorizationCenter.shared.authorizationStatus != .denied
        let before = data
        data.refresh(now)
        if data != before { Vault.save(data) }
        if before.pause != nil, data.pause == nil { Blocker.stopMonitoring() }
        applyIfNeeded(now)
        if data.onboarded, Vault.consumeAskScreen() { tab = .pause }
    }

    private func applyIfNeeded(_ now: Date = .now) {
        guard data.onboarded, authorized, !data.isPaused(now) else { return }
        Blocker.block(selection, sites: data.sites)
    }

    private func change(_ body: (inout AppData) throws -> Void) {
        do {
            try body(&data)
            Vault.save(data)
            applyIfNeeded()
        } catch { alert = error.localizedDescription }
    }

    // MARK: Autorisation et accueil

    func authorize() async {
        do { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) }
        catch { alert = "iOS n'a pas donné l'accès à Temps d'écran. \(error.localizedDescription)" }
        refresh()
        if authorized { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    func finishOnboarding() { change { $0.onboarded = true } }

    // MARK: Apps et sites

    /// Hors pause, on peut ajouter mais pas retirer.
    func save(_ new: FamilyActivitySelection) {
        var result = new
        if !data.canLoosen(.now) {
            result.applicationTokens.formUnion(selection.applicationTokens)
            result.categoryTokens.formUnion(selection.categoryTokens)
            result.webDomainTokens.formUnion(selection.webDomainTokens)
            if result != new { alert = "Ce qui était déjà bloqué le reste. Pour le retirer, demande d'abord une pause à un proche." }
        }
        selection = result
        Vault.save(result)
        applyIfNeeded()
    }

    func addSite(_ domain: String, at place: Int? = nil) { change { $0.addSite(domain, at: place) } }
    func removeSite(_ domain: String) { change { try $0.removeSite(domain, now: .now) } }

    // MARK: Proches

    /// Renvoie vrai si le proche a été ajouté.
    func addContact(name: String, handle: String) throws {
        try data.addContact(name: name, handle: handle, now: .now)
        Vault.save(data)
    }
    func removeContact(_ id: UUID) { change { try $0.removeContact(id) } }
    func moveContacts(from: IndexSet, to: Int) { change { $0.contacts.move(fromOffsets: from, toOffset: to) } }

    // MARK: Pauses

    func ask(minutes: Int, message: String) async {
        var draft = data
        do {
            try draft.ask(minutes: minutes, message: message, now: .now)
            try await gateway.send(draft.request!)
            data.request = draft.request
            Vault.save(data)
        } catch { alert = error.localizedDescription }
    }

    func cancelRequest() { change { $0.cancelRequest() } }

    /// Remet le blocage tout de suite, sans attendre la fin de la pause.
    func endPause() {
        change { $0.endPause() }
        Blocker.stopMonitoring()
    }

    func answer(_ id: UUID, approved: Bool) {
        var next = data
        let pause = next.answer(id, approved: approved, now: .now)
        if let pause, authorized {
            // Enregistré avant la levée : l'extension lit cet état à la fin de la pause.
            Vault.save(next)
            do { try Blocker.open(pause) } catch {
                Vault.save(data)
                alert = "La pause n'a pas pu commencer : \(error.localizedDescription) Le blocage reste en place."
                return
            }
        }
        data = next
        Vault.save(data)
    }

    #if DEBUG
    /// Saute l'heure d'attente d'un nouveau proche, pour essayer une demande tout de suite.
    func demoSkipDelay() { change { d in for i in d.contacts.indices { d.contacts[i].added = .now.addingTimeInterval(-Contact.delay) } } }
    #endif
}
