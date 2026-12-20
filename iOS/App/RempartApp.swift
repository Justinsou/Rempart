import SwiftUI

@main
struct RempartApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var tips = TipStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(tips)
                .environment(\.locale, Locale(identifier: "fr_CA"))
                .preferredColorScheme(.dark)
                .tint(.white)
                .alert(AppInfo.name, isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })) {
                    Button("OK") {}
                } message: { Text(store.alert ?? "") }
                .onChange(of: phase) { _, new in if new == .active { store.refresh() } }
                .task {
                    // Échéances pendant que l'app est ouverte : fin de pause, demande sans réponse.
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(5))
                        if phase == .active { store.refresh() }
                    }
                }
        }
    }
}

/// L'app s'affiche d'abord sous l'accueil, puis l'accueil s'efface par-dessus.
/// Un fondu croisé laisserait passer le noir pendant un instant.
private struct RootView: View {
    @EnvironmentObject var store: AppStore
    /// Vide avant le premier affichage : on suit alors les données, sans montrer l'accueil à qui l'a déjà fait.
    @State private var welcomed: Bool?

    var body: some View {
        let welcoming = !(welcomed ?? store.data.onboarded)
        ZStack {
            if store.data.onboarded { MainView().accessibilityHidden(welcoming) }
            // Sans zIndex, l'app qui arrive se place au-dessus de l'accueil et le fondu ne se voit pas.
            if welcoming { OnboardingView().allowsHitTesting(!store.data.onboarded).transition(.opacity).zIndex(1) }
        }
        .onAppear { welcomed = store.data.onboarded }
        .onChange(of: store.data.onboarded) { _, done in
            guard done else { welcomed = false; return }
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(Motion.reduced ? .easeOut(duration: 0.12) : Motion.scene) { welcomed = true }
            }
        }
    }
}

struct MainView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        let mood = store.mood(.now)
        TabView(selection: $store.tab) {
            HomeView().tabItem { Label("Accueil", systemImage: "cloud.fill") }.tag(AppStore.Tab.home)
            BlocksView().tabItem { Label("Blocages", systemImage: "lock.fill") }.tag(AppStore.Tab.blocks)
            PauseView().tabItem { Label("Pauses", systemImage: "hourglass") }.tag(AppStore.Tab.pause)
            CircleView().tabItem { Label("Proches", systemImage: "person.2.fill") }.tag(AppStore.Tab.circle)
        }
        // On sent la situation changer, même sans regarder : demande partie, pause accordée, blocage remis.
        .sensoryFeedback(trigger: mood) { _, new in
            switch new {
            case .pause: .success
            case .waiting: .impact(weight: .light)
            case .calm: .impact(weight: .medium)
            default: nil
            }
        }
    }
}
