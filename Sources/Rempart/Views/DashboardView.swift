import SwiftUI
import Charts

/// Une seule chose à regarder : où tu en es, et l'action qui va avec.
struct DashboardView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @EnvironmentObject var health: SystemHealth
    @ObservedObject private var support = SupportState.shared

    private var inviteSupport: Bool {
        SupportPage.url != nil && MascotMood.current == .calm && support.invite.isDue(store.now)
    }

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: inviteSupport ? 14 : 24) {
                    Spacer(minLength: inviteSupport ? 0 : 12)
                    hero
                    Spacer(minLength: inviteSupport ? 0 : 12)
                    HStack(alignment: .top, spacing: 14) {
                        AttemptsCard()
                        ContactCard()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if inviteSupport { SupportCard() }
                    footer
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 24).padding(.bottom, 20)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
                .fading(Motion.scene, value: mood)
                .motion(Motion.move, value: inviteSupport)
            }
        }
    }

    private var mood: MascotMood {
        if !store.activeSessions.isEmpty { return .pause }
        if !health.critical.isEmpty { return .broken }
        return store.pendingRequests.isEmpty ? .calm : .waiting
    }

    /// Le même Nimbus change d'humeur ; seul le texte en dessous est remplacé.
    private var hero: some View {
        VStack(spacing: mood == .pause ? 6 : 10) {
            Nimbus(mood: mood, size: mood == .pause ? 120 : 170)
            ZStack(alignment: .top) {
                if !store.activeSessions.isEmpty {
                    pauseHero.transition(Motion.swap)
                } else if let problem = health.critical.first {
                    brokenHero(problem).transition(Motion.swap)
                } else if let request = store.pendingRequests.first {
                    waitingHero(request).transition(Motion.swap)
                } else {
                    calmHero.transition(Motion.swap)
                }
            }
        }
    }

    private var calmHero: some View {
        VStack(spacing: 10) {
            title("Tu es protégé")
            Text("\(Fmt.plural(store.apps.count, "app")) et \(Fmt.plural(store.sites.count, "site")) tenus à distance")
                .faded()
            Button("Demander une pause") { router.tab = .unlock }
                .buttonStyle(PrimaryPill(tint: Ambiance.calm.color))
                .padding(.top, 8)
        }
    }

    private var pauseHero: some View {
        let sessions = store.activeSessions
        let session = sessions[0]
        let approval = Approval(reason: session.reason)
        return VStack(spacing: 6) {
            Label(approval.by.map { "Pause \($0.replacingOccurrences(of: "Approuvé", with: "accordée"))" } ?? "Pause en cours",
                  systemImage: "pause.circle.fill")
                .faded()
            Text(Fmt.clock(session.end.timeIntervalSince(store.now)))
                .font(.system(size: 76, weight: .semibold, design: .rounded).monospacedDigit())
                .contentTransition(Motion.reduced ? .identity : .numericText(countsDown: true))
                .motion(.snappy(duration: 0.3), value: Int(session.end.timeIntervalSince(store.now)))
                .accessibilityLabel("Temps restant \(Fmt.clock(session.end.timeIntervalSince(store.now)))")
            Text("\(session.items.map(store.name(for:)).joined(separator: ", ")) · jusqu'à \(Fmt.time(session.end))")
                .faded()
                .multilineTextAlignment(.center)
            Button("Rebloquer maintenant") { sessions.forEach(store.endSession) }
                .buttonStyle(PrimaryPill(tint: Ambiance.pause.color))
                .padding(.top, 12)
            if sessions.count > 1 {
                Text("\(sessions.count) pauses en cours").font(.caption).faded()
            }
        }
    }

    private func brokenHero(_ problem: SystemHealth.Check) -> some View {
        VStack(spacing: 10) {
            title("Protection incomplète")
            Text("\(problem.title) : \(problem.detail)")
                .faded()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let fix = problem.fix {
                Button(HealthSheet.buttonTitle(fix)) { health.apply(fix) }
                    .buttonStyle(PrimaryPill(tint: Ambiance.broken.color))
                    .padding(.top, 8)
            }
        }
    }

    private func waitingHero(_ r: ApprovalRequest) -> some View {
        VStack(spacing: 10) {
            title("En attente de \(r.contactName)")
            Text("Demande envoyée à \(Fmt.time(r.created)) pour \(r.items.map(store.name(for:)).joined(separator: ", "))")
                .faded()
                .multilineTextAlignment(.center)
            Button("Voir la demande") { router.tab = .unlock }
                .buttonStyle(PrimaryPill(tint: Ambiance.waiting.color))
                .padding(.top, 8)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text.tied)
            .font(.system(size: 36, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.top, 6)
    }

    /// Discret : les petits réglages ne volent pas la vedette.
    private var footer: some View {
        let rest = health.problems.count - (store.activeSessions.isEmpty && !health.critical.isEmpty ? 1 : 0)
        return Button {
            router.sheet = .health
        } label: {
            Label(rest > 0 ? "\(Fmt.plural(rest, "réglage")) à compléter" : "État de la protection",
                  systemImage: rest > 0 ? "exclamationmark.circle" : "checkmark.circle")
        }
        .buttonStyle(GlassPill(small: true))
    }
}

private struct AttemptsCard: View {
    @EnvironmentObject var store: RulesStore

    var body: some View {
        let days = store.lastDays(7)
        let today = days.last?.count ?? 0
        let delta = today - (days.dropLast().last?.count ?? 0)
        VStack(alignment: .leading, spacing: 4) {
            Text("Tentatives aujourd'hui").font(.caption).faded()
            Text("\(today)").font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
                .contentTransition(Motion.reduced ? .identity : .numericText(value: Double(today)))
            Chart(days) { d in
                BarMark(x: .value("Jour", d.date, unit: .day),
                        y: .value("Tentatives", d.count),
                        width: .ratio(0.6))
                    .foregroundStyle(Color.white.opacity(Calendar.current.isDate(d.date, inSameDayAs: store.now) ? 1 : 0.4))
                    .cornerRadius(2)
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .frame(height: 30)
            Text(delta == 0 ? "Autant qu'hier" : "\(abs(delta)) de \(delta > 0 ? "plus" : "moins") qu'hier")
                .font(.caption).faded()
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
        .motion(Motion.move, value: today)
    }
}

private struct ContactCard: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter

    private var lastPause: String {
        guard let e = store.journal.first else { return "Aucune pause pour l'instant" }
        let f = RelativeDateTimeFormatter()
        f.locale = Fmt.locale
        return "Dernière pause \(f.localizedString(for: e.date, relativeTo: store.now))"
    }

    var body: some View {
        let names = store.eligibleContacts.map(\.name)
        Button { router.tab = .circle } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(names.count > 1 ? "Tes proches" : "Ton proche").font(.caption).faded()
                Text(names.isEmpty ? "Personne" : names.joined(separator: ", "))
                    .font(.system(size: 20, weight: .semibold))
                    .lineLimit(2)
                Spacer(minLength: 0)
                Text(lastPause).font(.caption).faded()
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .glassCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle(radius: 18))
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
        SheetFrame(title: "État de la protection") {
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
        case .ok: "En ordre"
        case .problem: "À corriger"
        case .unknown: "Non vérifié"
        }
    }
    static func buttonTitle(_ fix: SystemHealth.Check.Fix) -> String {
        switch fix {
        case .installHelper: "Installer…"
        case .addContact: "Ajouter un proche"
        case .profile: "Compléter…"
        case .fullDiskAccess, .automation: "Ouvrir Réglages…"
        case .loginItem: "Activer"
        }
    }
}
