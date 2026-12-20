import SwiftUI

struct UnlockView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @State private var selected = Set<String>()
    /// La plus courte par défaut : demander plus long doit être un choix.
    @State private var duration = PauseDuration.quarter
    @State private var reason = ""
    @State private var countdown: Int?
    @State private var timer: Timer?
    @State private var requestFeedback: [UUID: String] = [:]
    @State private var done = false

    /// Pause « par moi-même » : code conservé, UI désactivée pour l'instant.
    private enum SelfUnlock {
        static let enabled = false
    }

    @State private var mode = Mode.friend
    @State private var contactID: UUID?
    @State private var friendMessage = ""
    @State private var sending = false
    @State private var sendError: String?
    @State private var sentNote: String?
    @State private var showPreview = false
    enum Mode: Hashable { case me, friend }

    static let minChars = 50
    static let wait = 60
    static let friendMinChars = 15

    private var items: [(key: String, name: String)] {
        store.apps.map { ($0.key, $0.name) } + store.sites.map { ($0.key, $0.domain) }
    }
    /// Sélection limitée aux éléments encore dans les listes.
    private var chosen: [String] { items.map(\.key).filter(selected.contains) }
    private var selectedContact: TrustedContact? {
        store.eligibleContacts.first { $0.id == contactID } ?? store.eligibleContacts.first
    }
    private var message: String { friendMessage.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var usingFriend: Bool { !SelfUnlock.enabled || mode == .friend }

    /// Ce qui manque avant de pouvoir envoyer (nil = prêt).
    private var missing: String? {
        if chosen.isEmpty { return "Choisis au moins un élément." }
        guard let c = selectedContact else { return "Choisis un proche." }
        if ApprovalService.shared.hasPendingRequest(for: c) {
            return "Une demande attend déjà la réponse de \(c.name)."
        }
        let left = Self.friendMinChars - message.count
        if left > 0 { return "Encore \(left) caractère\(left > 1 ? "s" : "") dans ton message." }
        return nil
    }

    var body: some View {
        Group {
            if items.isEmpty {
                empty("Rien à débloquer", "Tu n'as encore rien bloqué.", "Choisir quoi bloquer") {
                    router.tab = .blocks
                }
            } else if !SelfUnlock.enabled && store.eligibleContacts.isEmpty {
                empty("Ajoute d'abord un proche",
                      "Seul un proche peut t'accorder une pause.", "Ajouter un proche") {
                    router.tab = .circle
                }
            } else {
                form
            }
        }
        .onAppear { applyPreselect() }
        .onChange(of: router.preselect) { applyPreselect() }
        // Répondue, annulée ou expirée : « Envoyé » n'est plus vrai.
        .onChange(of: store.pendingRequests.isEmpty) { if store.pendingRequests.isEmpty { sentNote = nil } }
    }

    private func empty(_ title: String, _ detail: String,
                       _ action: String, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Nimbus(mood: .calm, size: 130)
            Text(title.tied).font(.system(size: 28, weight: .semibold)).padding(.top, 6)
            Text(detail).faded()
            Button(action, action: perform).buttonStyle(PrimaryPill()).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 18) {
                ForEach(store.pendingRequests) { pendingCard($0).transition(Motion.row) }

                Text("De quoi as-tu besoin ?")
                    .font(.system(size: 28, weight: .semibold))
                    .padding(.top, 8)

                if SelfUnlock.enabled {
                    Picker("Mode", selection: $mode) {
                        Text("Par moi-même").tag(Mode.me)
                        Text("Demander à un proche").tag(Mode.friend)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                FlowLayout(spacing: 8, centered: true) {
                    ForEach(items, id: \.key) { item in
                        let on = selected.contains(item.key)
                        Chip(selected: on) {
                            if on { selected.remove(item.key) } else { selected.insert(item.key) }
                        } label: {
                            HStack(spacing: 6) {
                                ItemIcon(key: item.key, size: 18)
                                Text(item.name)
                            }
                        }
                    }
                }
                .disabled(countdown != nil)

                FlowLayout(spacing: 8, centered: true) {
                    ForEach(PauseDuration.allCases) { d in
                        Chip(selected: duration == d) { duration = d } label: { Text(d.label) }
                    }
                }
                .disabled(countdown != nil)

                if usingFriend { friendSections } else { selfSections }

                Button { router.sheet = .history } label: {
                    Label("Historique", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(GlassPill(small: true))
                .padding(.top, 6)
            }
            .motion(Motion.move, value: store.pendingRequests.map(\.id))
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if usingFriend { sendBar } }
    }

    // MARK: Demande à un proche
    @ViewBuilder private var friendSections: some View {
        if store.eligibleContacts.count > 1 {
            FlowLayout(spacing: 8, centered: true) {
                ForEach(store.eligibleContacts) { c in
                    Chip(selected: selectedContact?.id == c.id) { contactID = c.id } label: {
                        Text("À \(c.name)")
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            if let c = selectedContact {
                Text("Ton message à \(c.name)").font(.caption).faded()
            }
            TextField("", text: $friendMessage, axis: .vertical)
                .accessibilityLabel("Ton message")
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .lineLimit(2...6)
                // macOS ignore la couleur d'un « prompt » : exemple dessiné à part.
                .overlay(alignment: .topLeading) {
                    if friendMessage.isEmpty {
                        Text("Ex. : soirée film avec des amis, je peux avoir Apple TV ?")
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.65))
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if let c = selectedContact {
                DisclosureGroup("Voir ce que \(c.name) recevra", isExpanded: $showPreview.animation(Motion.reduced ? nil : Motion.move)) {
                    Text(ApprovalService.requestBody(
                        names: chosen.isEmpty ? "…" : chosen.map(store.name(for:)).joined(separator: ", "),
                        minutes: duration.minutes,
                        message: message.isEmpty ? "…" : message))
                        .font(.callout)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
                .font(.caption)
                .faded()
            }
        }
        .glassCard()
    }

    /// Toujours visible, même avec une longue liste de blocages.
    private var sendBar: some View {
        VStack(spacing: 8) {
            Button(sending ? "Envoi…" : "Envoyer la demande", action: send)
                .buttonStyle(PrimaryPill())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(missing != nil || sending)
            Text(missing ?? "⌘↩ pour envoyer").font(.caption).faded()
            if let sendError {
                Label(sendError, systemImage: "exclamationmark.triangle.fill")
                    .multilineTextAlignment(.center)
                    .glassCard(radius: 14)
                    .transition(Motion.rise)
            }
            if let sentNote {
                Label(sentNote, systemImage: "paperplane.fill").faded().transition(Motion.rise)
            }
        }
        .fading(Motion.enter, value: sentNote ?? sendError)
        .frame(maxWidth: 520)
        .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .background {
            // Fondu en haut : la barre se détache sans trait dur.
            Rectangle().fill(.ultraThinMaterial).mask(
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24)],
                               startPoint: .top, endPoint: .bottom))
        }
    }

    private func send() {
        guard missing == nil, let c = selectedContact else { return }
        sending = true; sendError = nil; sentNote = nil
        let keys = chosen, text = message, minutes = duration.minutes
        Task {
            let result = await ApprovalService.shared.sendRequest(to: c, items: keys, minutes: minutes, message: text)
            sending = false
            switch result {
            case .sent:
                sentNote = "Envoyé à \(c.name). La réponse sera appliquée automatiquement."
                selected = []; friendMessage = ""
            case .draft:
                sendError = "Immerseal n'a pas pu envoyer lui-même. Un brouillon est ouvert dans Messages : envoie-le à \(c.name)."
                selected = []; friendMessage = ""
            case .failed:
                sendError = "Le message n'est pas parti. Vérifie les coordonnées de \(c.name) et l'autorisation Automatisation > Messages."
            case .alreadyPending:
                sendError = "Une demande attend déjà la réponse de \(c.name)."
            }
        }
    }

    // MARK: Demande en attente
    private func pendingCard(_ r: ApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ListRow(title: "En attente de \(r.contactName)",
                    subtitle: "\(r.items.map(store.name(for:)).joined(separator: ", ")) · envoyé à \(Fmt.time(r.created)), expire à \(Fmt.time(r.created.addingTimeInterval(RulesStore.requestLifetime)))") {
                Image(systemName: "clock.fill").frame(width: 22).accessibilityHidden(true)
            } trailing: {
                EmptyView()
            }
            HStack {
                if let f = requestFeedback[r.id] {
                    Text(f).font(.caption).faded().transition(.opacity)
                }
                Spacer()
                Button("Annuler la demande") { store.cancelRequest(r.id) }
                    .buttonStyle(GlassPill(small: true))
                Button("Vérifier maintenant") {
                    requestFeedback[r.id] = ApprovalService.shared.checkNow(r)
                }
                .buttonStyle(GlassPill(small: true))
            }
            .fading(Motion.enter, value: requestFeedback[r.id])
        }
        .glassCard()
    }

    // MARK: Pause solo (désactivée, voir SelfUnlock)
    @ViewBuilder private var selfSections: some View {
        let chars = reason.trimmingCharacters(in: .whitespacesAndNewlines).count
        VStack(alignment: .leading, spacing: 10) {
            TextField("Ta raison", text: $reason,
                      prompt: Text("Ex. : formation pour mon travail (YouTube)…"), axis: .vertical)
                .labelsHidden()
                .textFieldStyle(.plain)
                .lineLimit(4...8)
                .disabled(countdown != nil)
            ProgressView(value: Double(min(chars, Self.minChars)), total: Double(Self.minChars)) {
                Text(chars < Self.minChars ? "\(chars)/\(Self.minChars) caractères" : "Parfait").font(.caption)
            }
            .tint(.white)
        }
        .glassCard()
        if let c = countdown {
            Text(c > 0 ? "Prends un instant : \(c) s" : "En as-tu vraiment besoin ?").monospacedDigit()
            HStack {
                Button("Annuler", action: cancel).buttonStyle(GlassPill())
                Button("Confirmer", action: confirm).buttonStyle(PrimaryPill()).disabled(c > 0)
            }
        } else {
            Button("Demander le déblocage", action: startCountdown)
                .buttonStyle(PrimaryPill())
                .disabled(chosen.isEmpty || chars < Self.minChars)
        }
        if done {
            Label("Débloqué. Tu peux maintenant retirer l'élément de la liste au besoin.", systemImage: "checkmark.circle.fill")
        }
    }

    private func applyPreselect() {
        guard !router.preselect.isEmpty else { return }
        selected.formUnion(router.preselect)
        router.preselect = []
    }

    private func startCountdown() {
        done = false
        countdown = Self.wait
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
            Task { @MainActor in
                if let c = countdown, c > 0 { countdown = c - 1 } else { t.invalidate() }
            }
        }
    }

    private func cancel() { timer?.invalidate(); countdown = nil }

    private func confirm() {
        timer?.invalidate()
        store.addUnlock(items: chosen, minutes: duration.minutes,
                        reason: reason.trimmingCharacters(in: .whitespacesAndNewlines))
        selected = []; reason = ""; countdown = nil; done = true
    }
}

/// La durée « jusqu'à minuit » est calculée au moment de l'envoi, pas au moment du clic.
enum PauseDuration: CaseIterable, Identifiable {
    case quarter, half, hour, twoHours, midnight
    var id: Self { self }

    var label: String {
        switch self {
        case .quarter: "15 min"
        case .half: "30 min"
        case .hour: "1 h"
        case .twoHours: "2 h"
        case .midnight: "Minuit"
        }
    }

    var minutes: Int {
        switch self {
        case .quarter: return 15
        case .half: return 30
        case .hour: return 60
        case .twoHours: return 120
        case .midnight:
            let end = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86400)
            return max(1, Int(end.timeIntervalSinceNow / 60))
        }
    }
}
