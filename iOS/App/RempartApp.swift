import SwiftUI

@main
struct RempartApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if store.data.onboarded { MainView() } else { OnboardingView() }
            }
            .environmentObject(store)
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

struct MainView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        TabView(selection: $store.tab) {
            HomeView().tabItem { Label("Accueil", systemImage: "cloud.fill") }.tag(AppStore.Tab.home)
            BlocksView().tabItem { Label("Blocages", systemImage: "lock.fill") }.tag(AppStore.Tab.blocks)
            PauseView().tabItem { Label("Pauses", systemImage: "hourglass") }.tag(AppStore.Tab.pause)
            CircleView().tabItem { Label("Proches", systemImage: "person.2.fill") }.tag(AppStore.Tab.circle)
        }
    }
}
