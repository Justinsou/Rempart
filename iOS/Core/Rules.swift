import Foundation

// Les règles du blocage, sans aucune dépendance à Apple : testées dans Tests/RulesTests.swift.

/// Un proche qui peut accorder une pause.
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
    /// Un seul proche. Une liste pour rester lisible par le serveur et les anciennes données.
    var contacts: [Contact]
    var status: Status = .pending

    /// Sans réponse, la demande expire. On peut alors la refaire à quelqu'un d'autre.
    static let lifetime: TimeInterval = 1800
    /// Le serveur refuse une raison plus longue.
    static let maxReason = 500

    /// Le proche qui reçoit la demande.
    var contact: Contact? { contacts.first }
    var expires: Date { created.addingTimeInterval(Self.lifetime) }
    func isExpired(_ now: Date) -> Bool { now >= expires }
}

enum RuleError: LocalizedError, Equatable {
    case tooManyContacts, duplicateContact, missingInfo, lastContact, alreadyLeaving
    case noUsableContact(Date?), notJoined, alreadyPending, alreadyPaused, locked, tooShort, missingReason, sameContact

    var errorDescription: String? {
        switch self {
        case .tooManyContacts: String(localized: "Tu peux avoir trois proches au maximum.")
        case .duplicateContact: String(localized: "Ce proche est déjà dans ta liste.")
        case .missingInfo: String(localized: "Écris le prénom de ton proche.")
        case .lastContact: String(localized: "Garde au moins un proche : sans lui, personne ne pourrait t'accorder de pause.")
        case .alreadyLeaving: String(localized: "Ce proche est déjà en train d'être retiré.")
        case .noUsableContact(let date?):
            String(localized: "Ton proche pourra recevoir une demande à partir de \(date.formatted(.dateTime.hour().minute())).")
        case .noUsableContact(nil): String(localized: "Ajoute d'abord un proche.")
        case .notJoined: String(localized: "Ton proche doit d'abord ouvrir le lien d'invitation que tu lui as envoyé.")
        case .alreadyPending: String(localized: "Une demande est déjà en attente.")
        case .alreadyPaused: String(localized: "Une pause est déjà en cours.")
        case .locked: String(localized: "Pour le retirer, demande d'abord une pause à un proche.")
        case .tooShort: String(localized: "Une pause dure au moins 15 minutes.")
        case .missingReason: String(localized: "Écris pourquoi tu as besoin de cette pause : ton proche le lira.")
        case .sameContact: String(localized: "Ta demande est déjà chez ce proche.")
        }
    }
}

struct AppData: Codable, Equatable {
    static let maxContacts = 3
    /// Plus court, iOS refuse de programmer le retour du blocage.
    static let minimumPause = 15

    var onboarded = false
    /// Le jour où le blocage a été activé. Absent dans les anciennes données.
    var since: Date?
    var contacts: [Contact] = []
    var sites: [String] = []
    var pause: Pause?
    var request: PauseRequest?
    /// Demandes terminées, la plus récente d'abord. Absent dans les anciennes données.
    var history: [PauseRequest]?
    static let historyLimit = 20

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

    /// Une demande va à un seul proche. Sans réponse, on en refait une à quelqu'un d'autre.
    mutating func ask(minutes: Int, message: String, to id: UUID, now: Date) throws {
        refresh(now)
        guard minutes >= Self.minimumPause else { throw RuleError.tooShort }
        let reason = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reason.isEmpty else { throw RuleError.missingReason }
        guard !isPaused(now) else { throw RuleError.alreadyPaused }
        guard request?.status != .pending else { throw RuleError.alreadyPending }
        guard let c = contacts.first(where: { $0.id == id }) else { throw RuleError.noUsableContact(nil) }
        guard c.joined else { throw RuleError.notJoined }
        guard c.isUsable(now) else { throw RuleError.noUsableContact(c.usableAt) }
        archive()
        request = PauseRequest(minutes: minutes, message: String(reason.prefix(PauseRequest.maxReason)), created: now, contacts: [c])
    }

    /// La même demande, à un autre proche (ou au même, une fois la première terminée).
    /// Une demande encore en attente est annulée d'abord : un seul proche à la fois.
    mutating func askAgain(to id: UUID, now: Date) throws {
        refresh(now)
        guard let r = request else { throw RuleError.noUsableContact(nil) }
        if r.status == .pending, r.contact?.id == id { throw RuleError.sameContact }
        var next = self
        next.cancelRequest()
        try next.ask(minutes: r.minutes, message: r.message, to: id, now: now)
        self = next
    }

    /// Les demandes faites à ce proche, la plus récente d'abord.
    func requests(to id: UUID) -> [PauseRequest] {
        ([request].compactMap { $0 } + (history ?? [])).filter { $0.contact?.id == id }
    }

    /// Efface une demande terminée. Une demande en attente s'annule d'abord.
    mutating func deleteRequest(_ id: UUID) {
        if request?.id == id, request?.status != .pending { request = nil }
        history?.removeAll { $0.id == id }
    }

    private mutating func archive() {
        guard let r = request, r.status != .pending else { return }
        history = Array(([r] + (history ?? [])).prefix(Self.historyLimit))
        request = nil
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
        let goneIDs = Set(gone.map(\.id))
        history?.removeAll { $0.contact.map { goneIDs.contains($0.id) } ?? false }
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
        case .day: String(localized: "Ce soir")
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
