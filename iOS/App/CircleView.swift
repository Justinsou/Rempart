import SwiftUI

/// Les proches autour de Nimbus. Toucher un proche ouvre sa fiche : ses demandes, son lien, le retirer.
struct CircleView: View {
    @EnvironmentObject var store: AppStore
    @State private var opened: Contact?
    @State private var inviting = false
    @State private var outgoing: Outgoing?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Orbit(contacts: active, asked: pending?.contact?.id, canInvite: canInvite,
                          open: { opened = $0 }, invite: { inviting = true })
                        .padding(.top, 20)
                    if let r = pending { requestCard(r) }
                    rows
                    Text(canInvite ? "Trois proches au plus. Un nouveau proche peut recevoir une demande 30 minutes après avoir accepté."
                         : "Tu as trois proches, le maximum.")
                        .font(.footnote).note().multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .navigationTitle("Proches")
            .settingsButton()
            .moodBackground()
            .share($outgoing)
            .sheet(item: $opened) { c in ContactSheet(contactID: c.id) }
            .sheet(isPresented: $inviting) { InviteSheet() }
        }
    }

    private var active: [Contact] { store.data.contacts }
    private var canInvite: Bool { store.data.contacts.filter { $0.leaving == nil }.count < AppData.maxContacts }
    private var pending: PauseRequest? {
        guard let r = store.data.request, r.status == .pending, !r.isExpired(.now) else { return nil }
        return r
    }

    private func requestCard(_ r: PauseRequest) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: 0xFFD27A)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text("Demande à \(r.contact?.name ?? "ton proche")").font(.headline)
            }
            Text("\(PauseView.duration(r.minutes)) · envoyée à \(r.created.formatted(date: .omitted, time: .shortened)) · « \(r.message) »")
                .font(.subheadline).note()
            HStack(spacing: 10) {
                if let message = store.requestMessage() {
                    Button("Renvoyer", systemImage: "square.and.arrow.up") { outgoing = message }.buttonStyle(SmallButton())
                }
                Button("Annuler") { Motion.run { store.cancelRequest() } }.buttonStyle(SmallButton())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .contain)
        .transition(Motion.rise)
    }

    @ViewBuilder private var rows: some View {
        if !active.isEmpty {
            VStack(spacing: 0) {
                ForEach(active) { c in
                    Button { opened = c } label: {
                        HStack(spacing: 12) {
                            Avatar(name: c.name, size: 40, ring: c.ring)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.headline)
                                Text(c.status).font(.subheadline).opacity(0.85)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.bold()).opacity(0.6).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 64).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ouvre ses demandes et ses réglages.")
                    if c.id != active.last?.id { Divider().overlay(.white.opacity(0.15)).padding(.leading, 68) }
                }
            }
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

extension Contact {
    /// Où en est ce proche, en mots simples.
    var status: String {
        let time = { (d: Date) in d.formatted(date: .omitted, time: .shortened) }
        if let leaving { return String(localized: "Retiré à \(time(leaving))") }
        if !joined { return String(localized: "N'a pas encore ouvert l'invitation") }
        return isUsable(.now) ? String(localized: "Prêt") : String(localized: "Prêt à \(time(usableAt))")
    }

    /// La couleur de l'anneau : vert prêt, orange en attente, gris en train de partir.
    var ring: Color {
        leaving != nil ? .white.opacity(0.35) : isUsable(.now) ? Color(hex: 0x7CF2C4) : Color(hex: 0xFFC9A0)
    }
}

// MARK: - Le cercle

/// Nimbus au centre, les proches autour. Le cercle tourne lentement, les proches flottent,
/// et des points montrent une demande qui part vers un proche. Tout s'arrête avec « Réduire les animations ».
private struct Orbit: View {
    let contacts: [Contact]
    let asked: UUID?
    let canInvite: Bool
    let open: (Contact) -> Void
    let invite: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var turning = false

    private let side: CGFloat = 290
    private var radius: CGFloat { side / 2 - 40 }

    var body: some View {
        let slots = contacts.count + (canInvite ? 1 : 0)
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [2, 7]))
                .padding(40)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(still ? nil : .linear(duration: 40).repeatForever(autoreverses: false), value: turning)
                .accessibilityHidden(true)

            if let i = contacts.firstIndex(where: { $0.id == asked }), !still {
                Travel(to: point(i, of: slots)).accessibilityHidden(true)
            }

            NimbusView(mood: asked == nil ? .calm : .waiting, size: 96)

            ForEach(Array(contacts.enumerated()), id: \.element.id) { i, c in
                Button { open(c) } label: {
                    VStack(spacing: 4) {
                        Avatar(name: c.name, size: 56, ring: c.ring)
                            .overlay { if c.id == asked { Ping() } }
                        Text(c.name).font(.caption.weight(.semibold)).lineLimit(1)
                    }
                    .frame(width: 80, height: 80).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .modifier(Bob(delay: Double(i) * 1.2))
                .offset(point(i, of: slots))
                .accessibilityLabel(c.name)
                .accessibilityValue(c.id == asked ? String(localized: "Ta demande est chez \(c.name). \(c.status)") : c.status)
            }

            if canInvite {
                Button(action: invite) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus").font(.title2.weight(.semibold))
                            .frame(width: 56, height: 56)
                            .overlay(Circle().strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
                        Text("Inviter").font(.caption.weight(.semibold))
                    }
                    .frame(width: 80, height: 80).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(point(contacts.count, of: slots))
                .accessibilityLabel("Inviter un proche")
            }
        }
        .frame(width: side, height: side)
        .onAppear { if !still { turning = true } }
    }

    /// Le premier proche en haut, les autres répartis autour.
    private func point(_ i: Int, of n: Int) -> CGSize {
        let angle = -Double.pi / 2 + Double(i) * 2 * .pi / Double(max(n, 1))
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }
}

/// Flotte doucement, chaque proche à son rythme.
private struct Bob: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .offset(y: up ? -4 : 4)
            .animation(still ? nil : .easeInOut(duration: 3.6).repeatForever(autoreverses: true).delay(delay), value: up)
            .onAppear { if !still { up = true } }
    }
}

/// Une onde autour du proche qui a la demande.
private struct Ping: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var wide = false

    var body: some View {
        Circle().strokeBorder(Color(hex: 0xFFD27A), lineWidth: 2)
            .scaleEffect(wide ? 1.5 : 1).opacity(wide ? 0 : 0.9)
            .animation(still ? nil : .easeOut(duration: 1.6).repeatForever(autoreverses: false), value: wide)
            .onAppear { if !still { wide = true } }
            .accessibilityHidden(true)
    }
}

/// Trois points qui vont de Nimbus au proche.
private struct Travel: View {
    let to: CGSize

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3) { k in
                    let p = (t / 1.8 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
                    Circle().fill(Color(hex: 0xFFD27A)).frame(width: 6, height: 6)
                        .opacity(sin(p * .pi))
                        .offset(x: to.width * 0.25 + to.width * 0.5 * p, y: to.height * 0.25 + to.height * 0.5 * p)
                }
            }
        }
    }
}

// MARK: - La fiche d'un proche

/// Ses demandes (annuler celle en cours, supprimer les anciennes), son lien, le retirer.
struct ContactSheet: View {
    let contactID: UUID
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var outgoing: Outgoing?
    @State private var removing = false

    var body: some View {
        NavigationStack {
            Group { content }
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
                .sheetBackground()
        }
        .share($outgoing)
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var content: some View {
            if let c = store.data.contacts.first(where: { $0.id == contactID }) {
                List {
                    Section {
                        HStack(spacing: 14) {
                            Avatar(name: c.name, size: 56, ring: c.ring)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                                Text(c.status).font(.subheadline).note()
                            }
                        }
                        .listRowBackground(Color.clear)
                    }
                    let requests = store.data.requests(to: c.id)
                    Section(header: Text("Ses demandes").note()) {
                        if requests.isEmpty { Text("Aucune demande pour l'instant.").note() }
                        ForEach(requests) { r in row(r) }
                    }.rowGlass()
                    Section {
                        if !c.joined, let message = store.inviteAgain(c) {
                            Button("Renvoyer son lien", systemImage: "square.and.arrow.up") { outgoing = message }
                        }
                        if c.leaving != nil {
                            Button("Garder \(c.name)", systemImage: "arrow.uturn.backward") { store.keepContact(c.id) }
                        } else {
                            Button("Retirer \(c.name) de mes proches", role: .destructive) { removing = true }
                        }
                    } footer: {
                        Text(c.leaving == nil ? "Un proche retiré reste en place encore 3 heures. Tu peux changer d'avis d'ici là." : "").note()
                    }.rowGlass()
                }
                .navigationTitle("").navigationBarTitleDisplayMode(.inline)
                .confirmationDialog("Retirer \(c.name) ?", isPresented: $removing, titleVisibility: .visible) {
                    Button("Retirer", role: .destructive) { store.removeContact(c.id); if !store.data.contacts.contains(where: { $0.id == c.id }) { dismiss() } }
                } message: { Text("\(c.name) reste ton proche encore 3 heures, puis disparaît de ta liste.") }
            } else {
                Text("Ce proche n'est plus dans ta liste.").note().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
    }

    private func row(_ r: PauseRequest) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(r.created.formatted(.relative(presentation: .named))) · \(PauseView.duration(r.minutes))")
                Text(Self.label(r)).font(.subheadline).note()
            }
            Spacer()
            if r.status == .pending, !r.isExpired(.now) {
                Button("Annuler") { Motion.run { store.cancelRequest() } }.buttonStyle(.borderless).bold()
                    .frame(minHeight: 44)
            } else {
                Button("Supprimer") { Motion.run { store.deleteRequest(r.id) } }.buttonStyle(.borderless)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Supprimer cette demande")
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static func label(_ r: PauseRequest) -> String {
        switch r.status {
        case .pending: r.isExpired(.now) ? String(localized: "Sans réponse") : String(localized: "En attente")
        case .approved: String(localized: "Acceptée")
        case .denied: String(localized: "Refusée")
        case .expired: String(localized: "Sans réponse")
        case .cancelled: String(localized: "Annulée")
        }
    }
}

// MARK: - Inviter

struct InviteSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView { InviteForm { dismiss() }.padding(20) }
                .navigationTitle("Inviter un proche").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
                .sheetBackground()
        }
    }
}

/// Le prénom, le message exact qu'il recevra, puis l'invitation.
/// Avec le serveur, la feuille de compte s'ouvre ici si la personne n'en a pas encore.
struct InviteForm: View {
    var done: () -> Void
    @EnvironmentObject var store: AppStore
    @State private var name = ""
    @State private var outgoing: Outgoing?
    @State private var problem: String?
    @State private var adding = false
    @State private var needsAccount = false
    @State private var added = 0
    @FocusState private var focus: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Son prénom", text: $name, prompt: Text(String(localized: "Son prénom")).foregroundStyle(.white.opacity(0.7)))
                .textContentType(.givenName).font(.title3)
                .focused($focus).submitLabel(.send).onSubmit(add)
                .padding(16).frame(minHeight: 56)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(focus ? 0.9 : 0.4), lineWidth: 1.5))
            if AppStore.usesCloud, !trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ce que \(trimmed) va recevoir").font(.footnote.weight(.semibold)).note()
                    Text(Outgoing.invitation(to: trimmed, from: store.session?.name ?? ""))
                        .padding(14)
                        .background(Color(hex: 0x2F8CF0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .transition(Motion.rise)
                .accessibilityElement(children: .combine)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.circle.fill").font(.subheadline.weight(.medium))
                    .foregroundStyle(Color(hex: 0xFFC9C9))
            }
            Button(adding ? String(localized: "Un instant…") : trimmed.isEmpty ? String(localized: "Inviter") : String(localized: "Inviter \(trimmed)"), action: add)
                .buttonStyle(BigButton())
                .disabled(adding || trimmed.isEmpty)
            Text("Il pourra répondre à tes demandes 30 minutes après avoir accepté.")
                .font(.footnote).note()
        }
        .fading(Motion.enter, value: trimmed.isEmpty)
        .onChange(of: name) { problem = nil }
        .sensoryFeedback(.success, trigger: added)
        .share($outgoing)
        .onChange(of: outgoing == nil) { _, closed in if closed, added > 0 { done() } }
        .sheet(isPresented: $needsAccount, onDismiss: { if store.session != nil { add() } }) {
            AccountSheet(reason: .invite(trimmed))
        }
    }

    private func add() {
        guard !adding, !trimmed.isEmpty else { return }
        if store.needsAccount { needsAccount = true; return }
        adding = true
        Task {
            do {
                let message = try await store.addContact(name: trimmed)
                focus = false
                added += 1
                if let message { outgoing = message } else { Motion.run { name = "" }; done() }
            } catch {
                Motion.run { problem = error.localizedDescription }
            }
            adding = false
        }
    }
}

/// Bouton secondaire, petit, en capsule.
struct SmallButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(.white.opacity(configuration.isPressed ? 0.3 : 0.18), in: Capsule())
            .labelStyle(.titleAndIcon)
    }
}
