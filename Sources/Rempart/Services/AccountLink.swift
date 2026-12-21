import CryptoKit
import Foundation
import Security

/// Le compte Immerseal sur le Mac. Pas de mot de passe ici : l'iPhone le relie en scannant un code QR.
/// Le code contient un identifiant et une clé ; l'iPhone dépose la session chiffrée avec cette clé,
/// le Mac la récupère (lisible 10 minutes), la déchiffre et efface le dépôt.
@MainActor
final class AccountLink: ObservableObject {
    static let shared = AccountLink()

    struct Session: Codable, Equatable {
        var uid: String
        var email: String
        var name: String
        var refreshToken: String
        var provider: String?
    }

    @Published private(set) var session: Session? = LinkKeychain.load()
    /// Le code affiché, tant qu'une liaison est en cours.
    @Published private(set) var pending: String?
    @Published private(set) var problem: String?
    private var polling: Task<Void, Never>?

    static var apiKey: String { Bundle.main.object(forInfoDictionaryKey: "FirebaseAPIKey") as? String ?? "" }
    static var projectID: String { Bundle.main.object(forInfoDictionaryKey: "FirebaseProjectID") as? String ?? "" }
    static var isReady: Bool { !apiKey.isEmpty && !projectID.isEmpty }

    /// Affiche un nouveau code et attend que l'iPhone le scanne.
    func start() {
        stop()
        problem = nil
        let id = UUID().uuidString
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        pending = "immerseal-link:\(id).\(raw.base64URL)"
        polling = Task { [weak self] in
            let deadline = Date().addingTimeInterval(600)
            while !Task.isCancelled, Date() < deadline {
                try? await Task.sleep(for: .seconds(2))
                if let box = await Self.fetchBox(id) {
                    await self?.finish(box: box, key: key, id: id)
                    return
                }
            }
            await MainActor.run { if self?.pending != nil { self?.pending = nil; self?.problem = String(localized: "Le code a expiré. Affiche-en un nouveau.") } }
        }
    }

    func stop() {
        polling?.cancel()
        polling = nil
        pending = nil
    }

    func unlink() {
        stop()
        session = nil
        LinkKeychain.save(nil)
    }

    private func finish(box: String, key: SymmetricKey, id: String) async {
        guard let sealed = Data(base64Encoded: box), let s = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(s, using: key), let session = try? JSONDecoder().decode(Session.self, from: plain) else {
            pending = nil
            problem = String(localized: "Le code reçu est illisible. Réessaie.")
            return
        }
        self.session = session
        LinkKeychain.save(session)
        pending = nil
        // Le dépôt ne sert plus : on l'efface avec la session reçue.
        if let token = await Self.idToken(session.refreshToken) {
            var req = URLRequest(url: Self.doc("pairings/\(id)"))
            req.httpMethod = "DELETE"
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    private static func doc(_ path: String) -> URL {
        URL(string: "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/\(path)")!
    }

    private static func fetchBox(_ id: String) async -> String? {
        guard let (data, response) = try? await URLSession.shared.data(from: doc("pairings/\(id)")),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fields = json["fields"] as? [String: Any] else { return nil }
        return (fields["box"] as? [String: Any])?["stringValue"] as? String
    }

    static func idToken(_ refresh: String) async -> String? {
        var req = URLRequest(url: URL(string: "https://securetoken.googleapis.com/v1/token?key=\(apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = "grant_type=refresh_token&refresh_token=\(refresh)".data(using: .utf8)
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["id_token"] as? String
    }
}

private enum LinkKeychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.rempart.app.account",
        kSecAttrAccount as String: "session",
    ]

    static func load() -> AccountLink.Session? {
        var q = query
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(AccountLink.Session.self, from: data)
    }

    static func save(_ session: AccountLink.Session?) {
        SecItemDelete(query as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
