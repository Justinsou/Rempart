import FamilyControls
import SwiftUI

struct BlocksView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            List { BlockSections() }
                .navigationTitle("Blocages")
                .moodBackground()
        }
    }
}

/// Apps et sites. Sert aussi pendant l'accueil.
struct BlockSections: View {
    @EnvironmentObject var store: AppStore
    @State private var picking = false
    @State private var draft = FamilyActivitySelection()
    @State private var query = ""

    var body: some View {
        Section {
            ForEach(Array(store.selection.categoryTokens), id: \.self) { Label($0) }
            ForEach(Array(store.selection.applicationTokens), id: \.self) { Label($0) }
            ForEach(Array(store.selection.webDomainTokens), id: \.self) { Label($0) }
            Button { draft = store.selection; picking = true } label: { Label("Choisir des apps", systemImage: "plus.circle.fill") }
        } header: { Text("Apps").note() } footer: {
            Text("La liste vient d'iOS. \(AppInfo.name) ne sait pas quelles apps tu choisis.").note()
        }
        .rowGlass()
        .familyActivityPicker(isPresented: $picking, selection: $draft)
        .onChange(of: picking) { _, open in if !open, draft != store.selection { store.save(draft) } }

        Section {
            TextField("Site", text: $query, prompt: Text("YouTube, reddit.com…").foregroundStyle(.white.opacity(0.7)))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch)
            ForEach(SiteCatalog.search(query, limit: 5) { store.data.sites.contains($0) }) { match in
                Button { store.addSite(match.domain); query = "" } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(match.name)
                            if match.name != match.domain { Text(match.domain).font(.caption).opacity(0.8) }
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Bloquer \(match.name)")
            }
            ForEach(store.data.sites, id: \.self) { site in
                HStack {
                    Text(site)
                    Spacer()
                    Button { store.removeSite(site) } label: {
                        Image(systemName: store.data.canLoosen(.now) ? "minus.circle.fill" : "lock.fill").frame(width: 44, height: 32)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.data.canLoosen(.now) ? "Retirer \(site)" : "\(site) est verrouillé")
                }
            }
        } header: { Text("Sites").note() }
        .rowGlass()
    }
}
