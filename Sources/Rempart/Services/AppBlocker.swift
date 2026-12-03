import AppKit
import SwiftUI

@MainActor
final class AppBlocker {
    static let shared = AppBlocker()
    private var timer: Timer?
    private var overlay: NSWindow?
    private var lastShown: [String: Date] = [:]

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            Task { @MainActor in self?.check(app) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                    self?.check(app)
                }
            }
        }
    }

    private func check(_ app: NSRunningApplication) {
        guard let id = app.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, !BlockPolicy.protectedBundleIDs.contains(id),
              !app.isTerminated,
              RulesStore.shared.isAppBlocked(id) else { return }
        let name = app.localizedName ?? id
        let icon = app.icon
        app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if !app.isTerminated { app.forceTerminate() }
        }
        // Évite de recompter / réafficher en boucle pendant la fermeture
        if let last = lastShown[id], Date().timeIntervalSince(last) < 4 { return }
        lastShown[id] = Date()
        RulesStore.shared.recordBlock()
        showOverlay(title: name, icon: icon, key: "app:" + id)
    }

    func showOverlay(title: String, icon: NSImage?, key: String) {
        overlay?.close()
        let view = BlockOverlayView(title: title, icon: icon) { [weak self] in
            self?.overlay?.close()
            // L'app bloquée est déjà cochée sur la page Débloquer.
            AppRouter.shared.preselect = [key]
            AppRouter.shared.showMain(tab: .unlock)
        } dismiss: { [weak self] in
            self?.overlay?.close()
        }
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.styleMask = [.titled, .fullSizeContentView, .closable]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.isMovableByWindowBackground = true
        w.level = .floating
        w.isReleasedWhenClosed = false
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        overlay = w
    }
}

struct BlockOverlayView: View {
    let title: String
    let icon: NSImage?
    let unlock: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Nimbus(mood: .blocked, size: 140)
                if let icon {
                    Image(nsImage: icon).resizable()
                        .frame(width: 44, height: 44)
                        .accessibilityHidden(true)
                }
            }
            Text("\(title) attendra")
                .font(.system(size: 24, weight: .semibold))
                .multilineTextAlignment(.center)
            Text("Tu l'as bloqué à tête reposée.")
                .faded()
            VStack(spacing: 10) {
                // Le choix par défaut (Retour) est celui qui tient l'engagement.
                Button("Compris", action: dismiss)
                    .buttonStyle(PrimaryPill(tint: Ambiance.blocked.color, wide: true))
                    .keyboardShortcut(.defaultAction)
                Button("Demander une pause", action: unlock)
                    .buttonStyle(.plain)
                    .font(.system(size: 13))
                    .faded()
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 30)
        .padding(.top, 14).padding(.bottom, 22)
        .frame(width: 320)
        .foregroundStyle(.white)
        .background {
            ZStack {
                Ambiance.blocked.color
                LivingGlow(ambiance: .blocked)
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .onExitCommand(perform: dismiss)
    }
}
