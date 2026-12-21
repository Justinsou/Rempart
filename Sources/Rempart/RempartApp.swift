import SwiftUI
import AppKit

enum Tab: String, CaseIterable, Identifiable {
    case dashboard, blocks, unlock, circle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dashboard: String(localized: "Accueil")
        case .blocks: String(localized: "Blocages")
        case .unlock: String(localized: "Pauses")
        case .circle: String(localized: "Proches")
        }
    }
    /// Mêmes icônes que la barre d'onglets de l'iPhone.
    var symbol: String {
        switch self {
        case .dashboard: "cloud.fill"
        case .blocks: "lock.fill"
        case .unlock: "hourglass"
        case .circle: "person.2.fill"
        }
    }
}

/// Les feuilles de la fenêtre principale.
enum AppSheet: String, Identifiable {
    case add, health, history, profile, contact, settings, support, link
    var id: String { rawValue }
}

@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var tab: Tab = .dashboard
    @Published var sheet: AppSheet?
    @Published var preselect: Set<String> = []
    var openWindow: (() -> Void)?

    func showMain(tab: Tab) {
        self.tab = tab
        sheet = nil
        NSApp.activate(ignoringOtherApps: true)
        if let w = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true }) {
            w.makeKeyAndOrderFront(nil)
        } else {
            openWindow?()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            _ = RulesStore.shared
            if !TestMode.isOn {
                AppBlocker.shared.start()
                WebBlocker.shared.start()
                PauseNotifier.askPermission()
            }
            ApprovalService.shared.start()
            SystemHealth.shared.refresh()
            MascotIcons.shared.start()
            Task { await SiteIcons.shared.prefetch(RulesStore.shared.sites.map(\.domain)) }
            for w in NSApp.windows where w.identifier?.rawValue.contains("main") == true {
                WindowKeepAlive.shared.watch(w)
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            QuitGuard.shared.shouldAllowTerminate() ? .terminateNow : .terminateCancel
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { AppRouter.shared.showMain(tab: AppRouter.shared.tab) } }
        return true
    }
}

@main
struct RempartApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = RulesStore.shared
    @StateObject private var router = AppRouter.shared
    @StateObject private var quitGuard = QuitGuard.shared
    @StateObject private var icons = MascotIcons.shared
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Immerseal", id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(router)
                .frame(minWidth: 720, minHeight: 580)
                .environment(\.locale, Fmt.locale)
                .background(KeepAliveWindow())
                .onAppear { router.openWindow = { openWindow(id: "main") } }
                .sheet(isPresented: $quitGuard.isPresented) {
                    QuitConfirmSheet()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 920, height: 700)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Réglages…") {
                    AppRouter.shared.showMain(tab: AppRouter.shared.tab)
                    AppRouter.shared.sheet = .settings
                }
                .keyboardShortcut(",")
            }
            CommandGroup(after: .appSettings) {
                Button("Soutenir Immerseal…") {
                    AppRouter.shared.showMain(tab: AppRouter.shared.tab)
                    AppRouter.shared.sheet = .support
                }
            }
            CommandGroup(replacing: .appTermination) {
                Button("Quitter Immerseal…") { QuitGuard.shared.requestQuit() }
                    .keyboardShortcut("q")
            }
            CommandMenu("Aller à") {
                ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, tab in
                    Button(tab.title) { AppRouter.shared.showMain(tab: tab) }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                }
            }
        }

        MenuBarExtra {
            MenuBarContent()
                .environmentObject(store)
        } label: {
            // Nimbus en couleur : son style et son humeur se lisent sans ouvrir l'app.
            Image(nsImage: icons.menuImage)
            if let s = store.activeSessions.first {
                Text(Fmt.clock(s.end.timeIntervalSince(store.now)))
            }
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var store: RulesStore
    var body: some View {
        if store.activeSessions.isEmpty {
            Text("Protection active")
        } else {
            Text("Pauses en cours")
            ForEach(store.activeSessions) { s in
                Text("\(s.items.map(store.name(for:)).joined(separator: ", ")) · \(Fmt.clock(s.end.timeIntervalSince(store.now)))")
            }
        }
        Divider()
        Button("Ouvrir Immerseal") { AppRouter.shared.showMain(tab: .dashboard) }
        Button("Demander une pause…") { AppRouter.shared.showMain(tab: .unlock) }
        Button("Réglages…") {
            AppRouter.shared.showMain(tab: AppRouter.shared.tab)
            AppRouter.shared.sheet = .settings
        }
        Divider()
        Button("Quitter Immerseal…") {
            AppRouter.shared.showMain(tab: .dashboard)
            QuitGuard.shared.requestQuit()
        }
    }
}
