import SwiftUI

struct PauseView: View {
    @EnvironmentObject var store: AppStore
    @State private var length = PauseLength.quarter
    @State private var message = ""
    @State private var sending = false
    @State private var outgoing: Outgoing?

    var body: some View {
        NavigationStack {
            List {
                if store.data.isPaused(.now), let end = store.data.pause?.end {
                    Section { Text("Ta pause finit à \(end.formatted(date: .omitted, time: .shortened)).") }.rowGlass()
                } else if let r = store.data.request, r.status == .pending { pending(r) } else { form }
            }
            .motion(Motion.move, value: phase)
            .navigationTitle("Pauses")
            .settingsButton()
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { ZStack(alignment: .bottom) { action }.fading(Motion.enter, value: phase) }
            .moodBackground()
            .share($outgoing)
        }
    }

    /// Formulaire, demande envoyée, ou pause : l'écran glisse de l'un à l'autre.
    private var phase: Int {
        store.data.isPaused(.now) ? 2 : store.data.request?.status == .pending ? 1 : 0
    }

    @ViewBuilder private var form: some View {
        Intro(text: "Besoin d'une app bloquée ? Demande une pause : un proche l'accepte ou la refuse, puis tout se rebloque à la fin.")
        if let note = lastAnswer { Section { Text(note) }.rowGlass() }
        Section(header: Text("Combien de temps ?").note()) {
            Picker("Durée", selection: $length) { ForEach(PauseLength.allCases) { Text($0.label).tag($0) } }
                .pickerStyle(.segmented)
        }.rowGlass()
        Section(header: Text("Pourquoi ? (facultatif)").note(), footer: Text("Ton proche verra cette phrase.").note()) {
            TextField("Raison", text: $message, prompt: Text("Pourquoi cette pause ?").foregroundStyle(.white.opacity(0.7)), axis: .vertical).lineLimit(2...4)
        }.rowGlass()
        #if DEBUG
        if !store.data.contacts.contains(where: { $0.isUsable(.now) }) {
            Section(header: Text("Démo").note()) { Button("Sauter l'heure d'attente du proche") { store.demoSkipDelay() } }.rowGlass()
        }
        #endif
    }

    /// Une seule action principale, toujours atteignable au pouce.
    @ViewBuilder private var action: some View {
        if store.data.isPaused(.now) {
            Button("Rebloquer maintenant") { store.endPause() }.buttonStyle(BigButton()).bottomBar()
        } else if store.data.request?.status != .pending {
            VStack(spacing: 8) {
                Button(sending ? "Envoi…" : "Envoyer la demande", action: send)
                    .buttonStyle(BigButton())
                    .disabled(sending || !store.data.contacts.contains { $0.isUsable(.now) })
                Text(order).font(.footnote).note().multilineTextAlignment(.center)
            }
            .bottomBar()
        }
    }

    private func send() {
        sending = true
        Task {
            await store.ask(minutes: length.minutes(from: .now), message: message)
            sending = false
            if store.data.request?.status == .pending {
                message = ""
                outgoing = store.requestMessage()
            }
        }
    }

    private var order: String {
        let names = store.data.contacts.filter { $0.isUsable(.now) }.map(\.name)
        guard let first = names.first else {
            guard let date = store.data.contacts.map(\.usableAt).min() else { return "Ajoute d'abord un proche." }
            return "Ton proche pourra recevoir une demande à partir de \(date.formatted(date: .omitted, time: .shortened))."
        }
        return names.count == 1 ? "La demande ira à \(first)." : "Ordre : \(names.joined(separator: ", puis ")). Chaque proche a 10 minutes pour répondre."
    }

    private var lastAnswer: String? {
        switch store.data.request?.status {
        case .denied: "Ton proche a dit non cette fois-ci."
        case .expired: "Personne n'a répondu à temps. Tu peux redemander."
        default: nil
        }
    }

    @ViewBuilder private func pending(_ r: PauseRequest) -> some View {
        let current = r.currentContact(.now)
        Section(header: Text("Pause demandée : \(r.minutes < 60 ? "\(r.minutes) min" : "\(r.minutes / 60) h \(r.minutes % 60 == 0 ? "" : String(format: "%02d", r.minutes % 60))")").note()) {
            ForEach(r.contacts) { c in
                HStack {
                    Text(c.name)
                    Spacer()
                    if c.id == current?.id { Text("À son tour").font(.subheadline.bold()) }
                }
            }
            if !r.message.isEmpty { Text("« \(r.message) »").opacity(0.85) }
        }.rowGlass()
        if let next = store.requestMessage() {
            Section {
                Button("Envoyer le lien à \(next.contact.name)", systemImage: "square.and.arrow.up") { outgoing = next }
            } footer: {
                Text("Ton proche répond depuis le lien du message. Si personne ne répond en 10 minutes, écris au suivant.").note()
            }.rowGlass()
        }
        if store.isReviewer {
            Section { Text("Compte de démonstration : le proche fictif accepte dans quelques secondes.") }.rowGlass()
        }
        Section { Button("Annuler la demande") { store.cancelRequest() } } footer: {
            Text("Sans réponse, elle expire à \(r.created.addingTimeInterval(PauseRequest.lifetime).formatted(date: .omitted, time: .shortened)).").note()
        }.rowGlass()
        #if DEBUG
        Section {
            Button("Répondre oui") { store.answer(r.id, approved: true) }
            Button("Répondre non") { store.answer(r.id, approved: false) }
        } header: { Text("Démo").note() } footer: {
            Text("Version de développement : rien n'a été envoyé. Réponds ici à la place de ton proche.").note()
        }.rowGlass()
        #endif
    }
}
