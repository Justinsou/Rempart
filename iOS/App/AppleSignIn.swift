import AuthenticationServices
import CryptoKit
import SwiftUI

/// Le bouton « Continuer avec Apple ». Le nonce protège le jeton : Apple en reçoit l'empreinte, Firebase la valeur.
struct AppleButton: View {
    @EnvironmentObject var store: AppStore
    var onError: (String) -> Void
    @State private var nonce = ""

    var body: some View {
        SignInWithAppleButton(.continue) { request in
            nonce = AppleNonce.make()
            request.requestedScopes = [.fullName, .email]
            request.nonce = AppleNonce.sha256(nonce)
        } onCompletion: { result in
            switch result {
            case .success(let auth):
                guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                      let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
                    return onError(String(localized: "Apple n'a pas renvoyé d'identifiant. Réessaie."))
                }
                let raw = nonce
                Task {
                    do { try await store.signInWithApple(idToken: token, rawNonce: raw, givenName: credential.fullName?.givenName) }
                    catch { onError(error.localizedDescription) }
                }
            case .failure(let error):
                // Fermer la fenêtre d'Apple n'est pas une erreur.
                if (error as? ASAuthorizationError)?.code != .canceled { onError(error.localizedDescription) }
            }
        }
        .signInWithAppleButtonStyle(.white)
        .frame(height: 50)
        .clipShape(Capsule())
    }
}

enum AppleNonce {
    static func make(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        return String(bytes.map { chars[Int($0) % chars.count] })
    }
    static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Avant de supprimer un compte Apple, on redemande un code d'autorisation pour révoquer le jeton.
@MainActor
final class AppleReauth: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<String, Error>?

    func authorizationCode() async throws -> String {
        try await withCheckedThrowingContinuation { c in
            continuation = c
            let request = ASAuthorizationAppleIDProvider().createRequest()
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        Task { @MainActor in
            if let code { continuation?.resume(returning: code) } else { continuation?.resume(throwing: CloudError(String(localized: "Apple n'a pas confirmé."))) }
            continuation = nil
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in continuation?.resume(throwing: error); continuation = nil }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }
}

/// « Continuer avec Google » : la page /google du site fait la connexion et renvoie le jeton Google à l'app.
struct GoogleButton: View {
    @EnvironmentObject var store: AppStore
    var onError: (String) -> Void
    @State private var auth = GoogleAuth()

    var body: some View {
        Button {
            Task {
                do {
                    guard let token = try await auth.idToken() else { return }
                    try await store.signInWithGoogle(idToken: token)
                } catch { onError(error.localizedDescription) }
            }
        } label: {
            HStack(spacing: 8) {
                Image("Google").resizable().frame(width: 18, height: 18).accessibilityHidden(true)
                Text("Continuer avec Google").font(.system(size: 19, weight: .medium))
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.white, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
final class GoogleAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    /// Nil si la personne ferme la fenêtre.
    func idToken() async throws -> String? {
        let state = UUID().uuidString
        var url = URLComponents(url: CloudConfig.site.appendingPathComponent("google"), resolvingAgainstBaseURL: false)!
        url.queryItems = [URLQueryItem(name: "state", value: state)]
        let callback: URL? = try await withCheckedThrowingContinuation { c in
            let s = ASWebAuthenticationSession(url: url.url!, callbackURLScheme: "immerseal") { url, error in
                if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { return c.resume(returning: nil) }
                if let error { return c.resume(throwing: error) }
                c.resume(returning: url)
            }
            s.presentationContextProvider = self
            session = s
            s.start()
        }
        guard let callback, let fragment = URLComponents(string: "x:?" + (callback.fragment ?? ""))?.queryItems else { return nil }
        guard fragment.first(where: { $0.name == "state" })?.value == state,
              let token = fragment.first(where: { $0.name == "id_token" })?.value else {
            throw CloudError(String(localized: "Google n'a pas renvoyé d'identifiant. Réessaie."))
        }
        return token
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }
}
