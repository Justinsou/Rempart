import SwiftUI

struct CircleView: View {
    var body: some View {
        NavigationStack {
            List { ContactSections() }
                .navigationTitle("Proches")
                .toolbar { EditButton() }
                .moodBackground()
        }
    }
}

struct ContactSections: View {
    @EnvironmentObject var store: AppStore
    @State private var name = ""
    @State private var handle = ""
    @State private var problem: String?

    var body: some View {
        if !store.data.contacts.isEmpty {
            Section {
                ForEach(Array(store.data.contacts.enumerated()), id: \.element.id) { i, c in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(i + 1). \(c.name)").font(.headline)
                        Text(c.isUsable(.now) ? c.handle : "Disponible à \(c.usableAt.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline).opacity(0.85)
                    }
                }
                .onMove { store.moveContacts(from: $0, to: $1) }
                .onDelete { for i in $0 { store.removeContact(store.data.contacts[i].id) } }
            } header: { Text("Ordre des demandes").note() } footer: {
                Text("Si le premier ne répond pas en 10 minutes, la demande passe au suivant.").note()
            }.rowGlass()
        }
        if store.data.contacts.count < AppData.maxContacts {
            Section {
                TextField("Nom", text: $name, prompt: Text("Nom").foregroundStyle(.white.opacity(0.7))).textContentType(.name)
                TextField("Courriel ou téléphone", text: $handle, prompt: Text("Courriel ou téléphone").foregroundStyle(.white.opacity(0.7)))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
                Button("Ajouter ce proche") {
                    do {
                        try store.addContact(name: name, handle: handle)
                        name = ""; handle = ""; problem = nil
                    } catch { problem = error.localizedDescription }
                }.disabled(name.isEmpty || handle.isEmpty)
            } header: { Text("Ajouter un proche").note() } footer: {
                Text(problem ?? "Trois proches au maximum. Un nouveau proche peut recevoir une demande après une heure.").note()
            }.rowGlass()
        }
    }
}
