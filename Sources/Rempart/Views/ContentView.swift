import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: RulesStore
    @EnvironmentObject var router: AppRouter
    @ObservedObject private var health = SystemHealth.shared

    /// La fenêtre et Nimbus lisent la même humeur.
    private var ambiance: Ambiance { Ambiance(MascotMood.current) }

    /// Part restante de la pause qui finira en dernier : c'est elle qui fait la marée.
    private var tide: Double? {
        guard let s = store.activeSessions.last else { return nil }
        let total = max(1, s.end.timeIntervalSince(s.start))
        return min(1, max(0, s.end.timeIntervalSince(store.now) / total))
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
                .overlay(alignment: .trailing) { SettingsButton().padding(.trailing, 16).padding(.top, 8) }
            Group {
                switch router.tab {
                case .dashboard: DashboardView()
                case .blocks: BlocksView()
                case .unlock: UnlockView()
                case .circle: CircleView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .softEdges(bottom: false)
        }
        .ignoresSafeArea(edges: .top)
        .foregroundStyle(.white)
        .background(AmbientBackground(ambiance: ambiance, tide: tide))
        .environmentObject(health)
        .preferredColorScheme(.dark)
        .onAppear { health.refresh() }
        .onChange(of: router.tab) { health.refresh() }
        .onChange(of: store.contacts) { health.refresh() }
        .onChange(of: store.ownHandles) { health.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            health.refresh()
        }
        .background {
            // Feuille d'accueil sur une vue à part : deux feuilles sur la même vue se gênent.
            Color.clear.sheet(isPresented: Binding(get: { !store.onboarded }, set: { _ in })) {
                OnboardingView().environmentObject(store).interactiveDismissDisabled()
            }
        }
        .sheet(item: $router.sheet) { sheet in
            Group {
                switch sheet {
                case .add: AddSheet()
                case .health: HealthSheet(health: health)
                case .history: HistorySheet()
                case .profile: ProfileSheet()
                case .contact: ContactSheet()
                case .settings: SettingsSheet()
                case .support: SupportSheet()
                case .link: LinkSheet()
                }
            }
            .environmentObject(store)
            .environmentObject(router)
            .environment(\.locale, Fmt.locale)
        }
        .modifier(BlockConfirmAlert(active: router.sheet != .add))
    }
}

/// Quatre destinations, en haut. Les boutons système restent à gauche.
private struct TopBar: View {
    @EnvironmentObject var router: AppRouter
    @EnvironmentObject var store: RulesStore
    @Namespace private var pill
    /// La pastille glisse au clic. Au clavier (⌘1 à ⌘4), l'onglet change d'un coup.
    @State private var clicked = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Tab.allCases) { tab in
                let on = router.tab == tab
                Button { clicked = true; router.tab = tab } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol).font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                        Text(tab.title)
                        if tab == .unlock && !store.pendingRequests.isEmpty {
                            Circle().fill(.white).frame(width: 6, height: 6)
                                .transition(Motion.popIn)
                        }
                    }
                    .font(.system(size: 13, weight: on ? .semibold : .regular))
                    .padding(.horizontal, 14).padding(.vertical, 5)
                    .matchedGeometryEffect(id: tab, in: pill)
                    .contentShape(Capsule())
                }
                .buttonStyle(HoverStyle(radius: 14))
                .focusEffectDisabled()
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityLabel(tab == .unlock && !store.pendingRequests.isEmpty
                                    ? String(localized: "\(tab.title), une demande en attente") : tab.title)
            }
        }
        // Une seule pastille, posée sur l'onglet choisi.
        .background {
            Capsule().fill(.white.opacity(0.22)).matchedGeometryEffect(id: router.tab, in: pill, isSource: false)
        }
        .motion(Motion.pop, value: store.pendingRequests.isEmpty)
        .animation(clicked && !Motion.reduced ? Motion.move : nil, value: router.tab)
        .onChange(of: router.tab) { clicked = false }
        .padding(4)
        .glass(radius: 20)
        .frame(maxWidth: .infinity)
        .padding(.top, 12).padding(.bottom, 4)
    }
}

private struct SettingsButton: View {
    @EnvironmentObject var router: AppRouter

    var body: some View {
        Button { router.sheet = .settings } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 34)
                .glass(radius: 17)
                .contentShape(Circle())
        }
        .buttonStyle(HoverStyle(radius: 17))
        .focusEffectDisabled()
        .help("Réglages (⌘,)")
        .accessibilityLabel("Réglages")
    }
}

/// Cadre commun des feuilles : titre, « Terminé », fond calme.
struct SheetFrame<Content: View>: View {
    let title: String
    var height: CGFloat = 520
    var close = String(localized: "Terminé")
    @ViewBuilder var content: Content
    @EnvironmentObject var router: AppRouter

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button(close) { router.sheet = nil }
                    .buttonStyle(GlassPill())
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 520, height: height)
        .foregroundStyle(.white)
        .presentationBackground(Ambiance.sheet)
        .preferredColorScheme(.dark)
    }
}
