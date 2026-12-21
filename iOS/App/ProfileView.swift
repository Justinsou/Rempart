import SwiftUI

/// La carte de membre en tête, la fiche en dessous. Supprimer reste tout en bas.
struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var support = SupportState.shared
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var editing = false
    @State private var linking = false
    @State private var confirmDelete = false
    @State private var deleting = false

    var body: some View {
        List {
            if let session = store.session {
                Section { card(session) }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())

                Section {
                    Button { name = session.name; editing = true } label: {
                        LabeledContent("Prénom") { HStack { Text(session.name).note(); Chevron() } }
                    }
                    .accessibilityHint("Modifier ton prénom")
                    LabeledContent("Courriel") { Text(session.email).note().lineLimit(1).truncationMode(.middle) }
                    LabeledContent("Connexion") { Text(provider(session)).note() }
                } footer: { Text("Tes proches voient ton prénom, jamais ton courriel.").note() }
                .rowGlass()

                Section {
                    Button { linking = true } label: {
                        HStack { TileLabel(String(localized: "Relier un autre appareil"), icon: "laptopcomputer.and.iphone", color: 0x2F8CF0); Spacer(); Chevron() }
                    }
                }.rowGlass()

                Section {
                    Button("Me déconnecter") { Task { await store.signOut(); dismiss() } }
                        .frame(maxWidth: .infinity).fontWeight(.semibold)
                }.rowGlass()

                Section {
                    Button(deleting ? String(localized: "Suppression…") : String(localized: "Supprimer mon compte"), role: .destructive) { confirmDelete = true }
                        .frame(maxWidth: .infinity).disabled(deleting)
                } footer: {
                    Text("Efface ton prénom, ton courriel, tes invitations et tes demandes sur le serveur. Tes blocages restent sur cet iPhone.").note()
                }
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Profil")
        .navigationBarTitleDisplayMode(.inline)
        .sheetBackground()
        .sheet(isPresented: $linking) { LinkMacView() }
        .alert("Ton prénom", isPresented: $editing) {
            TextField("Prénom", text: $name).textContentType(.givenName)
            Button("Enregistrer") { Task { do { try await store.setName(name) } catch { store.alert = error.localizedDescription } } }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Tes proches le verront dans tes demandes.") }
        .confirmationDialog("Supprimer ton compte ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer définitivement", role: .destructive) {
                deleting = true
                Task { await store.deleteAccount(); deleting = false; if store.session == nil { dismiss() } }
            }
        } message: { Text("C'est irréversible. Il faudra réinviter tes proches avec un nouveau compte.") }
    }

    /// Nacre claire, comme Nimbus. La pastille Soutien s'y ajoute après une contribution.
    private func card(_ session: CloudAccount.Session) -> some View {
        let ink = Color(hex: 0x14103A)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AppInfo.name).font(.headline)
                Spacer()
                NimbusView(mood: store.mood(.now), size: 48).accessibilityHidden(true)
            }
            Spacer(minLength: 24)
            Text(session.name.isEmpty ? String(localized: "Toi") : session.name).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text("\(store.data.contacts.filter { $0.leaving == nil }.count) proche\(store.data.contacts.count > 1 ? "s" : "") · \(store.blockedCount) blocage\(store.blockedCount > 1 ? "s" : "")")
                .font(.subheadline).opacity(0.75)
            if support.invite.thanked != nil { SupportBadge().padding(.top, 10) }
        }
        .foregroundStyle(ink)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF4E9FF), Color(hex: 0xD9ECFF), Color(hex: 0xFFE3EE)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(RadialGradient(colors: [.white.opacity(0.7), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)))
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func provider(_ s: CloudAccount.Session) -> String {
        switch s.provider {
        case "apple.com": "Apple"
        case "google.com": "Google"
        default: String(localized: "Courriel")
        }
    }
}
