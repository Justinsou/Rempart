import Foundation
import CryptoKit
import Security

// Le compte et les demandes aux proches passent par Firebase (forfait gratuit Spark).
// On parle directement à ses services web : pas de SDK à embarquer, rien qui suit l'utilisateur.

/// Lu dans Info.plist, rempli par Config/Firebase.xcconfig (privé, jamais commité).
enum CloudConfig {
    static let apiKey = value("FirebaseAPIKey")
    static let projectID = value("FirebaseProjectID")
    static var isReady: Bool { !apiKey.isEmpty && !projectID.isEmpty }
    /// La page que le proche ouvre, servie par Firebase Hosting.
    static var site: URL { URL(string: "https://\(projectID).web.app")! }

    private static func value(_ key: String) -> String {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "").trimmingCharacters(in: .whitespaces)
    }
}

struct CloudError: LocalizedError {
    var errorDescription: String?
    /// Code HTTP et statut du serveur, quand l'erreur vient de lui (ex. 404, PERMISSION_DENIED).
    var http = 0
    var reason = ""
    init(_ message: String) { errorDescription = message }

    static let offline = CloudError(String(localized: "Pas de connexion au serveur. Vérifie ton accès à Internet, puis réessaie."))

    /// Les codes de Firebase, en phrases.
    static func auth(_ code: String) -> CloudError {
        switch code.components(separatedBy: " ").first ?? code {
        case "EMAIL_EXISTS": CloudError(String(localized: "Un compte existe déjà avec ce courriel. Choisis « J'ai déjà un compte »."))
        case "EMAIL_NOT_FOUND", "INVALID_PASSWORD", "INVALID_LOGIN_CREDENTIALS": CloudError(String(localized: "Courriel ou mot de passe incorrect."))
        case "INVALID_EMAIL": CloudError(String(localized: "Ce courriel n'est pas valide."))
        case "WEAK_PASSWORD": CloudError(String(localized: "Choisis un mot de passe d'au moins 8 caractères."))
        case "TOO_MANY_ATTEMPTS_TRY_LATER": CloudError(String(localized: "Trop d'essais. Attends quelques minutes, puis réessaie."))
        case "USER_DISABLED": CloudError(String(localized: "Ce compte est désactivé."))
        case "TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN", "USER_NOT_FOUND", "CREDENTIAL_TOO_OLD_LOGIN_AGAIN":
            CloudError(String(localized: "Ta session a expiré. Reconnecte-toi."))
        default: CloudError(String(localized: "Le serveur a refusé : \(code)"))
        }
    }
}

// MARK: - Compte

/// Courriel et mot de passe. Le jeton de renouvellement est gardé dans le trousseau de l'iPhone.
actor CloudAccount {
    static let shared = CloudAccount()

    struct Session: Codable, Equatable {
        var uid: String
        var email: String
        var name: String
        var refreshToken: String
        /// "apple.com" ou "google.com" ; absent pour courriel et mot de passe.
        var provider: String? = nil
    }

    private(set) var session: Session? = Keychain.load()
    private var idToken: (value: String, expires: Date)?

    func current() -> Session? { session }

    func signUp(name: String, email: String, password: String) async throws -> Session {
        let r = try await post("accounts:signUp", ["email": email, "password": password, "returnSecureToken": true])
        return try store(r, name: name)
    }

    func signIn(email: String, password: String) async throws -> Session {
        let r = try await post("accounts:signInWithPassword", ["email": email, "password": password, "returnSecureToken": true])
        // Le prénom suit le compte : on le relit sur le serveur.
        var s = try store(r, name: "")
        if let profile = try? await Firestore.get("users/\(s.uid)", token: token()), let name = profile["name"] as? String {
            s.name = name
            session = s
            Keychain.save(s)
        }
        return s
    }

    /// Connexion avec Apple : le jeton signé par Apple est échangé contre une session Firebase.
    /// `rawNonce` : la valeur dont Apple a reçu l'empreinte, pour qu'un jeton volé ne serve pas ailleurs.
    func signInWithApple(idToken: String, rawNonce: String, givenName: String?) async throws -> Session {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = "id_token=\(idToken)&providerId=apple.com&nonce=\(rawNonce.addingPercentEncoding(withAllowedCharacters: allowed) ?? rawNonce)"
        return try await signInWithIdp(body, provider: "apple.com", givenName: givenName)
    }

    /// Le jeton vient de la page /google du site, ouverte par l'app.
    func signInWithGoogle(idToken: String) async throws -> Session {
        try await signInWithIdp("id_token=\(idToken)&providerId=google.com", provider: "google.com", givenName: nil)
    }

    private func signInWithIdp(_ body: String, provider: String, givenName: String?) async throws -> Session {
        let r = try await post("accounts:signInWithIdp", [
            "postBody": body, "requestUri": "http://localhost", "returnSecureToken": true, "returnIdpCredential": true,
        ])
        var s = try store(r, name: givenName ?? r["firstName"] as? String ?? "")
        s.provider = provider
        // Apple ne donne le prénom qu'à la première connexion : ensuite on le relit sur le serveur.
        if let profile = try? await Firestore.get("users/\(s.uid)", token: token()), let name = profile["name"] as? String, !name.isEmpty {
            s.name = name
        }
        session = s
        Keychain.save(s)
        return s
    }

    func rename(_ name: String) {
        session?.name = name
        Keychain.save(session)
    }

    /// Apple exige qu'on révoque son jeton quand le compte est supprimé. Il faut un code d'autorisation frais.
    func revokeApple(authorizationCode: String) async throws {
        var req = URLRequest(url: URL(string: "https://identitytoolkit.googleapis.com/v2/accounts:revokeToken?key=\(CloudConfig.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "providerId": "apple.com", "tokenType": "CODE", "token": authorizationCode, "idToken": try await token(),
        ])
        _ = try await Self.send(req)
    }

    /// Pour relier le Mac : la session, que l'iPhone chiffre avant de la déposer sur le serveur.
    func exportForLink() -> Data? { session.flatMap { try? JSONEncoder().encode($0) } }

    func resetPassword(email: String) async throws {
        _ = try await post("accounts:sendOobCode", ["requestType": "PASSWORD_RESET", "email": email])
    }

    func signOut() {
        session = nil
        idToken = nil
        Keychain.save(nil)
    }

    /// Efface le compte chez Firebase. Les documents doivent être effacés avant, tant que le jeton est valide.
    func deleteAccount() async throws {
        let t = try await token()
        _ = try await post("accounts:delete", ["idToken": t])
        signOut()
    }

    /// Jeton d'une heure, renouvelé au besoin.
    func token() async throws -> String {
        if let t = idToken, t.expires > .now.addingTimeInterval(60) { return t.value }
        guard let s = session else { throw CloudError(String(localized: "Connecte-toi d'abord à ton compte.")) }
        var req = URLRequest(url: URL(string: "https://securetoken.googleapis.com/v1/token?key=\(CloudConfig.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = "grant_type=refresh_token&refresh_token=\(s.refreshToken)".data(using: .utf8)
        let r = try await Self.send(req)
        guard let value = r["id_token"] as? String else { throw CloudError.auth("TOKEN_EXPIRED") }
        if let fresh = r["refresh_token"] as? String, fresh != s.refreshToken {
            session?.refreshToken = fresh
            Keychain.save(session)
        }
        idToken = (value, .now.addingTimeInterval(Double(r["expires_in"] as? String ?? "3600") ?? 3600))
        return value
    }

    private func store(_ r: [String: Any], name: String) throws -> Session {
        guard let uid = r["localId"] as? String, let refresh = r["refreshToken"] as? String,
              let id = r["idToken"] as? String else { throw CloudError(String(localized: "Réponse inattendue du serveur.")) }
        idToken = (id, .now.addingTimeInterval(Double(r["expiresIn"] as? String ?? "3600") ?? 3600))
        let s = Session(uid: uid, email: r["email"] as? String ?? "", name: name, refreshToken: refresh)
        session = s
        Keychain.save(s)
        return s
    }

    private func post(_ method: String, _ body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://identitytoolkit.googleapis.com/v1/\(method)?key=\(CloudConfig.apiKey)")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await Self.send(req)
    }

    static func send(_ req: URLRequest) async throws -> [String: Any] {
        guard CloudConfig.isReady else { throw CloudError(String(localized: "Le serveur n'est pas configuré dans cette version.")) }
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await URLSession.shared.data(for: req) } catch { throw CloudError.offline }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let error = json["error"] as? [String: Any]
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            var e = CloudError.auth(error?["message"] as? String ?? "HTTP \(code)")
            e.http = code
            e.reason = error?["status"] as? String ?? ""
            throw e
        }
        return json
    }
}

private enum Keychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.rempart.app.account",
        kSecAttrAccount as String: "session",
    ]

    static func load() -> CloudAccount.Session? {
        var q = query
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(CloudAccount.Session.self, from: data)
    }

    static func save(_ session: CloudAccount.Session?) {
        SecItemDelete(query as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }
}

// MARK: - Firestore

/// Le strict nécessaire de l'API web de Firestore : lire, écrire avec l'heure du serveur, chercher, effacer.
enum Firestore {
    private static var root: String { "projects/\(CloudConfig.projectID)/databases/(default)/documents" }
    private static var base: String { "https://firestore.googleapis.com/v1/\(root)" }

    /// nil si le document n'existe pas.
    static func get(_ path: String, token: String) async throws -> [String: Any]? {
        do {
            let r = try await CloudAccount.send(request("GET", "\(base)/\(path)", token: token))
            return decode(r["fields"] as? [String: Any] ?? [:])
        } catch let e as CloudError where e.http == 404 {
            return nil
        }
    }

    /// Écrit un document. `serverTime` : champs remplis avec l'heure du serveur, que les règles vérifient.
    /// `mustExist` : nil pour écraser, false pour créer seulement, true pour modifier seulement.
    static func write(_ path: String, _ fields: [String: Any], serverTime: [String] = [], mustExist: Bool? = nil, merge: Bool = false, token: String) async throws {
        var w: [String: Any] = ["update": ["name": "\(root)/\(path)", "fields": fields.mapValues(encode)]]
        if merge { w["updateMask"] = ["fieldPaths": Array(fields.keys)] }
        if !serverTime.isEmpty { w["updateTransforms"] = serverTime.map { ["fieldPath": $0, "setToServerValue": "REQUEST_TIME"] } }
        if let mustExist { w["currentDocument"] = ["exists": mustExist] }
        var req = request("POST", "\(base):commit", token: token)
        req.httpBody = try JSONSerialization.data(withJSONObject: ["writes": [w]])
        _ = try await CloudAccount.send(req)
    }

    static func delete(_ path: String, token: String) async throws {
        _ = try await CloudAccount.send(request("DELETE", "\(base)/\(path)", token: token))
    }

    /// Chemins des documents d'une collection dont `field` vaut `value`.
    static func paths(in collection: String, where field: String, is value: String, token: String) async throws -> [String] {
        var req = request("POST", "\(base):runQuery", token: token)
        req.httpBody = try JSONSerialization.data(withJSONObject: ["structuredQuery": [
            "from": [["collectionId": collection]],
            "where": ["fieldFilter": ["field": ["fieldPath": field], "op": "EQUAL", "value": encode(value)]],
        ]])
        let (data, _) = try await URLSession.shared.data(for: req)
        let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] ?? []
        return rows.compactMap { ($0["document"] as? [String: Any])?["name"] as? String }
            .map { $0.replacingOccurrences(of: "\(root)/", with: "") }
    }

    private static func request(_ method: String, _ url: String, token: String) -> URLRequest {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return req
    }

    static func encode(_ v: Any) -> [String: Any] {
        switch v {
        case is NSNull: ["nullValue": NSNull()]
        case let b as Bool: ["booleanValue": b]
        case let i as Int: ["integerValue": String(i)]
        case let s as String: ["stringValue": s]
        case let a as [Any]: ["arrayValue": ["values": a.map(encode)]]
        default: ["nullValue": NSNull()]
        }
    }

    static func decode(_ fields: [String: Any]) -> [String: Any] {
        fields.compactMapValues { raw -> Any? in
            guard let v = raw as? [String: Any] else { return nil }
            if let s = v["stringValue"] as? String { return s }
            if let b = v["booleanValue"] as? Bool { return b }
            if let i = v["integerValue"] as? String { return Int(i) }
            if let t = v["timestampValue"] as? String { return ISO8601DateFormatter.firestore.date(from: t) }
            if let a = (v["arrayValue"] as? [String: Any])?["values"] as? [[String: Any]] {
                return a.compactMap { decode(["x": $0])["x"] }
            }
            return nil
        }
    }
}

private extension ISO8601DateFormatter {
    static let firestore: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

// MARK: - Proches et demandes

/// Une invitation par proche (même identifiant que le proche), une demande par pause.
/// Les règles du serveur (web/firestore.rules) vérifient l'heure d'attente et que seul le proche répond.
struct CloudGateway: PauseGateway {
    func invite(_ contact: Contact, from session: CloudAccount.Session) async throws -> URL {
        let token = try await CloudAccount.shared.token()
        try await Firestore.write("invites/\(contact.id.uuidString)", [
            "owner": session.uid, "ownerName": session.name, "contactName": contact.name, "contactUid": NSNull(),
        ], serverTime: ["created"], mustExist: false, token: token)
        return Self.inviteLink(contact.id)
    }

    static func inviteLink(_ id: UUID) -> URL { CloudConfig.site.appending(path: "i/\(id.uuidString)") }
    static func requestLink(_ id: UUID) -> URL { CloudConfig.site.appending(path: "r/\(id.uuidString)") }

    /// Vrai si le proche a ouvert son invitation et s'est identifié.
    func hasJoined(_ contact: Contact) async throws -> Bool {
        let token = try await CloudAccount.shared.token()
        return try await Firestore.get("invites/\(contact.id.uuidString)", token: token)?["contactUid"] is String
    }

    func send(_ request: PauseRequest) async throws {
        guard let session = await CloudAccount.shared.current() else { throw CloudError(String(localized: "Connecte-toi d'abord à ton compte.")) }
        let token = try await CloudAccount.shared.token()
        var uids: [String] = []
        for c in request.contacts {
            guard let uid = try await Firestore.get("invites/\(c.id.uuidString)", token: token)?["contactUid"] as? String else {
                throw CloudError(String(localized: "\(c.name) n'a pas encore ouvert son invitation."))
            }
            uids.append(uid)
        }
        do {
            try await Firestore.write("requests/\(request.id.uuidString)", [
                "owner": session.uid, "ownerName": session.name, "minutes": request.minutes, "message": request.message,
                "inviteIds": request.contacts.map(\.id.uuidString), "contactUids": uids, "status": "pending",
            ], serverTime: ["created"], mustExist: false, token: token)
        } catch let e as CloudError where e.reason == "PERMISSION_DENIED" {
            throw CloudError(String(localized: "Le serveur a refusé la demande. Un proche ajouté il y a moins de 30 minutes ne peut pas encore la recevoir."))
        }
    }

    /// pending, approved, denied ou cancelled.
    func status(_ id: UUID) async throws -> String? {
        let token = try await CloudAccount.shared.token()
        return try await Firestore.get("requests/\(id.uuidString)", token: token)?["status"] as? String
    }

    func cancel(_ id: UUID) async throws {
        let token = try await CloudAccount.shared.token()
        try await Firestore.write("requests/\(id.uuidString)", ["status": "cancelled"], mustExist: true, merge: true, token: token)
    }

    func forget(_ contact: Contact) async {
        guard let token = try? await CloudAccount.shared.token() else { return }
        try? await Firestore.delete("invites/\(contact.id.uuidString)", token: token)
    }

    /// Compte de démo pour l'équipe d'Apple : marqué à la main dans la console Firebase, illisible pour les autres.
    func isReviewer(_ uid: String) async -> Bool {
        guard let token = try? await CloudAccount.shared.token() else { return false }
        return (try? await Firestore.get("reviewers/\(uid)", token: token)) != nil
    }

    func saveProfile(_ session: CloudAccount.Session) async throws {
        let token = try await CloudAccount.shared.token()
        try await Firestore.write("users/\(session.uid)", ["name": session.name], token: token)
    }

    /// Dépose la session chiffrée pour le Mac. Elle n'est lisible que 10 minutes, et seulement avec la clé du code QR.
    func sendLink(_ link: MacLink, session: Data) async throws {
        let token = try await CloudAccount.shared.token()
        guard let box = link.seal(session) else { throw CloudError(String(localized: "Le chiffrement a échoué.")) }
        guard let uid = await CloudAccount.shared.current()?.uid else { return }
        try await Firestore.write("pairings/\(link.id)", ["owner": uid, "box": box], serverTime: ["created"], mustExist: false, token: token)
    }

    /// Tout ce que le compte a écrit sur le serveur, avant d'effacer le compte lui-même.
    func eraseEverything(uid: String) async throws {
        let token = try await CloudAccount.shared.token()
        for collection in ["requests", "invites", "pairings"] {
            for path in try await Firestore.paths(in: collection, where: "owner", is: uid, token: token) {
                try await Firestore.delete(path, token: token)
            }
        }
        try? await Firestore.delete("users/\(uid)", token: token)
        try? await Firestore.delete("reviewers/\(uid)", token: token)
    }
}

/// Le contenu du code QR affiché par le Mac : « immerseal-link:<identifiant>.<clé en base64url> ».
struct MacLink {
    let id: String
    let key: SymmetricKey

    init?(_ code: String) {
        let prefix = "immerseal-link:"
        guard code.hasPrefix(prefix) else { return nil }
        let parts = code.dropFirst(prefix.count).split(separator: ".")
        guard parts.count == 2, parts[0].count >= 20, parts[0].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }),
              let raw = Data(base64URL: String(parts[1])), raw.count == 32 else { return nil }
        id = String(parts[0])
        key = SymmetricKey(data: raw)
    }

    func seal(_ data: Data) -> String? {
        (try? AES.GCM.seal(data, using: key).combined)?.base64EncodedString()
    }
}

extension Data {
    init?(base64URL s: String) {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        self.init(base64Encoded: b)
    }
}
