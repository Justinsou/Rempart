import AppKit
import Combine

extension MascotMood {
    /// La pause l'emporte, puis ce qui casse la protection, puis l'attente.
    @MainActor static var current: MascotMood {
        let store = RulesStore.shared
        if !store.activeSessions.isEmpty { return .pause }
        if store.onboarded && !SystemHealth.shared.critical.isEmpty { return .broken }
        if !store.pendingRequests.isEmpty { return .waiting }
        return .calm
    }
}

/// Icône du Dock et de la barre des menus : suit l'humeur,
/// fait un petit bond au changement, puis reste immobile.
@MainActor
final class MascotIcons: ObservableObject {
    static let shared = MascotIcons()

    @Published private(set) var menuImage = NimbusArt.menuImage(.calm)
    private var shown: MascotMood?
    private var watching = Set<AnyCancellable>()
    private var timer: Timer?

    func start() {
        // `objectWillChange` précède le changement : on lit au tour suivant.
        Publishers.MergeMany(
            RulesStore.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            SystemHealth.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
                .map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
        .store(in: &watching)
        refresh()
    }

    private func refresh() {
        let mood = MascotMood.current
        if shown == mood { return }
        let first = shown == nil
        shown = mood
        timer?.invalidate()
        draw(mood, lift: 0)
        guard !first, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let start = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] timer in
            Task { @MainActor in
                let t = Date().timeIntervalSince(start)
                if t >= 1.5 { timer.invalidate() }
                let lift = t >= 1.5 ? 0 : abs(sin(t * .pi / 0.5)) * 9 * (1 - t / 1.5)
                self?.draw(mood, lift: CGFloat(lift))
            }
        }
    }

    private func draw(_ mood: MascotMood, lift: CGFloat) {
        menuImage = NimbusArt.menuImage(mood, lift: lift)
        let icon = NimbusArt.appIcon(mood, pixels: 256, lift: lift)
        NSApp.applicationIconImage = NSImage(cgImage: icon, size: NSSize(width: 128, height: 128))
    }
}
