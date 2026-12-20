import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var support = SupportState.shared
    @State private var supporting = false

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
                            SupportCard { supporting = true }.padding(.bottom, 12)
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
            if let c = store.data.request?.currentContact(.now) { Text("C'est au tour de \(c.name) de répondre.").opacity(0.85) }
        case .broken:
            Text("Blocage inactif").bigTitle()
            Text("\(AppInfo.name) n'a plus accès à Temps d'écran.".tied).multilineTextAlignment(.center).opacity(0.85)
        default:
            Text(store.blockedCount == 0 ? "Rien n'est bloqué" : "Protégé").bigTitle()
            Text(store.blockedCount == 0 ? "Choisis les apps qui te prennent trop de temps.".tied
                 : "\(store.blockedCount) blocage\(store.blockedCount > 1 ? "s" : "") en place.")
                .multilineTextAlignment(.center).opacity(0.85)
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

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(end.timeIntervalSince(context.date).rounded()))
            Text(Duration.seconds(left).formatted(.time(pattern: left >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                .font(.system(size: 56, weight: .semibold, design: .rounded)).monospacedDigit()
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
