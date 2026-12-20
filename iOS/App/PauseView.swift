import SwiftUI

struct PauseView: View {
    @EnvironmentObject var store: AppStore
    @State private var length = PauseLength.quarter
    @State private var message = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            List {
                if store.data.isPaused(.now), let end = store.data.pause?.end {
                    Section { Text("Ta pause finit à \(end.formatted(date: .omitted, time: .shortened)).") }.rowGlass()
                } else if let r = store.data.request, r.status == .pending { pending(r) } else { form }
            }
            .navigationTitle("Pauses")
            .moodBackground()
        }
    }

    @ViewBuilder private var form: some View {
        if let note = lastAnswer { Section { Text(note) }.rowGlass() }
        Section(header: Text("Durée").note()) {
            Picker("Durée", selection: $length) { ForEach(PauseLength.allCases) { Text($0.label).tag($0) } }
                .pickerStyle(.segmented)
        }.rowGlass()
        Section(header: Text("Raison (facultative)").note()) {
            TextField("Pourquoi cette pause ?", text: $message, axis: .vertical).lineLimit(2...4)
        }.rowGlass()
        Section {
            Button(sending ? "Envoi…" : "Envoyer la demande") {
                sending = true
                Task {
                    await store.ask(minutes: length.minutes(from: .now), message: message)
                    sending = false
                    if store.data.request?.status == .pending { message = "" }
                }
            }
            .buttonStyle(BigButton()).disabled(sending)
            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        } footer: { Text(order).note() }
        #if DEBUG
        if !store.data.contacts.contains(where: { $0.isUsable(.now) }) {
            Section(header: Text("Démo").note()) { Button("Sauter l'heure d'attente du proche") { store.demoSkipDelay() } }.rowGlass()
        }
        #endif
    }

    private var order: String {
        let names = store.data.contacts.filter { $0.isUsable(.now) }.map(\.name)
        guard let first = names.first else { return "Un proche peut recevoir une demande une heure après son ajout." }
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
