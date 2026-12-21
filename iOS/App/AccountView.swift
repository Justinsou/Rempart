import SwiftUI

/// La porte unique : Apple, Google ou courriel. Elle s'ouvre seulement quand un compte sert à quelque chose.
struct AccountSheet: View {
    enum Reason: Equatable {
        case invite(String), linkMac, existing

        var title: String {
            switch self {
            case .invite(let name): name.isEmpty ? String(localized: "Un compte pour inviter ton proche") : String(localized: "Un compte pour inviter \(name)")
            case .linkMac: String(localized: "Un compte pour relier ton Mac")
            case .existing: String(localized: "Retrouve ton compte")
            }
        }
        /// Vrai quand on connaît le prénom du proche invité.
        var isInvite: Bool { if case .invite(let name) = self { return !name.isEmpty }; return false }
        var contact: String {
            if case .invite(let name) = self, !name.isEmpty { return name }
            return String(localized: "Tes proches")
        }
    }

    let reason: Reason
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.door
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var working = false
    @State private var problem: String?
    @State private var notice: String?
    @FocusState private var focus: Field?

    private enum Step { case door, email, password, create, name }
    private enum Field { case name, email, password }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case .door: door
                    case .email: emailStep
                    case .password: passwordStep
                    case .create: createStep
                    case .name: nameStep
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium))
                            .foregroundStyle(Color(hex: 0xFFC9C9))
                            .transition(Motion.rise)
                    }
                    if let notice { Label(notice, systemImage: "envelope.fill").font(.subheadline) }
                }
                .padding(.horizontal, 24).padding(.vertical, 12)
                .id(step).transition(.asymmetric(insertion: Motion.rise, removal: .opacity))
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .door || step == .name { Button("Annuler") { dismiss() } }
                    else { Button("Retour", systemImage: "chevron.left") { go(step == .email ? .door : .email) } }
                }
            }
            .sheetBackground()
        }
        .interactiveDismissDisabled(working)
        .onChange(of: store.session) { _, s in
            guard let s else { return }
            if s.name.isEmpty { go(.name) } else { dismiss() }
        }
    }

    // MARK: Étapes

    private var door: some View {
        VStack(alignment: .leading, spacing: 16) {
            NimbusView(mood: .calm, size: 90).frame(maxWidth: .infinity)
            title(reason.title)
            Text(reason == .existing ? "Connecte-toi pour retrouver tes proches sur ce nouvel iPhone."
                 : "Il relie tes demandes aux réponses de tes proches. Rien d'autre.").note()
            VStack(alignment: .leading, spacing: 10) {
                promise("lock.iphone", String(localized: "Tes blocages restent sur ton iPhone"))
                promise("eye.slash", reason.isInvite ? String(localized: "\(reason.contact) voit ton prénom, jamais ton courriel")
                         : String(localized: "Tes proches voient ton prénom, jamais ton courriel"))
                promise("trash", String(localized: "Tu peux tout supprimer dans ton profil"))
            }
            .padding(.vertical, 4)
            VStack(spacing: 10) {
                AppleButton { message in Motion.run { problem = message } }
                GoogleButton { message in Motion.run { problem = message } }
                Button("Continuer avec un courriel", systemImage: "envelope.fill") { go(.email) }
                    .buttonStyle(BigButton())
            }
            .padding(.top, 8)
        }
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title(String(localized: "Ton courriel"))
            Text("Ensuite, ton mot de passe. Pas de compte ? On le crée.").note()
            field(String(localized: "Courriel"), text: $email, as: .email)
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.next).onSubmit { if validEmail { go(.password) } }
            Button("Continuer") { go(.password) }.buttonStyle(BigButton()).disabled(!validEmail)
        }
        .onAppear { focus = .email }
    }

    /// On tente la connexion. Firebase ne dit pas si le courriel existe : en cas d'échec, on propose de créer le compte.
    private var passwordStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title(String(localized: "Ton mot de passe"))
            Text(email).note()
            SecureField("Mot de passe", text: $password, prompt: Text("Mot de passe").foregroundStyle(.white.opacity(0.7)))
                .textContentType(.password).focused($focus, equals: .password).submitLabel(.go).onSubmit(signIn)
                .modifier(FieldBox(focused: focus == .password))
            Button(working ? String(localized: "Un instant…") : String(localized: "Me connecter"), action: signIn).buttonStyle(BigButton())
                .disabled(working || password.isEmpty)
            HStack {
                Button("Mot de passe oublié ?", action: reset).disabled(working)
                Spacer()
                Button("Créer un compte") { go(.create) }.bold()
            }
            .font(.subheadline).frame(minHeight: 44)
        }
        .onAppear { focus = .password }
    }

    private var createStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("Bienvenue !")
            Text("Nouveau compte pour \(email).").note()
            field(String(localized: "Ton prénom"), text: $name, as: .name).textContentType(.givenName)
                .submitLabel(.next).onSubmit { focus = .password }
            SecureField("Mot de passe", text: $password, prompt: Text("Mot de passe").foregroundStyle(.white.opacity(0.7)))
                .textContentType(.newPassword).focused($focus, equals: .password).submitLabel(.go).onSubmit(signUp)
                .modifier(FieldBox(focused: focus == .password))
            Label("8 caractères ou plus", systemImage: password.count >= 8 ? "checkmark.circle.fill" : "circle")
                .font(.subheadline).foregroundStyle(password.count >= 8 ? Color(hex: 0x7CF2C4) : .white.opacity(0.85))
                .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                .accessibilityLabel(password.count >= 8 ? "Mot de passe assez long" : "8 caractères ou plus")
            if !name.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Tes proches verront « \(name.trimmingCharacters(in: .whitespaces)) » dans tes demandes.").font(.footnote).note()
            }
            Button(working ? String(localized: "Un instant…") : String(localized: "Créer mon compte"), action: signUp).buttonStyle(BigButton())
                .disabled(working || password.count < 8 || name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear { focus = .name }
    }

    /// Apple peut cacher le prénom : on le demande une fois.
    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            title(String(localized: "Ton prénom"))
            Text("Tes proches le verront dans tes invitations et tes demandes.").note()
            field(String(localized: "Ton prénom"), text: $name, as: .name).textContentType(.givenName).submitLabel(.done).onSubmit(saveName)
            Button(working ? String(localized: "Un instant…") : String(localized: "Enregistrer"), action: saveName).buttonStyle(BigButton())
                .disabled(working || name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear { focus = .name }
    }

    // MARK: Morceaux

    private func title(_ text: String) -> some View {
        Text(text.tied).font(.title.bold()).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }

    private func promise(_ icon: String, _ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon).frame(width: 24).foregroundStyle(Color(hex: 0x7CF2C4)) }
    }

    private func field(_ label: String, text: Binding<String>, as f: Field) -> some View {
        TextField(label, text: text, prompt: Text(label).foregroundStyle(.white.opacity(0.7)))
            .focused($focus, equals: f)
            .modifier(FieldBox(focused: focus == f))
    }

    private var validEmail: Bool { email.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil }

    private func go(_ next: Step) {
        problem = nil; notice = nil
        withAnimation(Motion.reduced ? .easeOut(duration: 0.12) : Motion.scene) { step = next }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        guard !working else { return }
        working = true; problem = nil; notice = nil
        Task {
            do { try await work() } catch { Motion.run { problem = error.localizedDescription } }
            working = false
        }
    }

    private func signIn() { run { try await store.signIn(email: email, password: password); password = "" } }
    private func signUp() { run { try await store.signUp(name: name, email: email, password: password); password = "" } }
    private func saveName() { run { try await store.setName(name); dismiss() } }
    private func reset() {
        run {
            try await store.resetPassword(email: email)
            notice = String(localized: "Si ce courriel a un compte, un lien pour changer le mot de passe vient d'être envoyé.")
        }
    }
}

/// Un champ dans un encadré, plus net quand il a le curseur.
struct FieldBox: ViewModifier {
    var focused: Bool
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(focused ? 0.9 : 0.4), lineWidth: focused ? 2 : 1.5))
    }
}
