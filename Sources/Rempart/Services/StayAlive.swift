import AppKit
import SwiftUI

/// Empêche le X de quitter : la fenêtre se cache, Immerseal reste actif.
@MainActor
final class WindowKeepAlive: NSObject, NSWindowDelegate {
    static let shared = WindowKeepAlive()
    private var watched = Set<ObjectIdentifier>()

    func watch(_ window: NSWindow) {
        let id = ObjectIdentifier(window)
        guard !watched.contains(id) else { return }
        watched.insert(id)
        window.delegate = self
        // Sans barre de titre visible, le fond doit permettre de déplacer la fenêtre.
        window.isMovableByWindowBackground = true
        // Le bouton rouge cache seulement — pas de Cmd+W destructeur.
        window.standardWindowButton(.closeButton)?.toolTip = String(localized: "Masquer Immerseal (reste actif)")
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

/// Structure SwiftUI pour attacher le délégué à la fenêtre hôte.
struct KeepAliveWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let w = view.window { WindowKeepAlive.shared.watch(w) }
        }
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        if let w = nsView.window { WindowKeepAlive.shared.watch(w) }
    }
}

/// Quitter Immerseal demande 30 secondes d'attente, puis de maintenir le bouton.
@MainActor
final class QuitGuard: ObservableObject {
    static let shared = QuitGuard()
    static let waitSeconds = 30

    @Published var isPresented = false
    @Published var countdown: Int = waitSeconds
    private var timer: Timer?
    private var allowOnce = false

    func requestQuit() {
        // La feuille est sur la fenêtre principale : on la ramène au premier plan.
        AppRouter.shared.showMain(tab: AppRouter.shared.tab)
        countdown = Self.waitSeconds
        isPresented = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                if self.countdown > 0 { self.countdown -= 1 }
                else { t.invalidate() }
            }
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        isPresented = false
        countdown = Self.waitSeconds
    }

    func confirm() {
        guard countdown <= 0 else { return }
        timer?.invalidate()
        isPresented = false
        Task {
            // macOS refuse de quitter tant qu'une feuille est attachée : on attend qu'elle soit repliée.
            for _ in 0..<40 where NSApp.windows.contains(where: { $0.attachedSheet != nil }) {
                try? await Task.sleep(for: .milliseconds(50))
            }
            allowOnce = true
            NSApp.terminate(nil)
            // Toujours là : l'autorisation ne doit pas servir plus tard sans attente.
            allowOnce = false
        }
    }

    private static var isSystemShutdown: Bool {
        guard let reason = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))?.enumCodeValue else { return false }
        return [kAELogOut, kAEReallyLogOut, kAERestart, kAEShutDown,
                kAEShowRestartDialog, kAEShowShutdownDialog]
            .map { OSType($0) }.contains(reason)
    }

    /// Appelé par AppDelegate : autorise une seule fois après confirmation.
    func shouldAllowTerminate() -> Bool {
        // Ne jamais retenir une fermeture de session, un redémarrage ou une extinction du Mac.
        // Le service système continue de bloquer de son côté.
        if Self.isSystemShutdown { return true }
        if allowOnce {
            allowOnce = false
            return true
        }
        requestQuit()
        return false
    }
}

struct QuitConfirmSheet: View {
    @ObservedObject private var quitGuard = QuitGuard.shared

    var body: some View {
        VStack(spacing: 14) {
            Nimbus(mood: .broken, size: 100)
            Text("Quitter Immerseal ?").font(.title2.bold())
            Text(HostsHelperInstaller.isInstalled
                 ? "La protection permanente continuera de bloquer apps et sites, mais tu perdras la redirection dans le navigateur et les demandes de pause."
                 : "Sans Immerseal, tes apps et sites ne seront plus bloqués.")
                .multilineTextAlignment(.center)
                .faded()
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: Double(QuitGuard.waitSeconds - quitGuard.countdown),
                         total: Double(QuitGuard.waitSeconds))
                .tint(.white)
                .motion(.linear(duration: 1), value: quitGuard.countdown)
            Text(quitGuard.countdown > 0 ? "Encore \(quitGuard.countdown) s avant de pouvoir quitter" : "Maintiens le bouton ou la barre d'espace")
                .font(.callout.monospacedDigit())
                .contentTransition(Motion.reduced ? .identity : .numericText(countsDown: true))
                .motion(Motion.enter, value: quitGuard.countdown)
                .faded()
            Button("Rester protégé") { quitGuard.cancel() }
                .buttonStyle(PrimaryPill(tint: Ambiance.broken.color, wide: true))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
            HoldButton(title: String(localized: "Maintenir pour quitter")) { quitGuard.confirm() }
                .disabled(quitGuard.countdown > 0)
        }
        .padding(28)
        .frame(width: 360)
        .foregroundStyle(.white)
        .presentationBackground(Ambiance.broken.color)
        .preferredColorScheme(.dark)
        .onExitCommand { quitGuard.cancel() }
    }
}
