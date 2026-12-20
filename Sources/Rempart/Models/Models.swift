import Foundation

struct BlockedApp: Codable, Identifiable, Hashable {
    var bundleID: String
    var name: String
    var path: String?
    var id: String { bundleID }
    var key: String { "app:" + bundleID }
}

struct BlockedSite: Codable, Identifiable, Hashable {
    var domain: String
    var id: String { domain }
    var key: String { "site:" + domain }
}

struct UnlockSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var items: [String]          // "app:<bundleID>" ou "site:<domain>"
    var start: Date
    var end: Date
    var reason: String
}

struct JournalEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var reason: String
    var itemNames: [String]
    var minutes: Int
}

/// Un proche qui peut approuver ou refuser une demande (via Messages).
struct TrustedContact: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// Numéro de téléphone ou e-mail iMessage.
    var handle: String

    // Ancien format (ntfy) → ignore le topic.
    enum CodingKeys: String, CodingKey { case id, name, handle, topic }
    init(id: UUID = UUID(), name: String, handle: String) {
        self.id = id; self.name = name; self.handle = handle
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        handle = try c.decodeIfPresent(String.self, forKey: .handle)
            ?? c.decodeIfPresent(String.self, forKey: .topic)
            ?? ""
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(handle, forKey: .handle)
    }
}

enum RequestStatus: String, Codable { case pending, approved, denied, expired, cancelled }

struct ApprovalRequest: Codable, Identifiable, Hashable {
    var id = UUID()
    var contactName: String
    /// Handle Messages du proche (réponses lues dans cette conversation).
    var replyTopic: String
    var items: [String]
    var minutes: Int
    var message: String
    var created: Date
    var status: RequestStatus = .pending
    var grantedMinutes: Int?
    var marker: String?
}

struct AppState: Codable {
    var apps: [BlockedApp] = []
    var sites: [BlockedSite] = []
    var sessions: [UnlockSession] = []
    var journal: [JournalEntry] = []
    var blockCounts: [String: Int] = [:]
    var onboarded = false
    var contacts: [TrustedContact] = []
    var requests: [ApprovalRequest] = []
    /// Courriels et numéros de l'utilisateur : ils ne peuvent pas servir de proche.
    var ownHandles: [String] = []

    init() {}

    // Décodage tolérant : les anciens fichiers d'état n'ont pas les nouvelles clés.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        apps = try c.decodeIfPresent([BlockedApp].self, forKey: .apps) ?? []
        sites = try c.decodeIfPresent([BlockedSite].self, forKey: .sites) ?? []
        sessions = try c.decodeIfPresent([UnlockSession].self, forKey: .sessions) ?? []
        journal = try c.decodeIfPresent([JournalEntry].self, forKey: .journal) ?? []
        blockCounts = try c.decodeIfPresent([String: Int].self, forKey: .blockCounts) ?? [:]
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        contacts = try c.decodeIfPresent([TrustedContact].self, forKey: .contacts) ?? []
        requests = try c.decodeIfPresent([ApprovalRequest].self, forKey: .requests) ?? []
        ownHandles = try c.decodeIfPresent([String].self, forKey: .ownHandles) ?? []
    }
}

/// Compare des coordonnées Messages malgré les variantes d'écriture.
enum Handle {
    static func isEmail(_ raw: String) -> Bool {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    static func isPhone(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.filter(\.isNumber).count >= 7
            && s.allSatisfy { $0.isNumber || $0.isWhitespace || "+-().".contains($0) }
    }

    static func normalized(_ raw: String) -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard s.contains("@") else { return String(s.filter(\.isNumber)) }
        let parts = s.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2, ["gmail.com", "googlemail.com"].contains(parts[1]) else { return s }
        // Gmail ignore les points et tout ce qui suit un « + ».
        let local = parts[0].prefix { $0 != "+" }.filter { $0 != "." }
        return local + "@gmail.com"
    }

    static func same(_ a: String, _ b: String) -> Bool {
        let x = normalized(a), y = normalized(b)
        guard a.contains("@") == b.contains("@"), !x.isEmpty, !y.isEmpty else { return false }
        if a.contains("@") { return x == y }
        // Numéros : l'indicatif du pays (ou le 0 initial) peut manquer d'un côté.
        return x.count >= 9 && y.count >= 9 ? x.suffix(9) == y.suffix(9) : x == y
    }
}

/// Apps qu'Immerseal refuse de bloquer : les fermer enfermerait l'utilisateur.
/// Messages sert à demander une pause, Réglages Système à accorder les autorisations.
enum BlockPolicy {
    static let protectedBundleIDs: Set<String> = [
        "com.apple.finder", "com.apple.MobileSMS",
        "com.apple.systempreferences", "com.apple.SystemPreferences"
    ]
}

struct DayCount: Identifiable, Hashable {
    let date: Date
    let count: Int
    var id: Date { date }
}

enum Suggestions {
    static let sites: [(name: String, domain: String)] = [
        ("YouTube", "youtube.com"), ("Instagram", "instagram.com"),
        ("TikTok", "tiktok.com"), ("Facebook", "facebook.com"),
        ("X", "x.com"), ("Reddit", "reddit.com"), ("Netflix", "netflix.com"),
        ("Twitch", "twitch.tv"), ("Disney+", "disneyplus.com"),
        ("Snapchat", "snapchat.com"), ("Pinterest", "pinterest.com"),
        ("Threads", "threads.net"), ("Discord", "discord.com"),
        ("LinkedIn", "linkedin.com"), ("Prime Video", "primevideo.com"),
        ("Crave", "crave.ca"), ("Tou.tv", "ici.tou.tv"), ("Noovo", "noovo.ca"),
        ("Max", "max.com"), ("Crunchyroll", "crunchyroll.com"),
        ("Spotify", "spotify.com"), ("Kick", "kick.com"),
        ("Steam", "steampowered.com"), ("Roblox", "roblox.com"),
        ("Epic Games", "epicgames.com"), ("Chess.com", "chess.com"),
        ("Amazon", "amazon.com"), ("Temu", "temu.com"), ("Shein", "shein.com"),
        ("AliExpress", "aliexpress.com"), ("Kijiji", "kijiji.ca"),
        ("Tinder", "tinder.com"), ("9GAG", "9gag.com"), ("Twitter", "twitter.com"),
        ("Journal de Montréal", "journaldemontreal.com"), ("TVA Nouvelles", "tvanouvelles.ca"),
        ("RDS", "rds.ca"), ("ESPN", "espn.com"),
        ("DraftKings", "draftkings.com"), ("bet365", "bet365.com")
    ]
}
