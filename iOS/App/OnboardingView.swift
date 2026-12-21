import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var step = 0

    var body: some View {
        ZStack {
            switch step {
            case 0, 1:
                // Le même écran : Nimbus change d'humeur entre les deux étapes.
                welcome.transition(.opacity)
            case 2:
                form("Quoi bloquer ?", next: "Continuer", missing: store.blockedCount > 0 ? nil : "Choisis au moins une app ou un site.", action: { go(3) }) { BlockSections() }
                    .transition(arrive)
            case 3 where AppStore.usesCloud:
                form("Ton compte", next: "Continuer", missing: store.session == nil ? "Crée ton compte ou connecte-toi." : nil, action: { go(4) }) { AccountSections() }
                    .transition(arrive)
            default:
                form("Tes proches", next: "Activer le blocage", missing: store.data.contacts.isEmpty ? "Ajoute au moins un proche." : nil, action: store.finishOnboarding) { ContactSections() }
                    .transition(arrive)
            }
        }
        .moodBackground(step == 1 ? .waiting : .calm)
    }

    private var total: Int { AppStore.usesCloud ? 5 : 4 }

    private var arrive: AnyTransition { .asymmetric(insertion: Motion.rise, removal: .opacity) }

    private func go(_ next: Int) {
        withAnimation(Motion.reduced ? .easeOut(duration: 0.12) : Motion.scene) { step = next }
    }

    private var welcome: some View {
        let access = step == 1
        return VStack(spacing: 14) {
            Spacer()
            NimbusView(mood: access ? .waiting : .calm, size: 220)
            ZStack(alignment: .top) {
                VStack(spacing: 14) {
                    Text(access ? "Accès à Temps d'écran".tied : "Salut, moi c'est Nimbus".tied).bigTitle()
                    Text(access ? "C'est iOS qui bloque les apps que tu choisis. Ta liste reste sur ton iPhone.".tied
                         : "Choisis les apps qui te prennent trop de temps. Pour les rouvrir, il faudra l'accord d'un proche.".tied).opacity(0.9)
                }
                .id(access).transition(Motion.swap)
            }
            Spacer()
            VStack(spacing: 8) {
                Button(access ? "Donner l'accès" : "Commencer") {
                    guard access else { return go(1) }
                    Task { await store.authorize(); if store.authorized { go(2) } }
                }
                .buttonStyle(BigButton())
                #if targetEnvironment(simulator)
                if access { Button("Continuer sans blocage (simulateur)") { go(2) }.padding(.top, 8) }
                #endif
                Text("Étape \(access ? 2 : 1) sur \(total)").font(.footnote).note()
            }
            .padding(.bottom, 20)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private func form(_ title: String, next: String, missing: String?, action: @escaping () -> Void, @ViewBuilder rows: () -> some View) -> some View {
        NavigationStack {
            List { rows() }
                .navigationTitle(title)
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Retour", systemImage: "chevron.left") { go(step - 1) } } }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 8) {
                        Button(next, action: action).buttonStyle(BigButton()).disabled(missing != nil)
                        Text([missing, "Étape \(min(step + 1, total)) sur \(total)"].compactMap { $0 }.joined(separator: " · ")).font(.footnote).note()
                    }
                    .bottomBar()
                }
                .moodBackground(.calm)
        }
    }
}
