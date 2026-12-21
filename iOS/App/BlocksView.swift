import FamilyControls
import SwiftUI

struct BlocksView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        NavigationStack {
            List {
                Intro(text: String(localized: "Ce qui est bloqué sur cet iPhone. Ajouter est libre ; retirer demande une pause accordée par un proche."))
                BlockSections()
            }
                .navigationTitle("Blocages")
                .settingsButton()
                .moodBackground()
                .modifier(FlashBar())
        }
    }
}

/// Apps et sites. Sert aussi pendant l'accueil.
struct BlockSections: View {
    @EnvironmentObject var store: AppStore
    @State private var picking = false
    @State private var draft = FamilyActivitySelection()
    @State private var query = ""
    @State private var confirming: SiteMatch?
    @State private var locked: String?
    /// Lien entre app et site, qu'iOS ne fait pas seul : il ne dit pas quelles apps sont choisies.
    @State private var appFor: SiteMatch?
    @State private var askSites = false

    var body: some View {
        Section {
            ForEach(Array(store.selection.categoryTokens), id: \.self) { Label($0) }
            ForEach(Array(store.selection.applicationTokens), id: \.self) { Label($0) }
            ForEach(Array(store.selection.webDomainTokens), id: \.self) { Label($0) }
            if let app = appFor {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(app.name) a aussi une app. Coche-la dans la liste d'iOS pour la bloquer aussi.")
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Choisir l'app") { draft = store.selection; picking = true }.buttonStyle(.borderless).bold()
                        Spacer()
                        Button("Plus tard") { Motion.run { appFor = nil } }.buttonStyle(.borderless)
                    }
                    .frame(minHeight: 44)
                }
                .transition(Motion.rise)
            }
            if askSites, !siteChoices.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Bloque aussi leurs sites, sinon elles s'ouvrent dans un navigateur.")
                        .fixedSize(horizontal: false, vertical: true)
                    chips(siteChoices, size: 22)
                        .listRowInsets(EdgeInsets())
                    Button("Terminé") { Motion.run { askSites = false } }.buttonStyle(.borderless).frame(minHeight: 44)
                }
                .transition(Motion.rise)
            }
            Button { draft = store.selection; picking = true } label: { Label("Choisir des apps", systemImage: "plus.circle.fill") }
        } header: { Text("Apps").note() } footer: {
            Text("La liste vient d'iOS. \(AppInfo.name) ne sait pas quelles apps tu choisis.").note()
        }
        .rowGlass()
        .familyActivityPicker(isPresented: $picking, selection: $draft)
        .onChange(of: picking) { _, open in
            guard !open else { return }
            appFor = nil
            guard draft != store.selection else { return }
            let more = draft.applicationTokens.subtracting(store.selection.applicationTokens)
            store.save(draft)
            if !more.isEmpty { Motion.run { askSites = true } }
        }

        Section {
            TextField("Site", text: $query, prompt: Text("YouTube, reddit.com…").foregroundStyle(.white.opacity(0.7)))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch)
            if query.isEmpty, !suggestions.isEmpty {
                chips(suggestions, size: 22)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            ForEach(SiteCatalog.search(query, limit: 5) { store.data.sites.contains($0) }) { match in
                Button { choose(match) } label: {
                    HStack(spacing: 12) {
                        SiteLogo(domain: match.domain, size: 30)
                        VStack(alignment: .leading) {
                            Text(match.name)
                            if match.name != match.domain { Text(match.domain).font(.caption).opacity(0.8) }
                            if match.guessed { Text("Adresse possible").font(.caption).opacity(0.8) }
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill")
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Bloquer \(match.name)")
            }
            ForEach(store.data.sites, id: \.self) { site in
                HStack(spacing: 12) {
                    SiteLogo(domain: site, size: 30)
                    Text(site)
                    Spacer()
                    Button {
                        if store.data.canLoosen(.now) { remove(site) } else { locked = site }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: store.data.canLoosen(.now) ? "minus.circle.fill" : "lock.fill")
                                .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                            Text(store.data.canLoosen(.now) ? "Retirer" : "Verrouillé")
                        }
                            .font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(store.data.canLoosen(.now) ? "Retirer \(site)" : "\(site) est verrouillé")
                }
            }
        } header: { Text("Sites").note() }
        .rowGlass()
        .alert("Bloquer \(confirming?.name ?? "") ?", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
               presenting: confirming) { match in
            Button("Bloquer") { add(match) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in Text("Pour le retirer ensuite, il faudra qu'un proche t'accorde une pause.") }
        .alert("\(locked ?? "") est verrouillé", isPresented: Binding(get: { locked != nil }, set: { if !$0 { locked = nil } })) {
            Button("Demander une pause") { store.tab = .pause }
            Button("Garder bloqué", role: .cancel) {}
        } message: { Text("Pour le retirer, il faut qu'un proche t'accorde une pause.") }
    }

    private var suggestions: [SiteMatch] {
        Array(Suggestions.sites.filter { !store.data.sites.contains($0.domain) }.prefix(8))
            .map { SiteMatch(name: $0.name, domain: $0.domain, guessed: false) }
    }

    /// Sites des apps les plus courantes, pour suivre le choix d'apps.
    private var siteChoices: [SiteMatch] {
        Suggestions.sites.filter { AppSites.phoneApps.contains($0.domain) && !store.data.sites.contains($0.domain) }
            .map { SiteMatch(name: $0.name, domain: $0.domain, guessed: false) }
    }

    private func chips(_ list: [SiteMatch], size: CGFloat) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(list) { s in
                    Button { choose(s) } label: {
                        HStack(spacing: 8) { SiteLogo(domain: s.domain, size: size); Text(s.name) }.font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14).frame(minHeight: 44)
                            .background(.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Bloquer \(s.name)")
                }
            }
            .padding(.horizontal, 20)
        }
        // Les suggestions s'effacent aux bords : on voit que ça continue.
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                     .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
    }

    /// Pendant l'accueil, on peut encore retirer : rien à confirmer. Ensuite, un faux toucher coûterait une pause.
    private func choose(_ match: SiteMatch) {
        if store.data.canLoosen(.now) { add(match) } else { confirming = match }
    }

    private func add(_ match: SiteMatch) {
        Motion.run { store.addSite(match.domain); query = "" }
        guard store.data.sites.contains(match.domain) else { return }
        Flash.shared.blocked(match.name)
        if AppSites.phoneApps.contains(match.domain), !askSites { Motion.run { appFor = match } }
    }

    private func remove(_ site: String) {
        let place = store.data.sites.firstIndex(of: site)
        Motion.run { store.removeSite(site) }
        guard !store.data.sites.contains(site) else { return }
        Flash.shared.removed(site) { Motion.run { store.addSite(site, at: place) } }
    }
}
