import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        let mood = store.mood(.now)
        VStack(spacing: 14) {
            Spacer()
            NimbusView(mood: mood, size: 220)
            content(mood)
            Spacer()
            button(mood).padding(.bottom, 20)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .moodBackground(mood)
    }

    @ViewBuilder private func content(_ mood: MascotMood) -> some View {
        switch mood {
        case .pause:
            Text("En pause").font(.largeTitle.bold())
            if let end = store.data.pause?.end {
                Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                    .font(.system(size: 56, weight: .semibold, design: .rounded)).monospacedDigit()
                    .multilineTextAlignment(.center)
                Text("Le blocage revient à \(end.formatted(date: .omitted, time: .shortened)).").opacity(0.85)
            }
        case .waiting:
            Text("Demande en attente").font(.largeTitle.bold())
            if let c = store.data.request?.currentContact(.now) { Text("C'est au tour de \(c.name) de répondre.").opacity(0.85) }
        case .broken:
            Text("Blocage inactif").font(.largeTitle.bold())
            Text("\(AppInfo.name) n'a plus accès à Temps d'écran.").multilineTextAlignment(.center).opacity(0.85)
        default:
            Text(store.blockedCount == 0 ? "Rien n'est bloqué" : "Protégé").font(.largeTitle.bold())
            Text(store.blockedCount == 0 ? "Choisis les apps qui te prennent trop de temps."
                 : "\(store.blockedCount) blocage\(store.blockedCount > 1 ? "s" : "") en place.")
                .multilineTextAlignment(.center).opacity(0.85)
        }
    }

    @ViewBuilder private func button(_ mood: MascotMood) -> some View {
        switch mood {
        case .pause: EmptyView()
        case .waiting: Button("Voir la demande") { store.tab = .pause }.buttonStyle(BigButton())
        case .broken: Button("Redonner l'accès") { Task { await store.authorize() } }.buttonStyle(BigButton())
        default:
            if store.blockedCount == 0 { Button("Choisir quoi bloquer") { store.tab = .blocks }.buttonStyle(BigButton()) }
            else { Button("Demander une pause") { store.tab = .pause }.buttonStyle(BigButton()) }
        }
    }
}
