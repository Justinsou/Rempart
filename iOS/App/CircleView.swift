import SwiftUI

struct CircleView: View {
    var body: some View {
        NavigationStack {
            List { ContactSections() }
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
    @State private var handle = ""
    @State private var problem: String?
    @State private var left = false
    @State private var added = 0
    @FocusState private var focus: Field?
    private enum Field { case name, handle }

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
                TextField("Nom", text: $name, prompt: Text("Nom").foregroundStyle(.white.opacity(0.7)))
                    .textContentType(.name)
                    .focused($focus, equals: .name).submitLabel(.next).onSubmit { focus = .handle }
                HStack {
                    TextField("Courriel ou téléphone", text: $handle, prompt: Text("Courriel ou téléphone").foregroundStyle(.white.opacity(0.7)))
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
                        .focused($focus, equals: .handle).submitLabel(.done).onSubmit(add)
                    if Contact.isReachable(handle) {
                        Image(systemName: "checkmark.circle.fill").accessibilityLabel("Coordonnées valides")
                            .transition(Motion.popIn)
                    }
                }
                .motion(Motion.pop, value: Contact.isReachable(handle))
                if let error {
                    Label(error, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(hex: 0xFFC9C9))
                }
                Button("Ajouter ce proche", action: add).disabled(name.isEmpty || handle.isEmpty)
            } header: { Text("Ajouter un proche").note() } footer: {
                Text("Trois proches au maximum. Un nouveau proche peut recevoir une demande après une heure.").note()
            }
            .rowGlass()
            .sensoryFeedback(.success, trigger: added)
            .onChange(of: focus) { old, _ in if old == .handle { Motion.run { left = true } } }
            .onChange(of: handle) { _, new in problem = nil; if new.isEmpty { left = false } }
        }
    }

    /// L'erreur attend qu'on ait quitté le champ, et disparaît dès que la valeur est bonne.
    private var error: String? {
        if let problem { return problem }
        guard left, !handle.isEmpty, !Contact.isReachable(handle) else { return nil }
        return "Écris un courriel complet ou un numéro de téléphone."
    }

    private func add() {
        do {
            try withAnimation(Motion.reduced ? nil : Motion.move) {
                try store.addContact(name: name, handle: handle)
                name = ""; handle = ""; problem = nil; left = false
            }
            focus = nil
            added += 1
        } catch {
            Motion.run { left = true; problem = Contact.isReachable(handle) || handle.isEmpty ? error.localizedDescription : nil }
        }
    }
}
