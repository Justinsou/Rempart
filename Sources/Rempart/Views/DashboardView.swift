import SwiftUI

/// L'accueil de l'iPhone : Nimbus, un titre, une phrase, et une seule action en bas.
struct DashboardView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @EnvironmentObject var health: SystemHealth
    @ObservedObject private var support = SupportState.shared

    private var inviteSupport: Bool {
        SupportPage.url != nil && mood == .calm && blocked > 0 && support.invite.isDue(store.now)
    }
    private var blocked: Int { store.apps.count + store.sites.count }

    private var mood: MascotMood {
        if !store.activeSessions.isEmpty { return .pause }
        if !health.critical.isEmpty { return .broken }
        return store.pendingRequests.isEmpty ? .calm : .waiting
    }

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: 14) {
                    Spacer(minLength: 0)
                    Nimbus(mood: mood, size: 200)
                    // Le même Nimbus change d'humeur ; seul le texte en dessous est remplacé.
                    ZStack(alignment: .top) {
                        VStack(spacing: 10) { content }.id(mood).transition(Motion.swap)
                    }
                    Spacer(minLength: 0)
                    if inviteSupport { SupportCard().transition(Motion.rise) }
                    footer
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 24).padding(.bottom, 12)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
                .fading(Motion.scene, value: mood)
                .motion(Motion.move, value: inviteSupport)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ZStack { button.id(mood).transition(.opacity) }
                .frame(maxWidth: 360)
                .padding(.horizontal, 24).padding(.bottom, 22)
                .frame(maxWidth: .infinity)
                .fading(Motion.enter, value: mood)
        }
    }

    @ViewBuilder private var content: some View {
        switch mood {
        case .pause:
            let session = store.activeSessions[0]
            title(String(localized: "En pause"))
            Text(Fmt.clock(session.end.timeIntervalSince(store.now)))
                .font(.system(size: 64, weight: .semibold, design: .rounded).monospacedDigit())
                .contentTransition(Motion.reduced ? .identity : .numericText(countsDown: true))
                .motion(.snappy(duration: 0.3), value: Int(session.end.timeIntervalSince(store.now)))
                .accessibilityLabel("Temps restant \(Fmt.clock(session.end.timeIntervalSince(store.now)))")
            Text("\(session.items.map(store.name(for:)).joined(separator: ", ")) · le blocage revient à \(Fmt.time(session.end)).")
                .faded().multilineTextAlignment(.center)
            if let by = Approval(reason: session.reason).by {
                Text(String(localized: "Accordée par \(by.replacingOccurrences(of: "Approuvé par ", with: ""))")).font(.callout).faded()
            }
        case .waiting:
            title(String(localized: "Demande en attente"))
            if let r = store.pendingRequests.first {
                Text(String(localized: "\(r.contactName) a reçu ta demande. Sans réponse, elle expire à \(Fmt.time(r.created.addingTimeInterval(RulesStore.requestLifetime))).").tied)
                    .faded().multilineTextAlignment(.center)
            }
        case .broken:
            title(String(localized: "Protection incomplète"))
            if let problem = health.critical.first {
                Text("\(problem.title) : \(problem.detail)").faded()
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        default:
            title(blocked == 0 ? String(localized: "Rien n'est bloqué") : String(localized: "Protégé"))
            Text(blocked == 0 ? String(localized: "Choisis les apps et les sites qui te prennent trop de temps.").tied
                 : "\(Fmt.blocks(blocked)) · \(ready)")
                .faded().multilineTextAlignment(.center)
        }
    }

    /// « Camille et Léo sont prêts ».
    private var ready: String {
        let names = store.eligibleContacts.map(\.name)
        switch names.count {
        case 0: return String(localized: "aucun proche")
        case 1: return String(localized: "\(names[0]) garde la clé")
        default: return names.dropLast().joined(separator: ", ") + String(localized: " et \(names.last!) gardent la clé")
        }
    }

    @ViewBuilder private var button: some View {
        switch mood {
        case .pause:
            Button("Rebloquer maintenant") { store.activeSessions.forEach(store.endSession) }.buttonStyle(BigButton())
        case .waiting:
            Button("Voir la demande") { router.tab = .unlock }.buttonStyle(BigButton())
        case .broken:
            if let fix = health.critical.first?.fix {
                Button(HealthSheet.buttonTitle(fix)) { health.apply(fix) }.buttonStyle(BigButton())
            }
        default:
            if blocked == 0 { Button("Choisir quoi bloquer") { router.tab = .blocks }.buttonStyle(BigButton()) }
            else { Button("Demander une pause") { router.tab = .unlock }.buttonStyle(BigButton()) }
        }
    }

    private func title(_ text: String) -> some View {
        Text(text.tied)
            .font(.system(size: 34, weight: .bold))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    /// Discret : les petits réglages ne volent pas la vedette.
    @ViewBuilder private var footer: some View {
        let rest = health.problems.count - (mood == .broken ? 1 : 0)
        if rest > 0 {
            Button { router.sheet = .health } label: {
                Label(Fmt.settings(rest), systemImage: "exclamationmark.circle")
            }
            .buttonStyle(GlassPill(small: true))
        }
    }
}

/// Sépare « Approuvé par X — « message » » en deux informations.
struct Approval {
    let by: String?
    let message: String

    init(reason: String) {
        if reason.hasPrefix("Approuvé par "), let r = reason.range(of: " — « "), reason.hasSuffix(" »") {
            by = String(reason[..<r.lowerBound])
            message = String(reason[r.upperBound...].dropLast(2))
        } else {
            by = nil
            message = reason
        }
    }
}

/// Le détail de la chaîne de protection, à la demande.
struct HealthSheet: View {
    @ObservedObject var health: SystemHealth

    var body: some View {
        SheetFrame(title: String(localized: "État de la protection")) {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(health.checks.sorted { rank($0) < rank($1) }) { check in
                        ListRow(title: check.title, subtitle: check.detail) {
                            Image(systemName: symbol(check.state))
                                .font(.system(size: 16))
                                .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                                .motion(Motion.enter, value: check.state)
                                .frame(width: 22)
                                .accessibilityLabel(name(check.state))
                        } trailing: {
                            if let fix = check.fix {
                                Button(Self.buttonTitle(fix)) { health.apply(fix) }
                                    .buttonStyle(GlassPill(small: true))
                            }
                        }
                        .glassCard(radius: 14)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
            .softEdges()
        }
        .onAppear { health.refresh() }
    }

    private func rank(_ c: SystemHealth.Check) -> Int {
        switch c.state { case .problem: 0; case .unknown: 1; case .ok: 2 }
    }
    private func symbol(_ s: SystemHealth.State) -> String {
        switch s {
        case .ok: "checkmark.circle.fill"
        case .problem: "exclamationmark.triangle.fill"
        case .unknown: "circle.dashed"
        }
    }
    private func name(_ s: SystemHealth.State) -> String {
        switch s {
        case .ok: String(localized: "En ordre")
        case .problem: String(localized: "À corriger")
        case .unknown: String(localized: "Non vérifié")
        }
    }
    static func buttonTitle(_ fix: SystemHealth.Check.Fix) -> String {
        switch fix {
        case .installHelper: String(localized: "Installer…")
        case .addContact: String(localized: "Ajouter un proche")
        case .profile: String(localized: "Compléter…")
        case .fullDiskAccess, .automation: String(localized: "Ouvrir Réglages…")
        case .loginItem: String(localized: "Activer")
        }
    }
}
