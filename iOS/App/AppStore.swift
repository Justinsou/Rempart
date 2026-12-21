import FamilyControls
import SwiftUI
import UserNotifications

/// Porte la demande jusqu'aux proches. Le serveur (Firebase) prendra cette place.
protocol PauseGateway { func send(_ request: PauseRequest) async throws }

struct NotConnectedGateway: PauseGateway {
    struct NotConnected: LocalizedError {
        var errorDescription: String? { String(localized: "L'envoi aux proches n'est pas encore branché dans cette version.") }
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

    /// Le compte connecté, s'il y en a un. Sans serveur configuré (développement), il reste vide.
    @Published private(set) var session: CloudAccount.Session?
    /// Compte de démo de l'équipe d'Apple : ses proches répondent oui tout seuls.
    @Published private(set) var isReviewer = false

    static let usesCloud = CloudConfig.isReady
    #if DEBUG
    /// En développement sans serveur, on répond à la place du proche dans l'app.
    static let isDemo = !usesCloud
    private let gateway: PauseGateway = usesCloud ? CloudGateway() : DemoGateway()
    #else
    static let isDemo = false
    private let gateway: PauseGateway = usesCloud ? CloudGateway() : NotConnectedGateway()
    #endif
    private let cloud = CloudGateway()
    private var checking = false

    init() {
        data = Vault.loadData() ?? AppData()
        selection = Vault.loadSelection() ?? FamilyActivitySelection()
        refresh()
        Task { await loadSession() }
    }

    /// Faut-il un compte pour continuer ? Seulement quand le serveur existe.
    var needsAccount: Bool { Self.usesCloud && session == nil }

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
        let gone = data.refresh(now)
        if Self.usesCloud { for c in gone { Task { await cloud.forget(c) } } }
        if data != before { Vault.save(data) }
        if before.pause != nil, data.pause == nil { Blocker.stopMonitoring() }
        applyIfNeeded(now)
        if data.onboarded, Vault.consumeAskScreen() { tab = .pause }
        Task { await checkServer() }
    }

    /// Réponse du proche, invitations ouvertes. Appelé souvent : un seul passage à la fois.
    private func checkServer() async {
        guard Self.usesCloud, session != nil, !isReviewer, !checking else { return }
        checking = true
        defer { checking = false }
        if let r = data.request, r.status == .pending, let status = try? await cloud.status(r.id) {
            if status == "approved" { answer(r.id, approved: true) }
            if status == "denied" { answer(r.id, approved: false) }
        }
        for c in data.contacts where !c.joined {
            if (try? await cloud.hasJoined(c)) == true, let i = data.contacts.firstIndex(where: { $0.id == c.id }) {
                data.contacts[i].awaitingInvite = nil
                Vault.save(data)
            }
        }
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
        catch { alert = String(localized: "iOS n'a pas donné l'accès à Temps d'écran. \(error.localizedDescription)") }
        refresh()
        if authorized { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    func finishOnboarding() { change { $0.onboarded = true; $0.since = .now } }

    // MARK: Apps et sites

    /// Hors pause, on peut ajouter mais pas retirer.
    func save(_ new: FamilyActivitySelection) {
        var result = new
        if !data.canLoosen(.now) {
            result.applicationTokens.formUnion(selection.applicationTokens)
            result.categoryTokens.formUnion(selection.categoryTokens)
            result.webDomainTokens.formUnion(selection.webDomainTokens)
            if result != new { alert = String(localized: "Ce qui était déjà bloqué le reste. Pour le retirer, demande d'abord une pause à un proche.") }
        }
        selection = result
        Vault.save(result)
        applyIfNeeded()
    }

    func addSite(_ domain: String, at place: Int? = nil) { change { $0.addSite(domain, at: place) } }
    func removeSite(_ domain: String) { change { try $0.removeSite(domain, now: .now) } }

    // MARK: Proches

    /// Ajoute le proche. Avec le serveur, renvoie le message d'invitation à lui envoyer.
    func addContact(name: String, handle: String = "") async throws -> Outgoing? {
        var next = data
        let invite = Self.usesCloud && !isReviewer
        // Le compte de démo d'Apple n'a pas à attendre 30 min : ses proches répondent seuls.
        try next.addContact(name: name, handle: handle, now: isReviewer ? .now.addingTimeInterval(-Contact.delay) : .now, invite: invite)
        guard invite, let contact = next.contacts.last else {
            data = next
            Vault.save(data)
            return nil
        }
        guard let session else { throw CloudError(String(localized: "Connecte-toi d'abord à ton compte.")) }
        let link = try await cloud.invite(contact, from: session)
        data = next
        Vault.save(data)
        return Outgoing.invite(contact, link: link, from: session.name)
    }

    func inviteAgain(_ contact: Contact) -> Outgoing? {
        guard let session else { return nil }
        return Outgoing.invite(contact, link: CloudGateway.inviteLink(contact.id), from: session.name)
    }

    func removeContact(_ id: UUID) {
        let contact = data.contacts.first { $0.id == id }
        change { try $0.removeContact(id, now: .now) }
        if Self.usesCloud, let contact, !data.contacts.contains(where: { $0.id == id }) { Task { await cloud.forget(contact) } }
    }
    func keepContact(_ id: UUID) { change { $0.keepContact(id) } }

    // MARK: Pauses

    /// Envoie la demande à un seul proche. Renvoie vrai si elle est partie.
    @discardableResult
    func ask(minutes: Int, message: String, to contact: UUID) async -> Bool {
        await send { try $0.ask(minutes: minutes, message: message, to: contact, now: .now) }
    }

    /// La même demande, à quelqu'un d'autre. L'ancienne est annulée sur le serveur.
    @discardableResult
    func askAgain(to contact: UUID) async -> Bool {
        let old = data.request
        let sent = await send { try $0.askAgain(to: contact, now: .now) }
        if sent, Self.usesCloud, !isReviewer, let old, old.status == .pending { Task { try? await cloud.cancel(old.id) } }
        return sent
    }

    func deleteRequest(_ id: UUID) { change { $0.deleteRequest(id) } }

    private func send(_ make: (inout AppData) throws -> Void) async -> Bool {
        var draft = data
        do {
            try make(&draft)
            let request = draft.request!
            if !isReviewer { try await gateway.send(request) }
            data.request = request
            data.history = draft.history
            Vault.save(data)
            if isReviewer {
                // Démo pour l'équipe d'Apple : le proche fictif accepte après quelques secondes.
                Task {
                    try? await Task.sleep(for: .seconds(8))
                    answer(request.id, approved: true)
                }
            }
            return true
        } catch { alert = error.localizedDescription; return false }
    }

    /// Le message à envoyer au proche qui a reçu la demande.
    func requestMessage() -> Outgoing? {
        guard Self.usesCloud, !isReviewer, let r = data.request, r.status == .pending,
              let contact = r.contact, let session else { return nil }
        return Outgoing.request(r, to: contact, link: CloudGateway.requestLink(r.id), from: session.name)
    }

    func cancelRequest() {
        let id = data.request?.id
        change { $0.cancelRequest() }
        if Self.usesCloud, !isReviewer, let id { Task { try? await cloud.cancel(id) } }
    }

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
                alert = String(localized: "La pause n'a pas pu commencer : \(error.localizedDescription) Le blocage reste en place.")
                return
            }
        }
        data = next
        Vault.save(data)
    }

    // MARK: Compte

    private func loadSession() async {
        guard Self.usesCloud else { return }
        session = await CloudAccount.shared.current()
        if let session { isReviewer = await cloud.isReviewer(session.uid) }
    }

    func signUp(name: String, email: String, password: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CloudError(String(localized: "Écris ton prénom : tes proches le verront dans tes demandes.")) }
        guard password.count >= 8 else { throw CloudError.auth("WEAK_PASSWORD") }
        let s = try await CloudAccount.shared.signUp(name: name, email: email.trimmingCharacters(in: .whitespaces), password: password)
        try? await cloud.saveProfile(s)
        session = s
        isReviewer = false
    }

    func signIn(email: String, password: String) async throws {
        let s = try await CloudAccount.shared.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
        isReviewer = await cloud.isReviewer(s.uid)
        session = s
    }

    func signInWithApple(idToken: String, rawNonce: String, givenName: String?) async throws {
        let s = try await CloudAccount.shared.signInWithApple(idToken: idToken, rawNonce: rawNonce, givenName: givenName)
        if !s.name.isEmpty { try? await cloud.saveProfile(s) }
        isReviewer = await cloud.isReviewer(s.uid)
        session = s
    }

    func signInWithGoogle(idToken: String) async throws {
        let s = try await CloudAccount.shared.signInWithGoogle(idToken: idToken)
        if !s.name.isEmpty { try? await cloud.saveProfile(s) }
        isReviewer = await cloud.isReviewer(s.uid)
        session = s
    }

    /// Avec Apple, le prénom peut manquer (masqué ou deuxième connexion) : on le demande une fois.
    func setName(_ name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw CloudError(String(localized: "Écris ton prénom : tes proches le verront dans tes demandes.")) }
        await CloudAccount.shared.rename(name)
        guard let s = await CloudAccount.shared.current() else { return }
        try await cloud.saveProfile(s)
        session = s
    }

    /// Relie un Mac : le code QR du Mac contient un identifiant et une clé. La session part chiffrée avec cette clé.
    func linkMac(_ code: String) async throws {
        guard let link = MacLink(code) else { throw CloudError(String(localized: "Ce code QR ne vient pas d'Immerseal sur Mac.")) }
        guard let data = await CloudAccount.shared.exportForLink() else { throw CloudError(String(localized: "Connecte-toi d'abord à ton compte.")) }
        try await cloud.sendLink(link, session: data)
    }

    func resetPassword(email: String) async throws {
        try await CloudAccount.shared.resetPassword(email: email.trimmingCharacters(in: .whitespaces))
    }

    func signOut() async {
        await CloudAccount.shared.signOut()
        session = nil
        isReviewer = false
    }

    /// Efface le compte, ses invitations et ses demandes. Le blocage reste sur l'iPhone.
    func deleteAccount() async {
        guard let session else { return }
        do {
            if session.provider == "apple.com" {
                // Exigé par Apple. Si la clé d'Apple n'est pas encore réglée dans Firebase, on supprime quand même.
                let code = try await AppleReauth().authorizationCode()
                try? await CloudAccount.shared.revokeApple(authorizationCode: code)
            }
            try await cloud.eraseEverything(uid: session.uid)
            try await CloudAccount.shared.deleteAccount()
            self.session = nil
            isReviewer = false
            // Les proches étaient liés au compte : il faudra les réinviter.
            for i in data.contacts.indices { data.contacts[i].awaitingInvite = true }
            data.request = nil
            Vault.save(data)
        } catch { alert = String(localized: "Le compte n'a pas pu être supprimé : \(error.localizedDescription)") }
    }

    #if DEBUG
    /// Saute l'heure d'attente d'un nouveau proche, pour essayer une demande tout de suite.
    func demoSkipDelay() { change { d in for i in d.contacts.indices { d.contacts[i].added = .now.addingTimeInterval(-Contact.delay) } } }
    #endif
}

/// Un texte prêt à envoyer au proche par Messages ou par courriel, depuis le téléphone de l'utilisateur.
struct Outgoing: Identifiable {
    let id = UUID()
    let contact: Contact
    let text: String

    static func invite(_ c: Contact, link: URL, from name: String) -> Outgoing {
        Outgoing(contact: c, text: invitation(to: c.name, from: name) + " " + String(localized: "Ouvre ce lien pour accepter : \(link.absoluteString)"))
    }

    /// Le texte de l'invitation, montré tel quel avant l'envoi.
    static func invitation(to contact: String, from name: String) -> String {
        let hello = name.isEmpty ? String(localized: "Salut \(contact).") : String(localized: "Salut \(contact), c'est \(name).")
        return hello + " " + String(localized: "J'utilise \(AppInfo.name) pour décrocher de mon téléphone. Accepterais-tu de décider de mes pauses ? Tu pourras toujours dire non.")
    }

    static func request(_ r: PauseRequest, to c: Contact, link: URL, from name: String) -> Outgoing {
        let ask = String(localized: "Salut \(c.name), je te demande une pause de \(r.minutes) min sur mon téléphone.")
        let reason = r.message.isEmpty ? "" : " " + String(localized: "Pourquoi : « \(r.message) ».")
        return Outgoing(contact: c, text: ask + reason + " " + String(localized: "Réponds ici : \(link.absoluteString)"))
    }
}
