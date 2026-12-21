import SwiftUI
import AppKit

enum Fmt {
    /// La langue choisie pour l'app (réglage du Mac ou de l'app) : dates et heures suivent.
    static let locale = Locale(identifier: Bundle.main.preferredLocalizations.first == "en" ? "en_CA" : "fr_CA")

    static func time(_ d: Date) -> String {
        d.formatted(.dateTime.hour().minute().locale(locale))
    }
    static func day(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return String(localized: "Aujourd'hui") }
        if cal.isDateInYesterday(d) { return String(localized: "Hier") }
        return d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)).capitalizedFirst
    }
    /// Compte à rebours : 39:59 ou 1:05:00.
    static func clock(_ seconds: TimeInterval) -> String {
        let t = max(0, Int(seconds))
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }
    static func apps(_ n: Int) -> String { n == 1 ? String(localized: "1 app") : String(localized: "\(n) apps") }
    static func sites(_ n: Int) -> String { n == 1 ? String(localized: "1 site") : String(localized: "\(n) sites") }
    static func blocks(_ n: Int) -> String { n == 1 ? String(localized: "1 blocage") : String(localized: "\(n) blocages") }
    static func settings(_ n: Int) -> String {
        n == 1 ? String(localized: "1 réglage à compléter") : String(localized: "\(n) réglages à compléter")
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Symbole blanc sur pastille colorée, comme dans Réglages Système.
struct SymbolTile: View {
    let symbol: String
    var color: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Initiale colorée (proches, sites). Aucune requête réseau pour des favicons.
struct Monogram: View {
    let text: String
    var size: CGFloat = 28
    var circle = false

    private static let palette: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .teal, .brown]
    private var color: Color {
        // Somme des caractères : la couleur reste la même d'un lancement à l'autre.
        Self.palette[text.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.palette.count]
    }

    var body: some View {
        Text(text.prefix(1).uppercased())
            .font(.system(size: size * 0.48, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * (circle ? 0.5 : 0.22), style: .continuous))
            .accessibilityHidden(true)
    }
}

struct AppIcon: View {
    let path: String?
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let path {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
            } else {
                Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Logo d'un site, seul, sans fond.
/// Les initiales s'affichent le temps qu'il arrive, ou s'il n'existe pas.
struct SiteLogo: View {
    let domain: String
    var size: CGFloat = 28
    @ObservedObject private var icons = SiteIcons.shared

    var body: some View {
        let image = icons.image(for: domain)
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                    .accessibilityHidden(true)
            } else {
                Monogram(text: domain, size: size)
            }
        }
        .frame(width: size, height: size)
        .fading(Motion.enter, value: image != nil)
    }
}

/// Icône d'un élément bloqué à partir de sa clé « app:… » ou « site:… ».
struct ItemIcon: View {
    @EnvironmentObject var store: RulesStore
    let key: String
    var size: CGFloat = 24

    var body: some View {
        if key.hasPrefix("app:") {
            let id = String(key.dropFirst(4))
            AppIcon(path: InstalledApp.iconPath(bundleID: id, stored: store.apps.first { $0.bundleID == id }?.path),
                    size: size)
        } else {
            SiteLogo(domain: String(key.dropFirst(5)), size: size)
        }
    }
}

/// Ligne standard : icône, titre, sous-titre, contrôle à droite.
struct ListRow<Icon: View, Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var icon: Icon
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        // « .secondary » est trop pâle sur les fonds colorés.
                        .foregroundStyle(.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .fading(Motion.enter, value: subtitle)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

@MainActor
final class BlockConfirm: ObservableObject {
    static let shared = BlockConfirm()
    @Published var isPresented = false
    @Published private(set) var title = ""
    private var name = ""
    private var onConfirm: (() -> Void)?

    func ask(toBlock name: String, confirm: @escaping () -> Void) {
        // Pendant la configuration initiale le retrait est libre : rien à confirmer.
        // (Une alerte ne pourrait d'ailleurs pas s'afficher par-dessus la feuille d'accueil.)
        guard RulesStore.shared.onboarded else { return confirm() }
        self.name = name
        title = "Bloquer \(name) ?"
        onConfirm = confirm
        isPresented = true
    }

    func confirm() {
        let action = onConfirm
        onConfirm = nil
        let store = RulesStore.shared
        let before = store.apps.count + store.sites.count
        action?()
        // Seulement si c'est vraiment entré dans la liste.
        if store.apps.count + store.sites.count > before { Flash.shared.blocked(name) }
    }

    func cancel() { onConfirm = nil }
}

/// Bloquer, retirer, ou cadenas (qui mène à la demande de pause).
struct RuleButton: View {
    let key: String                 // "app:..." ou "site:..."
    let name: String
    let listed: Bool
    let canRemove: Bool
    let onAdd: () -> Void
    let onRemove: () -> Void

    var body: some View {
        if !listed {
            Button("Bloquer") { BlockConfirm.shared.ask(toBlock: name, confirm: onAdd) }
                .buttonStyle(GlassPill(small: true))
                .accessibilityLabel("Bloquer \(name)")
        } else if canRemove {
            Button("Retirer") {
                onRemove()
                if RulesStore.shared.onboarded { Flash.shared.removed(name, undo: onAdd) }
            }
                .buttonStyle(GlassPill(small: true))
                .accessibilityLabel("Retirer \(name)")
        } else {
            Button {
                AppRouter.shared.preselect = [key]
                AppRouter.shared.showMain(tab: .unlock)
            } label: {
                Image(systemName: "lock.fill").frame(width: 26, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(HoverStyle(radius: 7))
            .faded()
            .help("Verrouillé. Pour le retirer, demande d'abord une pause à un proche.")
            .accessibilityLabel("\(name) est verrouillé")
            .accessibilityHint("Ouvre Pauses pour demander à un proche.")
        }
    }
}

/// Alerte de confirmation avant de bloquer. Posée aussi sur la feuille d'ajout,
/// car une alerte de la fenêtre ne s'affiche pas par-dessus une feuille.
struct BlockConfirmAlert: ViewModifier {
    let active: Bool
    @ObservedObject private var confirm = BlockConfirm.shared

    func body(content: Content) -> some View {
        content.alert(confirm.title, isPresented: Binding(
            get: { active && confirm.isPresented },
            set: { if !$0 { confirm.isPresented = false } })) {
            Button("Bloquer") { confirm.confirm() }
            Button("Annuler", role: .cancel) { confirm.cancel() }
        } message: {
            Text("Pour le retirer ensuite, il faudra qu'un proche t'accorde une pause.")
        }
    }
}
