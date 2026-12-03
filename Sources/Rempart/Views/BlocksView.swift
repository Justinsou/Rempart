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
                    column("Apps", empty: "Aucune app bloquée", count: store.apps.count) {
                        ForEach(store.apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { app in
                            BlockedAppRow(app: app)
                        }
                    }
                    column("Sites", empty: "Aucun site bloqué", count: store.sites.count) {
                        ForEach(store.sites) { SiteRow(site: $0) }
                    }
                }
            }
            .frame(maxWidth: 720)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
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
        ListRow(title: app.name,
                subtitle: store.unlockEnd(for: app.key).map { "En pause jusqu'à \(Fmt.time($0))" }) {
            AppIcon(path: path, size: 28)
        } trailing: {
            RuleButton(key: app.key, name: app.name, listed: true,
                       canRemove: store.canRemoveApp(app.bundleID),
                       onAdd: {}, onRemove: { store.toggleApp(app) })
        }
    }
}

struct SiteRow: View {
    @EnvironmentObject var store: RulesStore
    let site: BlockedSite

    var body: some View {
        ListRow(title: site.domain,
                subtitle: store.unlockEnd(for: site.key).map { "En pause jusqu'à \(Fmt.time($0))" }) {
            SiteLogo(domain: site.domain, size: 30)
        } trailing: {
            RuleButton(key: site.key, name: site.domain, listed: true,
                       canRemove: store.canRemoveSite(site.domain),
                       onAdd: {}, onRemove: { store.removeSite(site) })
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
    @State private var loading = true
    enum Kind { case apps, sites }

    private var available: [InstalledApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return apps.filter { app in
            !store.isAppListed(app.bundleID)
                && (q.isEmpty || app.searchTerms.contains { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    var body: some View {
        SheetFrame(title: "Bloquer", height: 560) {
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
                            ForEach(available) { AppRow(app: $0) }
                        }
                        .padding(.vertical, 4)
                    }
                    .overlay {
                        if loading {
                            ProgressView("Recherche des apps…")
                        } else if available.isEmpty {
                            Text("Aucune app trouvée").faded()
                        }
                    }
                } else {
                    AddSiteField()
                    Text("Suggestions").font(.caption).faded().frame(maxWidth: .infinity, alignment: .leading)
                    SuggestionChips(showListed: false)
                    Spacer()
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .modifier(BlockConfirmAlert(active: true))
        .task {
            // Les suggestions sont une liste fixe : les demander ne dit rien de toi.
            await SiteIcons.shared.prefetch(Suggestions.sites.map(\.domain))
        }
        .task {
            apps = await Task.detached(priority: .userInitiated) { InstalledApp.scan() }.value
            loading = false
        }
    }
}

struct AddSiteField: View {
    @EnvironmentObject var store: RulesStore
    @State private var input = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Adresse du site", text: $input, prompt: Text("youtube.com"))
                    .labelsHidden()
                    .glassField()
                    .onSubmit(askAdd)
                    .onChange(of: input) { error = nil }
                Button("Bloquer", action: askAdd)
                    .buttonStyle(GlassPill())
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill").font(.caption)
            }
        }
    }

    private func askAdd() {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        guard let domain = RulesStore.normalize(raw) else {
            error = "Ce n'est pas une adresse de site valide."
            return
        }
        guard !store.isSiteListed(domain) else {
            error = "\(domain) est déjà bloqué."
            return
        }
        BlockConfirm.shared.ask(toBlock: domain) {
            if store.addSite(domain) { input = "" }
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
                        if on { Image(systemName: "checkmark") }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
