import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0

    var body: some View {
        Group {
            switch step {
            case 0:
                intro(.calm, "Salut, moi c'est Nimbus", "Choisis les apps qui te prennent trop de temps. Pour les rouvrir, il faudra l'accord d'un proche.") {
                    Button("Commencer") { step = 1 }.buttonStyle(BigButton())
                }
            case 1:
                intro(.waiting, "Accès à Temps d'écran", "C'est iOS qui bloque les apps que tu choisis. Ta liste reste sur ton iPhone.") {
                    Button("Donner l'accès") { Task { await store.authorize(); if store.authorized { step = 2 } } }.buttonStyle(BigButton())
                    #if targetEnvironment(simulator)
                    Button("Continuer sans blocage (simulateur)") { step = 2 }.padding(.top, 8)
                    #endif
                }
            case 2:
                form("Quoi bloquer ?", next: "Continuer", ready: store.blockedCount > 0, action: { step = 3 }) { BlockSections() }
            default:
                form("Tes proches", next: "Activer le blocage", ready: !store.data.contacts.isEmpty, action: store.finishOnboarding) { ContactSections() }
            }
        }
    }

    private func intro(_ mood: MascotMood, _ title: String, _ text: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 14) {
            Spacer()
            NimbusView(mood: mood, size: 220)
            Text(title).font(.largeTitle.bold())
            Text(text).opacity(0.9)
            Spacer()
            VStack { buttons() }.padding(.bottom, 20)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .moodBackground(mood)
    }

    private func form(_ title: String, next: String, ready: Bool, action: @escaping () -> Void, @ViewBuilder rows: () -> some View) -> some View {
        NavigationStack {
            List { rows() }
                .navigationTitle(title)
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Retour", systemImage: "chevron.left") { step -= 1 } } }
                .safeAreaInset(edge: .bottom) {
                    Button(next, action: action).buttonStyle(BigButton()).disabled(!ready).padding(.horizontal, 24).padding(.bottom, 12)
                }
                .moodBackground(.calm)
        }
    }
}
