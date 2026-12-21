import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var support = SupportState.shared
    @State private var supporting = false
    @State private var celebrating = false
    @AppStorage("milestone7") private var celebrated = false

    var body: some View {
        let mood = store.mood(.now)
        NavigationStack {
            // Défile seulement si le texte est agrandi au point de ne plus tenir.
            GeometryReader { g in
                ScrollView {
                    VStack(spacing: 14) {
                        Spacer(minLength: 0)
                        NimbusView(mood: mood, size: 220)
                        // Le même Nimbus change d'humeur ; seul le texte en dessous est remplacé.
                        ZStack(alignment: .top) {
                            VStack(spacing: 14) { content(mood) }.id(mood).transition(Motion.swap)
                        }
                        Spacer(minLength: 0)
                        if mood == .calm, store.blockedCount > 0, support.invite.isDue(.now) {
                            SupportCard { supporting = true }.padding(.bottom, 12).transition(Motion.rise)
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: g.size.height)
                    .fading(Motion.scene, value: mood)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .safeAreaInset(edge: .bottom) {
                ZStack { button(mood).id(mood).transition(.opacity) }
                    .padding(.horizontal, 24).padding(.bottom, 20)
                    .fading(Motion.enter, value: mood)
            }
            .settingsButton()
            .moodBackground(mood)
        }
        .sheet(isPresented: $supporting) { SupportView() }
        .sheet(isPresented: $celebrating) { Milestone { celebrated = true; celebrating = false } give: {
            celebrated = true; celebrating = false
            Task { try? await Task.sleep(for: .milliseconds(450)); supporting = true }
        } }
        .task(id: mood) {
            // Une semaine après l'activation, une seule fois, quand tout est calme.
            guard mood == .calm, !celebrated, let since = store.data.since, Date.now.timeIntervalSince(since) >= 7 * 86400 else { return }
            try? await Task.sleep(for: .seconds(1))
            celebrating = true
        }
    }

    @ViewBuilder private func content(_ mood: MascotMood) -> some View {
        switch mood {
        case .pause:
            Text("En pause").bigTitle()
            if let end = store.data.pause?.end {
                Countdown(end: end) { store.refresh() }
                Text("Le blocage revient à \(end.formatted(date: .omitted, time: .shortened)).").opacity(0.85)
            }
        case .waiting:
            Text("Demande en attente").bigTitle()
            if let r = store.data.request, let c = r.contact {
                Text(String(localized: "\(c.name) a reçu ta demande. Sans réponse, elle expire à \(r.expires.formatted(date: .omitted, time: .shortened)).").tied)
                    .multilineTextAlignment(.center).opacity(0.85)
            }
        case .broken:
            Text("Blocage inactif").bigTitle()
            Text(String(localized: "\(AppInfo.name) n'a plus accès à Temps d'écran.").tied).multilineTextAlignment(.center).opacity(0.85)
        default:
            Text(store.blockedCount == 0 ? String(localized: "Rien n'est bloqué") : String(localized: "Protégé")).bigTitle()
            Text(store.blockedCount == 0 ? String(localized: "Choisis les apps qui te prennent trop de temps.").tied
                 : "\(store.blockedCount) blocage\(store.blockedCount > 1 ? "s" : "") · \(ready)")
                .multilineTextAlignment(.center).opacity(0.85)
        }
    }

    /// « Marie et Léo sont prêts ».
    private var ready: String {
        let names = store.data.contacts.filter { $0.isUsable(.now) && $0.leaving == nil }.map(\.name)
        switch names.count {
        case 0: return String(localized: "aucun proche prêt")
        case 1: return String(localized: "\(names[0]) est prêt")
        default: return names.dropLast().joined(separator: ", ") + String(localized: " et \(names.last!) sont prêts")
        }
    }

    @ViewBuilder private func button(_ mood: MascotMood) -> some View {
        switch mood {
        case .pause: Button("Rebloquer maintenant") { store.endPause() }.buttonStyle(BigButton())
        case .waiting: Button("Voir la demande") { store.tab = .pause }.buttonStyle(BigButton())
        case .broken: Button("Redonner l'accès") { Task { await store.authorize() } }.buttonStyle(BigButton())
        default:
            if store.blockedCount == 0 { Button("Choisir quoi bloquer") { store.tab = .blocks }.buttonStyle(BigButton()) }
            else { Button("Demander une pause") { store.tab = .pause }.buttonStyle(BigButton()) }
        }
    }
}

/// Les chiffres roulent chaque seconde. À zéro, l'écran passe tout de suite à la suite.
private struct Countdown: View {
    let end: Date
    let finished: () -> Void
    /// Suit la taille du texte choisie dans les réglages de l'iPhone.
    @ScaledMetric(relativeTo: .largeTitle) private var digits: CGFloat = 56

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(end.timeIntervalSince(context.date).rounded()))
            Text(Duration.seconds(left).formatted(.time(pattern: left >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                .font(.system(size: digits, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(Motion.reduced ? .identity : .numericText(countsDown: true))
                .motion(.snappy(duration: 0.3), value: left)
                .accessibilityLabel("Temps restant")
                .accessibilityValue(Duration.seconds(left).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
                .accessibilityAddTraits(.updatesFrequently)
        }
        .task(id: end) {
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow) + 0.2))
            if !Task.isCancelled { finished() }
        }
    }
}

/// Une semaine après l'activation. Le bouton principal remercie ; le don n'est qu'un lien.
private struct Milestone: View {
    let close: () -> Void
    let give: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            NimbusView(mood: .pause, size: 180)
            Text("7 JOURS").font(.footnote.weight(.bold)).tracking(1.5).note()
            Text(String(localized: "Une semaine avec \(AppInfo.name).").tied).bigTitle()
            Text("Bravo. C'est toi qui as tenu.").opacity(0.9)
            Spacer()
            Button("Merci Nimbus", action: close).buttonStyle(BigButton())
            HStack(spacing: 4) {
                Text("Envie de remercier Nimbus ?").note()
                Button("Faire un don", action: give).bold().underline().frame(minHeight: 44)
            }
            .font(.subheadline)
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
        .moodBackground(.pause)
        .sensoryFeedback(.success, trigger: true)
    }
}
