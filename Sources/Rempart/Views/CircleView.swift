import SwiftUI

/// Les proches autour de Nimbus, comme sur iPhone. Cliquer un proche ouvre sa fiche.
struct CircleView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @State private var feedback: [UUID: String] = [:]
    @State private var removing: TrustedContact?
    @State private var opened: TrustedContact?

    private var pending: ApprovalRequest? { store.pendingRequests.first }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Proches").font(.system(size: 28, weight: .semibold)).accessibilityAddTraits(.isHeader)
                        Text("Ils accordent tes pauses par Messages.").faded()
                    }
                    Spacer()
                }

                // Sans mes coordonnées, c'est la seule chose à faire ici : en premier.
                if !store.profileComplete { profileRow.transition(Motion.rise) }

                Orbit(contacts: store.contacts, asked: pending?.replyTopic, canAdd: store.profileComplete,
                      open: { opened = $0 }, add: { router.sheet = .contact })

                if let r = pending { requestCard(r).transition(Motion.rise) }

                if !store.contacts.isEmpty {
                    RowGroup {
                        ForEach(store.contacts) { c in
                            contactRow(c)
                            if c.id != store.contacts.last?.id { RowDivider(inset: 60) }
                        }
                    }
                } else if store.profileComplete {
                    Text("Personne pour l'instant. Sans proche, tu ne pourras rien débloquer.")
                        .faded().multilineTextAlignment(.center)
                }

                if store.profileComplete { profileRow }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(String(localized: "Comment ça marche"))
                    step(1, String(localized: "Immerseal envoie ta demande à un seul proche, par Messages."))
                    step(2, String(localized: "Il répond OUI, OUI15 (15 min) ou NON."))
                    step(3, String(localized: "Sans réponse en 30 minutes, tu peux redemander à quelqu'un d'autre."))
                }
                .padding(16)
                .group()
            }
            .motion(Motion.move, value: store.contacts.map(\.id))
            .motion(Motion.move, value: pending?.id)
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $opened) { c in
            ContactDetail(contact: c, feedback: feedback[c.id], test: { test(c) },
                          remove: { opened = nil; removing = c })
                .environmentObject(store)
        }
        .confirmationDialog("Retirer \(removing?.name ?? "ce proche") ?",
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { c in
            Button("Retirer", role: .destructive) { store.removeContact(c) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Cette personne ne recevra plus tes demandes.")
        }
    }

    private func requestCard(_ r: ApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(Color(hex: 0xFFD27A)).frame(width: 8, height: 8).accessibilityHidden(true)
                Text("Demande à \(r.contactName)").font(.headline)
            }
            Text("\(ApprovalService.format(r.minutes)) · envoyée à \(Fmt.time(r.created)) · « \(r.message) »")
                .font(.callout).faded()
            HStack(spacing: 8) {
                Button("Voir dans Pauses") { router.tab = .unlock }.buttonStyle(GlassPill(small: true))
                Button("Supprimer la demande") { Motion.run { store.cancelRequest(r.id) } }
                    .buttonStyle(GlassPill(small: true))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .group(radius: 20, opacity: 0.14)
        .accessibilityElement(children: .contain)
    }

    private func contactRow(_ c: TrustedContact) -> some View {
        let isMe = store.isOwnHandle(c.handle)
        return Button { opened = c } label: {
            HStack(spacing: 12) {
                Avatar(name: c.name, size: 36, ring: isMe ? .white.opacity(0.35) : Color(hex: 0x7CF2C4))
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.name).font(.system(size: 14, weight: .semibold))
                    Text(isMe ? String(localized: "Ce sont tes coordonnées : ne peut pas approuver.") : feedback[c.id] ?? c.handle)
                        .font(.caption).faded()
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.55)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12).frame(minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle(radius: 12))
        .accessibilityHint("Ouvre sa fiche.")
    }

    private var profileRow: some View {
        RowGroup {
            TileRow(icon: "person.crop.circle.fill", color: 0x2F8CF0, title: String(localized: "Tes coordonnées"),
                    detail: store.profileComplete ? store.ownHandles.joined(separator: " · ")
                        : String(localized: "Ajoute ton courriel et ton numéro avant de choisir un proche."),
                    value: store.profileComplete ? nil : String(localized: "À compléter")) { router.sheet = .profile }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.ink)
                .frame(width: 20, height: 20).background(.white, in: Circle()).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func test(_ c: TrustedContact) {
        switch ApprovalService.shared.sendTest(to: c) {
        case .sent: feedback[c.id] = String(localized: "Message test envoyé.")
        case .draft: feedback[c.id] = String(localized: "Brouillon ouvert dans Messages : envoie-le.")
        default: feedback[c.id] = String(localized: "Pas parti : autorise Immerseal à contrôler Messages.")
        }
    }
}

/// La fiche d'un proche : ses coordonnées, ses demandes, le retirer.
private struct ContactDetail: View {
    let contact: TrustedContact
    let feedback: String?
    let test: () -> Void
    let remove: () -> Void
    @EnvironmentObject var store: RulesStore
    @Environment(\.dismiss) private var dismiss

    private var asks: [ApprovalRequest] { store.requests.filter { Handle.same($0.replyTopic, contact.handle) } }

    var body: some View {
        VStack(spacing: 14) {
            HStack { Spacer(); Button("Terminé") { dismiss() }.buttonStyle(GlassPill()).keyboardShortcut(.cancelAction) }
            Avatar(name: contact.name, size: 72, ring: Color(hex: 0x7CF2C4))
            Text(contact.name).font(.system(size: 24, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(feedback ?? contact.handle).faded()

            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(String(localized: "Ses demandes"))
                if asks.isEmpty {
                    Text("Aucune demande pour l'instant.").faded()
                } else {
                    ScrollView {
                        RowGroup {
                            ForEach(asks.prefix(8)) { r in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("« \(r.message) »").lineLimit(1)
                                        Text("\(Fmt.day(r.created)) · \(ApprovalService.format(r.minutes)) · \(status(r))")
                                            .font(.caption).faded()
                                    }
                                    Spacer()
                                    Button {
                                        Motion.run { r.status == .pending ? store.cancelRequest(r.id) : store.deleteRequest(r.id) }
                                    } label: { Image(systemName: "trash") }
                                    .buttonStyle(HoverStyle(radius: 8))
                                    .accessibilityLabel(r.status == .pending ? "Annuler cette demande" : "Supprimer cette demande")
                                }
                                .padding(.horizontal, 12).frame(minHeight: 46)
                                if r.id != asks.prefix(8).last?.id { RowDivider(inset: 12) }
                            }
                        }
                    }
                    .frame(maxHeight: 190)
                }
            }

            Spacer(minLength: 0)
            HStack {
                Button("Retirer \(contact.name)", role: .destructive, action: remove).buttonStyle(GlassPill())
                Spacer()
                Button("Envoyer un test", action: test).buttonStyle(GlassPill())
                    .disabled(store.isOwnHandle(contact.handle))
            }
        }
        .padding(20)
        .frame(width: 440, height: 500)
        .foregroundStyle(.white)
        .presentationBackground(Ambiance.sheet)
        .preferredColorScheme(.dark)
    }

    private func status(_ r: ApprovalRequest) -> String {
        switch r.status {
        case .pending: String(localized: "en attente")
        case .approved: String(localized: "acceptée")
        case .denied: String(localized: "refusée")
        case .expired: String(localized: "sans réponse")
        case .cancelled: String(localized: "annulée")
        }
    }
}

// MARK: - Le cercle

/// Nimbus au centre, les proches autour. Le cercle tourne lentement et les proches flottent.
/// Tout s'arrête avec « Réduire les animations ».
private struct Orbit: View {
    let contacts: [TrustedContact]
    let asked: String?
    let canAdd: Bool
    let open: (TrustedContact) -> Void
    let add: () -> Void
    @State private var turning = false

    private let side: CGFloat = 300
    private var radius: CGFloat { side / 2 - 42 }

    var body: some View {
        let shown = Array(contacts.prefix(7))
        let slots = shown.count + (canAdd ? 1 : 0)
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [2, 7]))
                .padding(42)
                .rotationEffect(.degrees(turning ? 360 : 0))
                .animation(Motion.reduced ? nil : .linear(duration: 40).repeatForever(autoreverses: false), value: turning)
                .accessibilityHidden(true)

            Nimbus(mood: asked == nil ? .calm : .waiting, size: 100)

            ForEach(Array(shown.enumerated()), id: \.element.id) { i, c in
                let isAsked = asked.map { Handle.same($0, c.handle) } ?? false
                Button { open(c) } label: {
                    VStack(spacing: 4) {
                        Avatar(name: c.name, size: 54, ring: Color(hex: 0x7CF2C4))
                            .overlay { if isAsked { Ping() } }
                        Text(c.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    }
                    .frame(width: 80, height: 80).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .modifier(Bob(delay: Double(i) * 1.2))
                .offset(point(i, of: slots))
                .accessibilityLabel(c.name)
                .accessibilityValue(isAsked ? "Ta demande est chez \(c.name)" : "")
            }

            if canAdd {
                Button(action: add) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 20, weight: .semibold))
                            .frame(width: 54, height: 54)
                            .overlay(Circle().strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
                        Text("Ajouter").font(.system(size: 11, weight: .semibold))
                    }
                    .frame(width: 80, height: 80).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .offset(point(shown.count, of: slots))
                .accessibilityLabel("Ajouter un proche")
            }
        }
        .frame(width: side, height: side)
        .onAppear { if !Motion.reduced { turning = true } }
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
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .offset(y: up ? -4 : 4)
            .animation(Motion.reduced ? nil : .easeInOut(duration: 3.6).repeatForever(autoreverses: true).delay(delay), value: up)
            .onAppear { if !Motion.reduced { up = true } }
    }
}

/// Une onde autour du proche qui a la demande.
private struct Ping: View {
    @State private var wide = false

    var body: some View {
        Circle().strokeBorder(Color(hex: 0xFFD27A), lineWidth: 2)
            .scaleEffect(wide ? 1.5 : 1).opacity(wide ? 0 : 0.9)
            .animation(Motion.reduced ? nil : .easeOut(duration: 1.6).repeatForever(autoreverses: false), value: wide)
            .onAppear { if !Motion.reduced { wide = true } }
            .accessibilityHidden(true)
    }
}

struct ContactSheet: View {
    @EnvironmentObject var router: AppRouter
    var body: some View {
        SheetFrame(title: String(localized: "Ajouter un proche"), height: 290, close: String(localized: "Annuler")) {
            Form {
                // La fenêtre se ferme : le nouveau proche apparaît dans la liste, derrière.
                AddContactFields(primary: true) { router.sheet = nil }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }
}

struct ProfileSheet: View {
    var body: some View {
        SheetFrame(title: String(localized: "Mes coordonnées"), height: 360) {
            Form {
                ProfileSection()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }
}

/// Mes coordonnées : Immerseal refuse qu'elles servent de proche.
struct ProfileSection: View {
    @EnvironmentObject var store: RulesStore
    @State private var input = ""
    @State private var confirming = false

    private var value: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Section {
            ForEach(store.ownHandles, id: \.self) { h in
                ListRow(title: h) {
                    Image(systemName: Handle.isEmail(h) ? "envelope" : "phone")
                        .foregroundStyle(.secondary).frame(width: 20)
                } trailing: {
                    if store.canRemoveOwnHandle {
                        Button("Retirer", role: .destructive) { store.removeOwnHandle(h) }
                    } else {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                            .help("Retirable seulement pendant une pause.")
                            .accessibilityLabel("Verrouillé")
                    }
                }
            }
            HStack {
                CheckedField(title: String(localized: "Mon courriel ou mon numéro"), text: $input,
                             prompt: store.hasOwnEmail ? "+1 514 000 0000" : "toi@gmail.com", bare: true,
                             problem: problem, submit: ask)
                Button("Ajouter", action: ask).disabled(value.isEmpty || problem(value) != nil)
            }
        } footer: {
            Text("Elles restent sur ce Mac et ne servent qu'à t'empêcher d'être ton propre proche.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog("Ajouter \(value) à tes coordonnées ?", isPresented: $confirming) {
            Button("Ajouter") { if store.addOwnHandle(value) { input = "" } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Tu ne pourras la retirer que pendant une pause.")
        }
    }

    private func problem(_ raw: String) -> String? {
        guard Handle.isEmail(raw) || Handle.isPhone(raw) else { return String(localized: "Entre un courriel ou un numéro valide.") }
        return store.isOwnHandle(raw) ? String(localized: "Déjà enregistré.") : nil
    }

    private func ask() {
        guard !value.isEmpty, problem(value) == nil else { return }
        if store.onboarded { confirming = true } else if store.addOwnHandle(value) { input = "" }
    }
}

struct AddContactFields: View {
    @EnvironmentObject var store: RulesStore
    @State private var name = ""
    @State private var handle = ""
    @FocusState private var nameFocused: Bool
    /// Seule action de sa fenêtre. Pendant l'accueil, « Continuer » garde ce rôle.
    var primary = false
    var onAdded: () -> Void = {}

    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !handle.trimmingCharacters(in: .whitespaces).isEmpty && problem(handle) == nil
    }

    var body: some View {
        TextField("Prénom", text: $name, prompt: Text("Camille"))
            .focused($nameFocused)
            .onAppear { if primary { nameFocused = true } }
        CheckedField(title: String(localized: "Numéro ou courriel iMessage"), text: $handle, prompt: "+1 514 000 0000",
                     problem: problem, submit: add)
        HStack {
            Spacer()
            if primary {
                Button("Ajouter ce proche", action: add).buttonStyle(PrimaryPill())
                    .keyboardShortcut(.defaultAction).disabled(!ready)
            } else {
                Button("Ajouter", action: add).buttonStyle(GlassPill()).disabled(!ready)
            }
        }
    }

    private func problem(_ raw: String) -> String? {
        guard Handle.isEmail(raw) || Handle.isPhone(raw) else { return String(localized: "Entre un courriel ou un numéro valide.") }
        if store.isOwnHandle(raw) { return String(localized: "Ce sont tes coordonnées. Choisis quelqu'un d'autre.") }
        return store.contacts.contains { Handle.same($0.handle, raw) } ? String(localized: "Ce proche est déjà dans ta liste.") : nil
    }

    private func add() {
        guard ready, store.addContact(name: name, handle: handle) == .added else { return }
        name = ""; handle = ""
        onAdded()
    }
}
