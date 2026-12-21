import SwiftUI

/// Seulement ce qui est bloqué. Ajouter se fait dans une feuille.
struct BlocksView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Blocages").font(.system(size: 28, weight: .semibold))
                        Text("Ajouter est libre, retirer demande une pause.").faded()
                    }
                    Spacer()
                    Button { router.sheet = .add } label: { Label("Ajouter", systemImage: "plus") }
                        .buttonStyle(PrimaryPill(tint: Ambiance.calm.color))
                        .keyboardShortcut("n")
                }

                HStack(alignment: .top, spacing: 14) {
                    column(String(localized: "Apps"), empty: String(localized: "Aucune app bloquée"), count: store.apps.count) {
                        ForEach(store.apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { app in
                            BlockedAppRow(app: app).transition(Motion.row)
                        }
                    }
                    column(String(localized: "Sites"), empty: String(localized: "Aucun site bloqué"), count: store.sites.count) {
                        ForEach(store.sites) { SiteRow(site: $0).transition(Motion.row) }
                    }
                }
                .motion(Motion.move, value: store.apps.map(\.bundleID) + store.sites.map(\.domain))
            }
            .frame(maxWidth: 720)
            .padding(24)
            .padding(.bottom, 40)   // La dernière ligne remonte au-dessus du message « Annuler ».
            .frame(maxWidth: .infinity)
        }
        .modifier(FlashBar(active: router.sheet == nil))
    }

    private func column<Rows: View>(_ title: String, empty: String, count: Int,
                                    @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption).faded()
            if count == 0 {
                Text(empty).faded().padding(.vertical, 6)
            } else {
                rows()
            }
        }
        .glassCard()
    }
}

/// Part des règles, pas du balayage du disque : une app désinstallée reste visible.
private struct BlockedAppRow: View {
    @EnvironmentObject var store: RulesStore
    let app: BlockedApp

    var body: some View {
        let path = InstalledApp.iconPath(bundleID: app.bundleID, stored: app.path)
        let linked = store.linkedSites(app)
        ListRow(title: app.name,
                subtitle: store.unlockEnd(for: app.key).map { String(localized: "En pause jusqu'à \(Fmt.time($0))") }
                    ?? (linked.isEmpty ? nil : String(localized: "Bloque aussi \(linked.joined(separator: ", "))"))) {
            AppIcon(path: path, size: 28)
        } trailing: {
            RuleButton(key: app.key, name: app.name, listed: true,
                       canRemove: store.canRemoveApp(app.bundleID),
                       onAdd: { store.toggleApp(app) }, onRemove: { store.toggleApp(app) })
        }
    }
}

struct SiteRow: View {
    @EnvironmentObject var store: RulesStore
    let site: BlockedSite

    var body: some View {
        // Noté avant le retrait : « Annuler » remet le site où il était.
        let place = store.sites.firstIndex { $0.domain == site.domain }
        ListRow(title: site.domain,
                subtitle: store.unlockEnd(for: site.key).map { String(localized: "En pause jusqu'à \(Fmt.time($0))") }) {
            SiteLogo(domain: site.domain, size: 30)
        } trailing: {
            RuleButton(key: site.key, name: site.domain, listed: true,
                       canRemove: store.canRemoveSite(site.domain),
                       onAdd: { store.addSite(site.domain, at: place) }, onRemove: { store.removeSite(site) })
        }
    }
}

/// Ligne d'une app installée (feuille d'ajout et accueil).
struct AppRow: View {
    @EnvironmentObject var store: RulesStore
    let app: InstalledApp

    var body: some View {
        let listed = store.isAppListed(app.bundleID)
        ListRow(title: app.name) {
            AppIcon(path: InstalledApp.iconPath(bundleID: app.bundleID, stored: app.path), size: 28)
        } trailing: {
            RuleButton(key: app.blocked.key, name: app.name, listed: listed,
                       canRemove: store.canRemoveApp(app.bundleID),
                       onAdd: { store.toggleApp(app.blocked) },
                       onRemove: { store.toggleApp(app.blocked) })
        }
        .padding(.vertical, 3)
    }
}

struct AddSheet: View {
    @EnvironmentObject var store: RulesStore
    @State private var kind = Kind.apps
    @State private var apps: [InstalledApp] = []
    @State private var query = ""
    @State private var siteInput = ""
    @State private var loading = true
    enum Kind { case apps, sites }

    private var available: [InstalledApp] {
        InstalledApp.search(apps.filter { !store.isAppListed($0.bundleID) }, query)
    }

    var body: some View {
        SheetFrame(title: String(localized: "Bloquer"), height: 560) {
            VStack(spacing: 12) {
                Picker("Type", selection: $kind) {
                    Text("Apps").tag(Kind.apps)
                    Text("Sites web").tag(Kind.sites)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if kind == .apps {
                    TextField("Rechercher une app", text: $query).glassField()
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(available) { AppRow(app: $0).transition(Motion.row) }
                        }
                        .motion(Motion.move, value: store.apps.count)
                        .padding(.vertical, 12)
                    }
                    .softEdges()
                    .overlay {
                        if loading {
                            ProgressView("Recherche des apps…")
                        } else if available.isEmpty {
                            Text("Aucune app trouvée").faded()
                        }
                    }
                } else {
                    AddSiteField(input: $siteInput)
                    if siteInput.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Suggestions").font(.caption).faded().frame(maxWidth: .infinity, alignment: .leading)
                        ScrollView { SuggestionChips(showListed: false).padding(.vertical, 10) }.softEdges(10)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .modifier(FlashBar())
        .modifier(BlockConfirmAlert(active: true))
        .task {
            // Les suggestions sont une liste fixe : les demander ne dit rien de toi.
            SiteIcons.shared.request(Suggestions.sites.map(\.domain))
        }
        .task {
            apps = await Task.detached(priority: .userInitiated) { InstalledApp.scan() }.value
            loading = false
        }
    }
}

struct AddSiteField: View {
    @EnvironmentObject var store: RulesStore
    @Binding var input: String
    @State private var error: String?

    private var results: [SiteMatch] {
        SiteCatalog.search(input, excluding: store.isSiteListed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Nom ou adresse du site", text: $input, prompt: Text("youtube, crave, reddit…"))
                    .labelsHidden()
                    .glassField()
                    .onSubmit(submit)
                    .onChange(of: input) { error = nil }
                Button("Bloquer", action: submit)
                    .buttonStyle(GlassPill())
                    .disabled(results.isEmpty)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill").font(.caption)
            }
            if !input.trimmingCharacters(in: .whitespaces).isEmpty {
                let found = results
                if found.isEmpty {
                    Text("Rien à proposer. Essaie le nom du site, par exemple « crave ».")
                        .font(.caption).faded()
                } else {
                    VStack(spacing: 2) {
                        ForEach(found) { match in
                            Button { ask(match) } label: {
                                HStack(spacing: 10) {
                                    SiteLogo(domain: match.domain, size: 26)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(match.name).lineLimit(1)
                                        if match.name != match.domain {
                                            Text(match.domain).font(.caption).faded().lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    if match.guessed { Text("adresse possible").font(.caption2).faded() }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(HoverStyle())
                            .accessibilityLabel("Bloquer \(match.name)")
                        }
                    }
                    .task(id: input) {
                        // On attend la fin de la frappe : un logo n'est demandé que pour ce qui reste affiché.
                        // Une adresse devinée n'en demande jamais.
                        try? await Task.sleep(for: .milliseconds(350))
                        guard !Task.isCancelled else { return }
                        SiteIcons.shared.request(found.filter { !$0.guessed }.map(\.domain))
                    }
                }
            }
        }
    }

    /// Entrée ou « Bloquer » : le premier choix proposé.
    private func submit() {
        guard let first = results.first else {
            error = String(localized: "Je ne trouve pas ce site. Essaie son nom.")
            return
        }
        ask(first)
    }

    private func ask(_ match: SiteMatch) {
        BlockConfirm.shared.ask(toBlock: match.domain) {
            if store.addSite(match.domain) { input = "" }
        }
    }
}

struct SuggestionChips: View {
    @EnvironmentObject var store: RulesStore
    /// Pendant l'accueil, les sites choisis restent visibles et peuvent être décochés.
    var showListed: Bool

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Suggestions.sites.filter { showListed || !store.isSiteListed($0.domain) }, id: \.domain) { s in
                let on = store.isSiteListed(s.domain)
                Chip(selected: on) {
                    if on {
                        if let site = store.sites.first(where: { $0.domain == s.domain }) { store.removeSite(site) }
                    } else {
                        BlockConfirm.shared.ask(toBlock: s.name) { store.addSite(s.domain) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        SiteLogo(domain: s.domain, size: 18)
                        Text(s.name)
                        if on { Image(systemName: "checkmark").transition(Motion.popIn) }
                    }
                }
                .transition(Motion.row)
            }
        }
        .motion(Motion.move, value: store.sites.count)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
