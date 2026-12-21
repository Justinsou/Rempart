import SwiftUI

struct CircleView: View {
    var body: some View {
        NavigationStack {
            List {
                Intro(text: "Les personnes qui peuvent t'accorder une pause. Quand tu en demandes une, elles reçoivent un lien et répondent oui ou non.")
                ContactSections()
            }
                .navigationTitle("Proches")
                .toolbar { ToolbarItem(placement: .topBarLeading) { EditButton() } }
                .settingsButton()
                .moodBackground()
        }
    }
}

struct ContactSections: View {
    @EnvironmentObject var store: AppStore
    @State private var name = ""
    @State private var outgoing: Outgoing?
    @State private var problem: String?
    @State private var added = 0
    @State private var adding = false
    @FocusState private var focus: Bool

    var body: some View {
        Group { sections }.share($outgoing)
    }

    @ViewBuilder private var sections: some View {
        if !store.data.contacts.isEmpty {
            Section {
                ForEach(Array(store.data.contacts.enumerated()), id: \.element.id) { i, c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(i + 1). \(c.name)").font(.headline)
                        Text(c.leaving.map { "Retiré à \($0.formatted(date: .omitted, time: .shortened))" } ?? (!c.joined ? "N'a pas encore accepté l'invitation" : c.isUsable(.now) ? "Prêt à recevoir tes demandes" : "Prêt à \(c.usableAt.formatted(date: .omitted, time: .shortened))"))
                            .font(.subheadline).opacity(0.85)
                        if c.leaving != nil {
                            Button("Garder ce proche") { store.keepContact(c.id) }.font(.subheadline.weight(.semibold)).padding(.top, 4)
                        } else if !c.joined, let message = store.inviteAgain(c) {
                            Button("Renvoyer l'invitation", systemImage: "square.and.arrow.up") { outgoing = message }.font(.subheadline.weight(.semibold)).padding(.top, 4)
                        }
                    }
                }
                .onMove { store.moveContacts(from: $0, to: $1) }
                .onDelete { for i in $0 { store.removeContact(store.data.contacts[i].id) } }
            } header: { Text("Tes proches, dans l'ordre").note() } footer: {
                Text("Ta demande va d'abord au premier. Sans réponse en 10 minutes, elle passe au suivant. Touche Modifier pour changer l'ordre. Un proche retiré reste en place encore 3 heures.").note()
            }.rowGlass()
        }
        if store.data.contacts.count < AppData.maxContacts {
            Section {
                TextField("Prénom", text: $name, prompt: Text("Son prénom").foregroundStyle(.white.opacity(0.7)))
                    .textContentType(.givenName)
                    .focused($focus).submitLabel(.send).onSubmit(add)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(hex: 0xFFC9C9))
                }
                Button(action: add) {
                    Label(adding ? "Un instant…" : AppStore.usesCloud ? "Ajouter et envoyer l'invitation" : "Ajouter ce proche",
                          systemImage: AppStore.usesCloud ? "square.and.arrow.up" : "plus.circle.fill")
                }
                .disabled(adding || name.trimmingCharacters(in: .whitespaces).isEmpty)
            } header: { Text("Ajouter un proche").note() } footer: {
                Text(AppStore.usesCloud
                     ? "Tu choisis comment envoyer le lien : Messages, Messenger, WhatsApp, courriel… Ton proche l'ouvre pour accepter. Il pourra répondre à tes demandes 30 minutes après. Trois proches au maximum."
                     : "Trois proches au maximum. Un nouveau proche peut recevoir une demande après 30 minutes. Un proche retiré reste en place encore 3 heures.").note()
            }
            .rowGlass()
            .sensoryFeedback(.success, trigger: added)
            .onChange(of: name) { problem = nil }
        }
    }

    private func add() {
        guard !adding else { return }
        adding = true
        Task {
            do {
                let message = try await store.addContact(name: name)
                Motion.run { name = ""; problem = nil }
                focus = false
                added += 1
                outgoing = message
            } catch {
                Motion.run { problem = error.localizedDescription }
            }
            adding = false
        }
    }
}
