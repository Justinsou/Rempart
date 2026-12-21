import SwiftUI

/// Demander une pause à un proche, puis attendre sa réponse. Même écran que sur iPhone.
/// Une demande va à une seule personne. Sans réponse, on la refait à quelqu'un d'autre.
struct UnlockView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @State private var selected = Set<String>()
    /// La plus courte par défaut : demander plus long doit être un choix.
    @State private var length = PauseDuration.quarter
    @State private var message = ""
    @State private var contactID: UUID?
    @State private var sending = false
    @State private var problem: String?
    @State private var feedback: String?

    private var items: [(key: String, name: String)] {
        store.apps.map { ($0.key, $0.name) } + store.sites.map { ($0.key, $0.domain) }
    }
    /// Sélection limitée aux éléments encore dans les listes.
    private var chosen: [String] { items.map(\.key).filter(selected.contains) }
    private var contacts: [TrustedContact] { store.eligibleContacts }
    private var target: TrustedContact? { contacts.first { $0.id == contactID } ?? contacts.first }
    private var reason: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Formulaire, demande envoyée, ou pause : l'écran passe de l'un à l'autre.
    private var phase: Int {
        !store.activeSessions.isEmpty ? 2 : store.pendingRequests.isEmpty ? 0 : 1
    }

    var body: some View {
        Group {
            if items.isEmpty {
                empty(String(localized: "Rien à débloquer"), String(localized: "Tu n'as encore rien bloqué."), String(localized: "Choisir quoi bloquer")) { router.tab = .blocks }
            } else if contacts.isEmpty {
                empty(String(localized: "Ajoute d'abord un proche"), String(localized: "Seul un proche peut t'accorder une pause."), String(localized: "Ajouter un proche")) {
                    router.tab = .circle
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        switch phase {
                        case 2: paused
                        case 1: if let r = store.pendingRequests.first { pending(r) }
                        default: form
                        }
                    }
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) { ZStack { action }.fading(Motion.enter, value: phase) }
                .motion(Motion.move, value: phase)
            }
        }
        .onAppear { applyPreselect() }
        .onChange(of: router.preselect) { applyPreselect() }
        .onChange(of: phase) { problem = nil; feedback = nil }
    }

    private func empty(_ title: String, _ detail: String, _ action: String, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Nimbus(mood: .calm, size: 150)
            Text(title.tied).font(.system(size: 28, weight: .semibold)).padding(.top, 6)
            Text(detail).faded()
            Button(action, action: perform).buttonStyle(BigButton()).frame(width: 260).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Demander

    @ViewBuilder private var form: some View {
        if let last = recentAnswer { answered(last) }

        VStack(alignment: .leading, spacing: 4) {
            Text("Pauses").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text("Un proche accepte ou refuse. À la fin, tout se rebloque seul.").faded()
        }

        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(String(localized: "Quoi débloquer ?"))
            FlowLayout(spacing: 8) {
                ForEach(items, id: \.key) { item in
                    let on = selected.contains(item.key)
                    Chip(selected: on) {
                        if on { selected.remove(item.key) } else { selected.insert(item.key) }
                    } label: {
                        HStack(spacing: 6) { ItemIcon(key: item.key, size: 18); Text(item.name) }
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(String(localized: "Combien de temps ?"))
            Dial(length: $length)
        }

        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(String(localized: "Demander à"))
            VStack(spacing: 8) {
                ForEach(contacts) { c in
                    ContactChoice(contact: c, selected: c.id == target?.id) { contactID = c.id }
                }
            }
        }

        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Pourquoi ?")
            ReasonBox(text: $message, placeholder: String(localized: "Ex. : soirée film avec des amis, je peux avoir Apple TV ?"))
                .accessibilityLabel("Pourquoi cette pause ?")
                .accessibilityHint("Obligatoire. \(target?.name ?? "Ton proche") lira cette phrase.")
            Text("\(target?.name ?? "Ton proche") lira cette phrase.").font(.caption).faded()
        }

        Button { router.sheet = .history } label: { Label("Historique", systemImage: "clock.arrow.circlepath") }
            .buttonStyle(GlassPill(small: true))
            .frame(maxWidth: .infinity)
    }

    /// La dernière réponse, si elle date de moins d'une heure : refusée ou sans réponse.
    private var recentAnswer: ApprovalRequest? {
        guard let r = store.requests.first, r.status == .denied || r.status == .expired,
              store.now.timeIntervalSince(r.created) < 3600 else { return nil }
        return r
    }

    /// Refusée ou sans réponse : on redemande, au même ou à quelqu'un d'autre.
    private func answered(_ r: ApprovalRequest) -> some View {
        let others = contacts.filter { $0.handle != r.replyTopic }
        return VStack(alignment: .leading, spacing: 10) {
            Text(r.status == .denied ? "\(r.contactName) a dit non cette fois-ci." : "\(r.contactName) n'a pas répondu à temps.")
                .font(.headline)
            Text("« \(r.message) » · \(ApprovalService.format(r.minutes))").font(.callout).faded()
            HStack(spacing: 8) {
                ForEach(others) { c in
                    Button("Demander à \(c.name)") { again(r, to: c) }.buttonStyle(GlassPill(small: true))
                }
                if r.status == .expired, let c = contacts.first(where: { $0.handle == r.replyTopic }) {
                    Button("Redemander à \(c.name)") { again(r, to: c) }.buttonStyle(GlassPill(small: true))
                }
                Spacer()
                Button("Masquer") { store.deleteRequest(r.id) }.buttonStyle(GlassPill(small: true))
            }
        }
        .padding(16)
        .group(radius: 20, opacity: 0.14)
        .accessibilityElement(children: .contain)
    }

    // MARK: Attendre

    @ViewBuilder private func pending(_ r: ApprovalRequest) -> some View {
        let expires = r.created.addingTimeInterval(RulesStore.requestLifetime)
        VStack(spacing: 10) {
            Nimbus(mood: .waiting, size: 150)
            Text(String(localized: "Demande envoyée à \(r.contactName)").tied).font(.system(size: 24, weight: .semibold))
                .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text("\(r.items.map(store.name(for:)).joined(separator: ", ")) · \(ApprovalService.format(r.minutes)) · « \(r.message) »")
                .multilineTextAlignment(.center).faded()
            Text("Sans réponse, elle expire à \(Fmt.time(expires)).").font(.callout).faded()
            if let feedback { Text(feedback).font(.callout).transition(Motion.rise) }
        }
        .frame(maxWidth: .infinity)
        .fading(Motion.enter, value: feedback)

        RowGroup {
            ForEach(contacts.filter { $0.handle != r.replyTopic }) { c in
                Button { again(r, to: c) } label: {
                    HStack(spacing: 12) {
                        Avatar(name: c.name, size: 32)
                        Text("Demander plutôt à \(c.name)")
                        Spacer()
                        Image(systemName: "arrow.uturn.right").accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(HoverStyle(radius: 12))
                .help("Annule la demande à \(r.contactName) et l'envoie à \(c.name).")
                RowDivider(inset: 56)
            }
            Button { feedback = ApprovalService.shared.checkNow(r) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.clockwise").frame(width: 32).accessibilityHidden(true)
                    Text("Vérifier la réponse maintenant")
                    Spacer()
                }
                .padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(HoverStyle(radius: 12))
            RowDivider(inset: 56)
            Button { Motion.run { store.cancelRequest(r.id) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "xmark.circle.fill").frame(width: 32).accessibilityHidden(true)
                    Text("Annuler la demande")
                    Spacer()
                }
                .foregroundStyle(Color(hex: 0xFFC9C9))
                .padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(HoverStyle(radius: 12))
        }
    }

    // MARK: En pause

    @ViewBuilder private var paused: some View {
        let sessions = store.activeSessions
        VStack(spacing: 10) {
            Nimbus(mood: .pause, size: 150)
            if let last = sessions.map(\.end).max() {
                Text("Ta pause finit à \(Fmt.time(last)).").font(.system(size: 22, weight: .semibold))
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            }
            Text(sessions.flatMap(\.items).map(store.name(for:)).joined(separator: ", ")).faded()
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Action

    /// Une seule action principale, toujours visible en bas.
    @ViewBuilder private var action: some View {
        switch phase {
        case 2:
            Button("Rebloquer maintenant") { store.activeSessions.forEach(store.endSession) }
                .buttonStyle(BigButton()).bar()
        case 1:
            EmptyView()
        default:
            VStack(spacing: 8) {
                Button(sending ? "Envoi…" : target.map { String(localized: "Demander à \($0.name)") } ?? String(localized: "Demander une pause"), action: send)
                    .buttonStyle(BigButton())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(sending || missing != nil)
                Text(problem ?? missing ?? String(localized: "⌘↩ pour envoyer")).font(.caption).faded().multilineTextAlignment(.center)
            }
            .bar()
        }
    }

    /// Ce qui manque pour envoyer, dit en clair sous le bouton.
    private var missing: String? {
        if chosen.isEmpty { return String(localized: "Choisis ce que tu veux débloquer.") }
        if target == nil { return String(localized: "Choisis un proche.") }
        return reason.isEmpty ? String(localized: "Écris pourquoi pour envoyer la demande.") : nil
    }

    private func send() {
        guard missing == nil, let c = target else { return }
        sending = true; problem = nil
        let keys = chosen, text = reason, minutes = length.minutes
        Task {
            let result = await ApprovalService.shared.sendRequest(to: c, items: keys, minutes: minutes, message: text)
            sending = false
            handle(result, c)
            if case .failed = result { return }
            selected = []; message = ""
        }
    }

    /// Annule la demande en cours (ou classe la réponse) et la refait, telle quelle, à quelqu'un d'autre.
    private func again(_ r: ApprovalRequest, to c: TrustedContact) {
        if r.status == .pending { store.cancelRequest(r.id) }
        Task {
            let result = await ApprovalService.shared.sendRequest(to: c, items: r.items, minutes: r.minutes, message: r.message)
            handle(result, c)
        }
    }

    private func handle(_ result: SendResult, _ c: TrustedContact) {
        switch result {
        case .sent: problem = nil
        case .draft: feedback = String(localized: "Un brouillon est ouvert dans Messages : envoie-le à \(c.name).")
        case .failed: problem = String(localized: "Le message n'est pas parti. Vérifie les coordonnées de \(c.name) et l'autorisation Automatisation > Messages.")
        case .alreadyPending: problem = String(localized: "Une demande attend déjà la réponse de \(c.name).")
        }
    }

    private func applyPreselect() {
        guard !router.preselect.isEmpty else { return }
        selected.formUnion(router.preselect)
        router.preselect = []
    }
}

extension View {
    /// La barre du bas : fondu en haut, elle se détache sans trait dur.
    func bar() -> some View {
        frame(maxWidth: 520)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)
            .frame(maxWidth: .infinity)
            .background {
                Rectangle().fill(.ultraThinMaterial).mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24)],
                                   startPoint: .top, endPoint: .bottom))
            }
    }
}

extension Motion {
    @MainActor static func run(_ animation: Animation = move, _ change: () -> Void) {
        withAnimation(reduced ? nil : animation, change)
    }
}
