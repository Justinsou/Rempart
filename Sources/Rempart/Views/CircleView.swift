import SwiftUI

struct CircleView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @State private var feedback: [UUID: String] = [:]
    @State private var removing: TrustedContact?
    @State private var showHelp = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Proches").font(.system(size: 28, weight: .semibold))
                        Text("Ils accordent tes pauses par Messages.").faded()
                    }
                    Spacer()
                    if store.profileComplete {
                        Button { router.sheet = .contact } label: { Label("Ajouter", systemImage: "plus") }
                            .buttonStyle(PrimaryPill())
                    }
                }
                .padding(.bottom, 4)

                // Sans mes coordonnées, c'est la seule chose à faire ici : en premier.
                if !store.profileComplete { profileCard }

                ForEach(store.contacts) { contactRow($0) }

                if store.contacts.isEmpty && store.profileComplete {
                    Text("Personne pour l'instant. Sans proche, tu ne pourras rien débloquer.")
                        .faded().glassCard()
                }

                if store.profileComplete { profileCard }

                Button { showHelp.toggle() } label: { Label("Comment ça marche", systemImage: "questionmark.circle") }
                    .buttonStyle(GlassPill(small: true))
                    .padding(.top, 6)
                    .popover(isPresented: $showHelp, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Immerseal envoie ta demande à ton proche.", systemImage: "1.circle")
                            Label("Ton proche répond OUI, OUI15 (15 min) ou NON.", systemImage: "2.circle")
                            Label("La pause démarre. Sans réponse en 30 min, la demande expire.", systemImage: "3.circle")
                        }
                        .padding(16)
                    }
            }
            .frame(maxWidth: 560)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog("Retirer \(removing?.name ?? "ce proche") ?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { c in
            Button("Retirer", role: .destructive) { store.removeContact(c) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Cette personne ne recevra plus tes demandes.")
        }
    }

    private func contactRow(_ c: TrustedContact) -> some View {
        let isMe = store.isOwnHandle(c.handle)
        return ListRow(title: c.name,
                       subtitle: isMe ? "Ce sont tes coordonnées : ne peut pas approuver."
                           : feedback[c.id] ?? c.handle) {
            Monogram(text: c.name, size: 36, circle: true)
        } trailing: {
            Button("Envoyer un test") { test(c) }
                .buttonStyle(GlassPill(small: true))
                .disabled(isMe)
            Button { removing = c } label: {
                Image(systemName: "trash").frame(width: 26, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .faded()
            .help("Retirer \(c.name)")
            .accessibilityLabel("Retirer \(c.name)")
        }
        .glassCard()
    }

    private var profileCard: some View {
        ListRow(title: "Tes coordonnées",
                subtitle: store.profileComplete ? store.ownHandles.joined(separator: " · ")
                    : "Ajoute ton courriel et ton numéro avant de choisir un proche.") {
            Image(systemName: "person.crop.circle").font(.system(size: 22)).frame(width: 36)
        } trailing: {
            Button(store.profileComplete ? "Modifier" : "Compléter") { router.sheet = .profile }
                .buttonStyle(GlassPill(small: true))
        }
        .glassCard()
    }

    private func test(_ c: TrustedContact) {
        switch ApprovalService.shared.sendTest(to: c) {
        case .sent: feedback[c.id] = "Message test envoyé."
        case .draft: feedback[c.id] = "Brouillon ouvert dans Messages : envoie-le."
        default: feedback[c.id] = "Pas parti : autorise Immerseal à contrôler Messages."
        }
    }
}

struct ContactSheet: View {
    var body: some View {
        SheetFrame(title: "Ajouter un proche", height: 300) {
            Form {
                AddContactFields()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }
}

struct ProfileSheet: View {
    var body: some View {
        SheetFrame(title: "Mes coordonnées", height: 360) {
            Form {
                ProfileSection()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }
}

/// Mes coordonnées : Immerseal refuse qu'elles servent de proche.
struct ProfileSection: View {
    @EnvironmentObject var store: RulesStore
    @State private var input = ""
    @State private var error: String?
    @State private var confirming = false

    private var value: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Section {
            ForEach(store.ownHandles, id: \.self) { h in
                ListRow(title: h) {
                    Image(systemName: Handle.isEmail(h) ? "envelope" : "phone")
                        .foregroundStyle(.secondary).frame(width: 20)
                } trailing: {
                    if store.canRemoveOwnHandle {
                        Button("Retirer", role: .destructive) { store.removeOwnHandle(h) }
                    } else {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                            .help("Retirable seulement pendant une pause.")
                            .accessibilityLabel("Verrouillé")
                    }
                }
            }
            HStack {
                TextField("Mon courriel ou mon numéro", text: $input,
                          prompt: Text(store.hasOwnEmail ? "+1 514 000 0000" : "toi@gmail.com"))
                    .labelsHidden()
                    .glassField()
                    .onSubmit(ask)
                    .onChange(of: input) { error = nil }
                Button("Ajouter", action: ask).disabled(value.isEmpty)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill").font(.caption).foregroundStyle(.red)
            }
        } footer: {
            Text("Elles restent sur ce Mac et ne servent qu'à t'empêcher d'être ton propre proche.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog("Ajouter \(value) à tes coordonnées ?", isPresented: $confirming) {
            Button("Ajouter") { if store.addOwnHandle(value) { input = "" } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Tu ne pourras la retirer que pendant une pause.")
        }
    }

    private func ask() {
        guard Handle.isEmail(value) || Handle.isPhone(value) else {
            error = "Entre un courriel ou un numéro valide."
            return
        }
        guard !store.isOwnHandle(value) else {
            error = "Déjà enregistré."
            return
        }
        if store.onboarded { confirming = true } else if store.addOwnHandle(value) { input = "" }
    }
}

struct AddContactFields: View {
    @EnvironmentObject var store: RulesStore
    @State private var name = ""
    @State private var handle = ""
    @State private var error: String?

    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && !handle.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        TextField("Prénom", text: $name, prompt: Text("Camille"))
        TextField("Numéro ou e-mail iMessage", text: $handle, prompt: Text("+1 514 000 0000"))
            .onSubmit(add)
        HStack {
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill").font(.caption).foregroundStyle(.red)
            }
            Spacer()
            Button("Ajouter", action: add).disabled(!ready)
        }
    }

    private func add() {
        guard ready else { return }
        switch store.addContact(name: name, handle: handle) {
        case .added: name = ""; handle = ""; error = nil
        case .invalid: error = "Entre un courriel ou un numéro valide."
        case .ownHandle: error = "Ce sont tes coordonnées. Choisis quelqu'un d'autre."
        }
    }
}
