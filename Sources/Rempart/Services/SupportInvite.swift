import Foundation

/// Quand proposer une contribution volontaire. Partagé avec l'app iPhone, testé dans iOS/Tests.
/// Après un jour d'utilisation, puis au plus toutes les deux semaines. Plus jamais après une contribution.
struct SupportInvite: Codable, Equatable {
    static let wait: TimeInterval = 86400
    static let snooze: TimeInterval = 14 * 86400

    var since: Date
    var later: Date?
    var thanked: Date?

    func isDue(_ now: Date) -> Bool {
        guard thanked == nil, now.timeIntervalSince(since) >= Self.wait else { return false }
        return later.map { now.timeIntervalSince($0) >= Self.snooze } ?? true
    }
}

/// Garde cette mémoire sur l'appareil. Aucun lien avec les blocages : contribuer ne débloque rien.
@MainActor
final class SupportState: ObservableObject {
    static let shared = SupportState()
    private static let key = "supportInvite"

    @Published private(set) var invite: SupportInvite
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard, now: Date = .now) {
        self.defaults = defaults
        if let d = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(SupportInvite.self, from: d) {
            invite = saved
        } else {
            invite = SupportInvite(since: now)
            save()
        }
    }

    func remindLater(_ now: Date = .now) { invite.later = now; save() }
    func thank(_ now: Date = .now) { invite.thanked = now; save() }

    private func save() {
        if let d = try? JSONEncoder().encode(invite) { defaults.set(d, forKey: Self.key) }
    }
}
