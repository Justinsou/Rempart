import SwiftUI

/// Créer un compte ou se connecter. Le compte relie tes proches et tes demandes de pause.
struct AccountSections: View {
    @EnvironmentObject var store: AppStore
    @State private var existing = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var working = false
    @State private var problem: String?
    @State private var notice: String?
    @FocusState private var focus: Field?
    private enum Field { case name, email, password }

    var body: some View {
        if let session = store.session, session.name.isEmpty {
            Section {
                field("Prénom", text: $name, as: .name).textContentType(.givenName).onSubmit(saveName)
                if let problem { Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium)).foregroundStyle(Color(hex: 0xFFC9C9)) }
                Button(working ? "Un instant…" : "Enregistrer", action: saveName).disabled(working || name.isEmpty)
            } header: { Text("Ton prénom").note() } footer: {
                Text("Tes proches le verront dans tes invitations et tes demandes.").note()
            }.rowGlass()
        } else if let session = store.session {
            Section {
                LabeledContent("Prénom") { Text(session.name).note() }
                LabeledContent("Courriel") { Text(session.email).note() }
            } header: { Text("Ton compte").note() } footer: {
                Text("Tes proches voient ton prénom dans tes demandes.").note()
            }.rowGlass()
        } else {
            Section {
                VStack(spacing: 12) {
                    AppleButton { message in Motion.run { problem = message } }
                    GoogleButton { message in Motion.run { problem = message } }
                }
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } header: {
                Text(existing ? "Connecte-toi" : "Crée ton compte").font(.title3.bold()).foregroundStyle(.white).textCase(nil)
            } footer: {
                Text("ou avec ton courriel").note().frame(maxWidth: .infinity).padding(.top, 8)
            }
            .rowGlass()
            Section {
                if !existing {
                    field("Prénom", text: $name, as: .name).textContentType(.givenName)
                }
                field("Courriel", text: $email, as: .email)
                    .textContentType(.username).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Mot de passe", text: $password, prompt: Text(existing ? "Mot de passe" : "Mot de passe (8 caractères ou plus)").foregroundStyle(.white.opacity(0.7)))
                    .textContentType(existing ? .password : .newPassword)
                    .focused($focus, equals: .password).submitLabel(.go).onSubmit(go)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(hex: 0xFFC9C9))
                }
                if let notice { Label(notice, systemImage: "envelope.fill").font(.subheadline) }
                Button(action: go) {
                    Text(working ? "Un instant…" : existing ? "Me connecter" : "Créer mon compte").bold().frame(maxWidth: .infinity)
                }
                .disabled(working || email.isEmpty || password.isEmpty || (!existing && name.isEmpty))
                if existing { Button("Mot de passe oublié ?", action: reset).font(.subheadline).frame(maxWidth: .infinity).disabled(working || email.isEmpty) }
            } footer: {
                VStack(spacing: 6) {
                    Button(existing ? "Pas encore de compte ? **Créer un compte**" : "Déjà un compte ? **Me connecter**") {
                        Motion.run { existing.toggle(); problem = nil; notice = nil }
                    }
                    .buttonStyle(.plain).foregroundStyle(.white).frame(minHeight: 44)
                    if !existing { Text("Tes proches verront ton prénom dans tes demandes.").note() }
                }
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 8)
            }
            .rowGlass()
        }
    }

    private func field(_ label: String, text: Binding<String>, as f: Field) -> some View {
        TextField(label, text: text, prompt: Text(label).foregroundStyle(.white.opacity(0.7)))
            .focused($focus, equals: f).submitLabel(.next)
            .onSubmit { focus = f == .name ? .email : .password }
    }

    private func go() {
        guard !working else { return }
        working = true; problem = nil; notice = nil
        Task {
            do {
                if existing { try await store.signIn(email: email, password: password) }
                else { try await store.signUp(name: name, email: email, password: password) }
                password = ""
                focus = nil
            } catch { Motion.run { problem = error.localizedDescription } }
            working = false
        }
    }

    private func saveName() {
        working = true; problem = nil
        Task {
            do { try await store.setName(name) } catch { problem = error.localizedDescription }
            working = false
        }
    }

    private func reset() {
        working = true; problem = nil
        Task {
            do {
                try await store.resetPassword(email: email)
                notice = "Si ce courriel a un compte, un lien pour changer le mot de passe vient d'être envoyé."
            } catch { problem = error.localizedDescription }
            working = false
        }
    }
}

/// Dans les réglages : se déconnecter, ou supprimer le compte et tout ce qu'il a mis sur le serveur.
struct AccountActions: View {
    @EnvironmentObject var store: AppStore
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var linking = false

    var body: some View {
        if store.session != nil {
            Section {
                Button("Relier mon Mac", systemImage: "laptopcomputer.and.iphone") { linking = true }
            } footer: { Text("Sur le Mac : Réglages, puis « Relier à mon iPhone ». Scanne le code qui s'affiche.").note() }
            .rowGlass()
            .sheet(isPresented: $linking) { LinkMacView() }
            Section {
                Button("Me déconnecter") { Task { await store.signOut() } }
                Button(deleting ? "Suppression…" : "Supprimer mon compte", role: .destructive) { confirmDelete = true }
                    .disabled(deleting)
            } footer: {
                Text("Supprimer le compte efface ton prénom, ton courriel, tes invitations et tes demandes sur le serveur. Tes blocages restent sur cet iPhone.").note()
            }
            .rowGlass()
            .confirmationDialog("Supprimer ton compte ?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Supprimer définitivement", role: .destructive) {
                    deleting = true
                    Task { await store.deleteAccount(); deleting = false }
                }
            } message: { Text("C'est irréversible. Il faudra réinviter tes proches avec un nouveau compte.") }
        }
    }
}
