import Foundation

// Les règles du blocage, sans aucune dépendance à Apple : testées dans Tests/RulesTests.swift.

/// Un proche qui peut accorder une pause. L'ordre de la liste est l'ordre des demandes.
struct Contact: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// Courriel ou téléphone, facultatif : le lien d'invitation se partage par l'app de son choix.
    var handle: String
    var added: Date
    /// Vrai tant que le proche n'a pas ouvert son invitation. Absent dans les anciennes données : déjà prêt.
    var awaitingInvite: Bool? = nil

    /// Retiré : il reste en place jusqu'à cette heure-là. Absent sinon.
    var leaving: Date? = nil

    /// Un proche ajouté à l'instant ne peut pas servir à se débloquer tout de suite.
    static let delay: TimeInterval = 1800
    /// Retirer un proche prend effet plus tard : on ne remplace pas en un instant un proche trop sévère.
    static let removalDelay: TimeInterval = 3 * 3600
    var usableAt: Date { added.addingTimeInterval(Self.delay) }
    var joined: Bool { awaitingInvite != true }
    func isUsable(_ now: Date) -> Bool { joined && now >= usableAt }

    /// Un courriel ou un numéro de téléphone complet.
    static func isReachable(_ raw: String) -> Bool {
        let handle = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let isEmail = handle.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
        let isPhone = handle.filter(\.isNumber).count >= 7
            && handle.allSatisfy { $0.isNumber || $0.isWhitespace || "+-().".contains($0) }
        return isEmail || isPhone
    }
}

struct Pause: Codable, Hashable {
    var start: Date
    var end: Date
}

struct PauseRequest: Codable, Identifiable, Hashable {
    enum Status: String, Codable { case pending, approved, denied, expired, cancelled }
    var id = UUID()
    var minutes: Int
    var message: String
    var created: Date
    /// Ordre figé au moment de l'envoi.
    var contacts: [Contact]
    var status: Status = .pending

    /// Sans réponse, la demande passe au proche suivant.
    static let turn: TimeInterval = 600
    static let lifetime: TimeInterval = 1800

    func currentContact(_ now: Date) -> Contact? {
        guard status == .pending, !contacts.isEmpty else { return nil }
        let turn = Int(max(0, now.timeIntervalSince(created)) / Self.turn)
        return contacts[min(turn, contacts.count - 1)]
    }
    func isExpired(_ now: Date) -> Bool { now.timeIntervalSince(created) >= Self.lifetime }
}

enum RuleError: LocalizedError, Equatable {
    case tooManyContacts, duplicateContact, missingInfo, lastContact, alreadyLeaving
    case noUsableContact(Date?), notJoined, alreadyPending, alreadyPaused, locked, tooShort

    var errorDescription: String? {
        switch self {
        case .tooManyContacts: "Tu peux avoir trois proches au maximum."
        case .duplicateContact: "Ce proche est déjà dans ta liste."
        case .missingInfo: "Écris le prénom de ton proche."
        case .lastContact: "Garde au moins un proche : sans lui, personne ne pourrait t'accorder de pause."
        case .alreadyLeaving: "Ce proche est déjà en train d'être retiré."
        case .noUsableContact(let date?):
            "Ton proche pourra recevoir une demande à partir de \(date.formatted(.dateTime.hour().minute().locale(Locale(identifier: "fr_CA"))))."
        case .noUsableContact(nil): "Ajoute d'abord un proche."
        case .notJoined: "Ton proche doit d'abord ouvrir le lien d'invitation que tu lui as envoyé."
        case .alreadyPending: "Une demande est déjà en attente."
        case .alreadyPaused: "Une pause est déjà en cours."
        case .locked: "Pour le retirer, demande d'abord une pause à un proche."
        case .tooShort: "Une pause dure au moins 15 minutes."
        }
    }
}

struct AppData: Codable, Equatable {
    static let maxContacts = 3
    /// Plus court, iOS refuse de programmer le retour du blocage.
    static let minimumPause = 15

    var onboarded = false
    var contacts: [Contact] = []
    var sites: [String] = []
    var pause: Pause?
    var request: PauseRequest?

    func isPaused(_ now: Date) -> Bool { pause.map { $0.start <= now && now < $0.end } ?? false }
    /// Alléger le blocage : seulement pendant la configuration ou une pause accordée.
    func canLoosen(_ now: Date) -> Bool { !onboarded || isPaused(now) }

    // MARK: Proches

    mutating func addContact(name: String, handle: String = "", now: Date, invite: Bool = false) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let handle = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, handle.isEmpty || Contact.isReachable(handle) else { throw RuleError.missingInfo }
        guard contacts.filter({ $0.leaving == nil }).count < Self.maxContacts else { throw RuleError.tooManyContacts }
        guard !contacts.contains(where: { Self.same($0, name: name, handle: handle) }) else { throw RuleError.duplicateContact }
        contacts.append(Contact(name: name, handle: handle, added: now, awaitingInvite: invite ? true : nil))
    }

    /// Pendant l'accueil, retiré tout de suite. Ensuite, le proche reste en place encore 3 h.
    mutating func removeContact(_ id: UUID, now: Date) throws {
        guard let i = contacts.firstIndex(where: { $0.id == id }) else { return }
        guard contacts[i].leaving == nil else { throw RuleError.alreadyLeaving }
        guard !onboarded || contacts.filter({ $0.leaving == nil }).count > 1 else { throw RuleError.lastContact }
        if onboarded { contacts[i].leaving = now.addingTimeInterval(Contact.removalDelay) } else { contacts.remove(at: i) }
    }

    mutating func keepContact(_ id: UUID) {
        if let i = contacts.firstIndex(where: { $0.id == id }) { contacts[i].leaving = nil }
    }

    /// Même coordonnée si les deux en ont une ; sinon, même prénom.
    private static func same(_ c: Contact, name: String, handle: String) -> Bool {
        if !c.handle.isEmpty, !handle.isEmpty { return key(c.handle) == key(handle) }
        return c.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    private static func key(_ handle: String) -> String {
        handle.contains("@") ? handle.lowercased() : String(handle.filter(\.isNumber).suffix(10))
    }

    // MARK: Sites

    mutating func addSite(_ domain: String, at place: Int? = nil) {
        // `place` : « Annuler » remet le site où il était.
        if !sites.contains(domain) { sites.insert(domain, at: min(place ?? .max, sites.count)) }
    }

    mutating func removeSite(_ domain: String, now: Date) throws {
        guard canLoosen(now) else { throw RuleError.locked }
        sites.removeAll { $0 == domain }
    }

    // MARK: Pauses

    mutating func ask(minutes: Int, message: String, now: Date) throws {
        refresh(now)
        guard minutes >= Self.minimumPause else { throw RuleError.tooShort }
        guard !isPaused(now) else { throw RuleError.alreadyPaused }
        guard request?.status != .pending else { throw RuleError.alreadyPending }
        let usable = contacts.filter { $0.isUsable(now) }
        guard !usable.isEmpty else {
            guard contacts.contains(where: \.joined) else { throw contacts.isEmpty ? RuleError.noUsableContact(nil) : RuleError.notJoined }
            throw RuleError.noUsableContact(contacts.filter(\.joined).map(\.usableAt).min())
        }
        request = PauseRequest(minutes: minutes, message: message, created: now, contacts: usable)
    }

    /// Renvoie la pause à ouvrir, ou nil si la réponse est non ou arrive trop tard.
    mutating func answer(_ id: UUID, approved: Bool, now: Date) -> Pause? {
        refresh(now)
        guard let r = request, r.id == id, r.status == .pending else { return nil }
        request?.status = approved ? .approved : .denied
        guard approved else { return nil }
        let pause = Pause(start: now, end: now.addingTimeInterval(Double(r.minutes) * 60))
        self.pause = pause
        return pause
    }

    /// Resserrer est toujours permis : on peut finir une pause avant l'heure.
    mutating func endPause() { pause = nil }

    mutating func cancelRequest() {
        if request?.status == .pending { request?.status = .cancelled }
    }

    /// Fait le ménage : demande sans réponse, pause terminée.
    /// Renvoie les proches dont le retrait vient de prendre effet.
    @discardableResult
    mutating func refresh(_ now: Date) -> [Contact] {
        let gone = contacts.filter { ($0.leaving ?? .distantFuture) <= now }
        contacts.removeAll { gone.contains($0) }
        if let r = request, r.status == .pending, r.isExpired(now) { request?.status = .expired }
        if let p = pause, now >= p.end { pause = nil }
        return gone
    }
}

enum PauseLength: Hashable, CaseIterable, Identifiable {
    case quarter, half, hour, day
    var id: Self { self }
    var label: String {
        switch self {
        case .quarter: "15 min"
        case .half: "30 min"
        case .hour: "1 h"
        case .day: "Ce soir"
        }
    }
    /// « Ce soir » va jusqu'à minuit, jamais moins que le minimum d'iOS.
    func minutes(from now: Date, calendar: Calendar = .current) -> Int {
        switch self {
        case .quarter: return 15
        case .half: return 30
        case .hour: return 60
        case .day:
            let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
            return max(AppData.minimumPause, Int(midnight.timeIntervalSince(now) / 60))
        }
    }
}
