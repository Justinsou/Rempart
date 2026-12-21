import SwiftUI

/// Demander une pause à un proche, puis attendre sa réponse.
/// Une demande va à une seule personne. Sans réponse, on la refait à quelqu'un d'autre.
struct PauseView: View {
    @EnvironmentObject var store: AppStore
    @State private var length = PauseLength.quarter
    @State private var message = ""
    @State private var chosen: UUID?
    @State private var sending = false
    @State private var outgoing: Outgoing?
    @FocusState private var writing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch phase {
                    case 2: paused
                    case 1: if let r = store.data.request { pending(r) }
                    default: form
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .motion(Motion.move, value: phase)
            .navigationTitle("Pauses")
            .settingsButton()
            .safeAreaInset(edge: .bottom) { ZStack(alignment: .bottom) { action }.fading(Motion.enter, value: phase) }
            .moodBackground()
            .share($outgoing)
        }
        .onAppear(perform: pickDefault)
        .onChange(of: store.data.contacts) { pickDefault() }
    }

    /// Formulaire, demande envoyée, ou pause : l'écran glisse de l'un à l'autre.
    private var phase: Int {
        store.data.isPaused(.now) ? 2 : store.data.request?.status == .pending ? 1 : 0
    }

    private var contacts: [Contact] { store.data.contacts.filter { $0.leaving == nil } }
    private var target: Contact? { contacts.first { $0.id == chosen && $0.isUsable(.now) } }
    private var reason: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Le premier proche prêt, tant que la personne n'en a pas choisi un autre.
    private func pickDefault() {
        if target == nil { chosen = contacts.first { $0.isUsable(.now) }?.id }
    }

    // MARK: Demander

    @ViewBuilder private var form: some View {
        if let last = store.data.request, last.status == .denied || last.status == .expired { answered(last) }

        Text("Un proche accepte ou refuse. À la fin, tout se rebloque seul.")
            .note().fixedSize(horizontal: false, vertical: true)

        section(String(localized: "Combien de temps ?")) { Dial(length: $length) }

        section(String(localized: "Demander à")) {
            if contacts.isEmpty {
                Text("Ajoute d'abord un proche dans l'onglet Proches.").note()
            } else {
                VStack(spacing: 8) {
                    ForEach(contacts) { c in ContactChoice(contact: c, selected: c.id == chosen) { chosen = c.id } }
                }
            }
        }

        section("Pourquoi ?") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Pourquoi", text: $message,
                          prompt: Text("Ex. : appeler ma sœur sur Messenger").foregroundStyle(.white.opacity(0.7)),
                          axis: .vertical)
                    .lineLimit(3...6)
                    .focused($writing)
                    .padding(14)
                    .frame(minHeight: 96, alignment: .topLeading)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(writing ? 0.9 : 0.45), lineWidth: writing ? 2 : 1.5))
                    .onChange(of: message) { _, new in
                        if new.count > PauseRequest.maxReason { message = String(new.prefix(PauseRequest.maxReason)) }
                    }
                    .accessibilityLabel("Pourquoi cette pause ?")
                    .accessibilityHint("Obligatoire. \(target?.name ?? "Ton proche") lira cette phrase.")
                Text("\(target?.name ?? "Ton proche") lira cette phrase.").font(.footnote).note()
            }
        }

        #if DEBUG
        if !store.data.contacts.contains(where: { $0.isUsable(.now) }) {
            Button("Démo : sauter l'attente du proche") { store.demoSkipDelay() }.font(.footnote)
        }
        #endif
    }

    /// Refusée ou sans réponse : on redemande, au même ou à quelqu'un d'autre.
    private func answered(_ r: PauseRequest) -> some View {
        let name = r.contact?.name ?? String(localized: "Ton proche")
        let others = contacts.filter { $0.id != r.contact?.id && $0.isUsable(.now) }
        return VStack(alignment: .leading, spacing: 12) {
            Text(r.status == .denied ? "\(name) a dit non cette fois-ci." : "\(name) n'a pas répondu à temps.")
                .font(.headline)
            Text("« \(r.message) » · \(Self.duration(r.minutes))").font(.subheadline).note()
            ForEach(others) { c in
                Button("Demander à \(c.name)") { again(c.id) }.buttonStyle(BigButton())
            }
            if r.status == .expired, let c = r.contact, contacts.contains(where: { $0.id == c.id && $0.isUsable(.now) }) {
                Button("Redemander à \(c.name)") { again(c.id) }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(16)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    // MARK: Attendre

    @ViewBuilder private func pending(_ r: PauseRequest) -> some View {
        let name = r.contact?.name ?? String(localized: "ton proche")
        VStack(spacing: 12) {
            NimbusView(mood: .waiting, size: 150)
            Text(String(localized: "Demande envoyée à \(name)").tied).font(.title2.bold()).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("\(Self.duration(r.minutes)) · « \(r.message) »").multilineTextAlignment(.center).note()
            Text("Sans réponse, elle expire à \(r.expires.formatted(date: .omitted, time: .shortened)).")
                .font(.subheadline).note()
        }
        .frame(maxWidth: .infinity)

        if store.isReviewer {
            Text("Compte de démonstration : le proche fictif accepte dans quelques secondes.").font(.subheadline).note()
        }

        let others = contacts.filter { $0.id != r.contact?.id && $0.isUsable(.now) }
        VStack(spacing: 0) {
            ForEach(others) { c in
                Button { again(c.id) } label: {
                    HStack(spacing: 12) {
                        Avatar(name: c.name, size: 36)
                        Text("Demander plutôt à \(c.name)")
                        Spacer()
                        Image(systemName: "arrow.uturn.right").accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 56).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Annule la demande à \(name) et l'envoie à \(c.name).")
                Divider().overlay(.white.opacity(0.15)).padding(.leading, 64)
            }
            Button(role: .destructive) { store.cancelRequest() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "xmark.circle.fill").frame(width: 36).accessibilityHidden(true)
                    Text("Annuler la demande")
                    Spacer()
                }
                .foregroundStyle(Color(hex: 0xFFC9C9))
                .padding(.horizontal, 16).frame(minHeight: 56).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

        #if DEBUG
        HStack {
            Button("Démo : oui") { store.answer(r.id, approved: true) }
            Spacer()
            Button("Démo : non") { store.answer(r.id, approved: false) }
        }
        .font(.footnote).frame(minHeight: 44)
        #endif
    }

    private var paused: some View {
        VStack(spacing: 12) {
            NimbusView(mood: .pause, size: 150)
            if let end = store.data.pause?.end {
                Text("Ta pause finit à \(end.formatted(date: .omitted, time: .shortened)).")
                    .font(.title3.bold()).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Action

    /// Une seule action principale, toujours atteignable au pouce.
    @ViewBuilder private var action: some View {
        switch phase {
        case 2: Button("Rebloquer maintenant") { store.endPause() }.buttonStyle(BigButton()).bottomBar()
        case 1:
            if let next = store.requestMessage() {
                Button("Envoyer le lien à \(next.contact.name)", systemImage: "square.and.arrow.up") { outgoing = next }
                    .buttonStyle(BigButton()).bottomBar()
            }
        default:
            VStack(spacing: 8) {
                Button(sending ? "Envoi…" : target.map { String(localized: "Demander à \($0.name)") } ?? String(localized: "Demander une pause"), action: send)
                    .buttonStyle(BigButton())
                    .disabled(sending || target == nil || reason.isEmpty)
                if let missing { Text(missing).font(.footnote).note().multilineTextAlignment(.center) }
            }
            .bottomBar()
        }
    }

    /// Ce qui manque pour envoyer, dit en clair sous le bouton.
    private var missing: String? {
        if target == nil {
            if contacts.isEmpty { return String(localized: "Ajoute d'abord un proche.") }
            if let date = contacts.filter(\.joined).map(\.usableAt).min(), date > .now {
                return String(localized: "Ton proche pourra recevoir une demande à \(date.formatted(date: .omitted, time: .shortened)).")
            }
            return String(localized: "Ton proche doit d'abord ouvrir son invitation.")
        }
        return reason.isEmpty ? String(localized: "Écris pourquoi pour envoyer la demande.") : nil
    }

    private func send() {
        guard let target else { return }
        sending = true
        writing = false
        Task {
            if await store.ask(minutes: length.minutes(from: .now), message: reason, to: target.id) {
                message = ""
                outgoing = store.requestMessage()
            }
            sending = false
        }
    }

    private func again(_ id: UUID) {
        Task { if await store.askAgain(to: id) { outgoing = store.requestMessage() } }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(String(format: "%02d", rest))"
    }
}

/// Une pastille qu'on choisit parmi d'autres.
struct Choice: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(selected ? Color(hex: 0x14103A) : .white)
                .background(selected ? .white : .white.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fading(Motion.press, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Un proche à qui envoyer la demande. Grisé tant qu'il n'est pas prêt, avec la raison.
private struct ContactChoice: View {
    let contact: Contact
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let ready = contact.isUsable(.now)
        Button(action: action) {
            HStack(spacing: 12) {
                Avatar(name: contact.name, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.name).font(.headline)
                    if !ready { Text(contact.status).font(.footnote).opacity(0.85) }
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title3)
                    .opacity(ready ? 1 : 0.4)
                    .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14).frame(minHeight: 60)
            .background(.white.opacity(selected && ready ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(selected && ready ? 0.9 : 0), lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityAddTraits(selected && ready ? .isSelected : [])
    }
}

/// La roulette : on fait tourner le doigt autour de l'anneau, ou on touche une durée en dessous.
/// Quatre crans : 15 min, 30 min, 1 h, ce soir.
private struct Dial: View {
    @Binding var length: PauseLength
    private let all = PauseLength.allCases
    private let side: CGFloat = 220
    private let width: CGFloat = 18

    private var index: Int { all.firstIndex(of: length) ?? 0 }
    private var fraction: CGFloat { CGFloat(index + 1) / CGFloat(all.count) }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: width)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(AngularGradient(colors: [Color(hex: 0xFFD25E), Color(hex: 0xFF6FAE), Color(hex: 0xFFD25E)], center: .center),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                // La poignée, au bout de l'arc.
                Circle().fill(.white).frame(width: width + 10, height: width + 10)
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    .offset(y: -side / 2)
                    .rotationEffect(.degrees(Double(fraction) * 360))
                VStack(spacing: 0) {
                    NimbusView(mood: .pause, size: 56).accessibilityHidden(true)
                    Text(big).font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                        .contentTransition(Motion.reduced ? .identity : .numericText())
                    Text(unit).font(.subheadline).opacity(0.85)
                }
            }
            .frame(width: side, height: side)
            .padding(width / 2)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { turn(to: $0.location) })
            .motion(Motion.move, value: index)
            .sensoryFeedback(.selection, trigger: index)
            .accessibilityElement()
            .accessibilityLabel("Durée de la pause")
            .accessibilityValue(length == .day ? String(localized: "Ce soir, jusqu'à minuit") : length.label)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: length = all[min(index + 1, all.count - 1)]
                case .decrement: length = all[max(index - 1, 0)]
                @unknown default: break
                }
            }

            HStack(spacing: 6) {
                ForEach(all) { l in
                    Button(l.label) { length = l }
                        .font(.subheadline.weight(l == length ? .bold : .regular))
                        .opacity(l == length ? 1 : 0.75)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityAddTraits(l == length ? .isSelected : [])
                }
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
    }

    private var big: String {
        switch length {
        case .quarter: "15"
        case .half: "30"
        case .hour: "1"
        case .day: String(localized: "Ce soir")
        }
    }

    private var unit: String {
        switch length {
        case .quarter, .half: "minutes"
        case .hour: "heure"
        case .day: String(localized: "jusqu'à minuit")
        }
    }

    /// L'angle du doigt, compté depuis le haut dans le sens horaire, donne le cran.
    private func turn(to p: CGPoint) {
        let c = (side + width) / 2
        var angle = atan2(p.x - c, c - p.y)
        if angle < 0 { angle += 2 * .pi }
        let slot = min(all.count - 1, Int(angle / (2 * .pi) * CGFloat(all.count)))
        if all[slot] != length { length = all[slot] }
    }
}
