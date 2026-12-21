import SwiftUI
import AppKit

/// Les mouvements de l'app, au même endroit. Courts, et absents si « Réduire les animations » est activé.
/// Une action fréquente ou faite au clavier (changer d'onglet avec ⌘1, filtrer) ne s'anime pas.
enum Motion {
    static var reduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || TestMode.lessMotion
    }
    static let press = Animation.easeOut(duration: 0.12)
    static let enter = Animation.easeOut(duration: 0.2)
    /// Déplacement : onglet, liste qui se referme.
    static let move = Animation.snappy(duration: 0.28)
    /// Petit dépassement, pour ce qui est rare : un crochet, une pastille.
    static let pop = Animation.spring(duration: 0.3, bounce: 0.4)
    /// Passage d'une situation à l'autre.
    static let scene = Animation.easeInOut(duration: 0.35)

    /// Ligne ajoutée ou retirée.
    static var row: AnyTransition {
        reduced ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .top))
    }
    static var popIn: AnyTransition {
        reduced ? .opacity : .opacity.combined(with: .scale(scale: 0.4))
    }
    /// Message qui arrive d'en dessous.
    static var rise: AnyTransition {
        reduced ? .opacity : .opacity.combined(with: .offset(y: 8))
    }
    /// Un texte en remplace un autre : léger flou.
    static var swap: AnyTransition {
        reduced ? .opacity : AnyTransition(.blurReplace)
    }
}

extension View {
    func motion<V: Equatable>(_ animation: Animation, value: V) -> some View {
        self.animation(Motion.reduced ? nil : animation, value: value)
    }
    /// Comme `motion`, mais garde un fondu court quand les animations sont réduites.
    /// Seulement là où rien ne se déplace.
    func fading<V: Equatable>(_ animation: Animation, value: V) -> some View {
        self.animation(Motion.reduced ? .easeOut(duration: 0.12) : animation, value: value)
    }
    /// S'enfonce un peu sous le clic.
    func pressed(_ on: Bool) -> some View {
        scaleEffect(on && !Motion.reduced ? 0.97 : 1).motion(Motion.press, value: on)
    }
}

/// Bouton sans décor qui s'enfonce quand même.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressed(configuration.isPressed)
    }
}

/// Ligne, icône ou carte cliquable : s'éclaire au survol, s'enfonce au clic.
struct HoverStyle: ButtonStyle {
    var radius: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, radius: radius)
    }
    private struct Content: View {
        let configuration: Configuration
        let radius: CGFloat
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false
        var body: some View {
            configuration.label
                .background(.white.opacity(!enabled ? 0 : configuration.isPressed ? 0.16 : hovered ? 0.1 : 0),
                            in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .onHover { hovered = $0 }
                .pressed(configuration.isPressed)
                .fading(Motion.press, value: hovered)
        }
    }
}

// MARK: - Confirmation brève

/// « youtube.com est bloqué », en bas de la fenêtre, puis plus rien.
@MainActor
final class Flash: ObservableObject {
    static let shared = Flash()

    struct Note: Identifiable {
        let id = UUID()
        let text: String
        let locks: Bool
        let undo: (() -> Void)?
    }
    @Published private(set) var note: Note?
    private var hiding: Task<Void, Never>?

    func blocked(_ name: String) { show(Note(text: String(localized: "\(name) est bloqué"), locks: true, undo: nil), seconds: 2.4) }
    /// Remettre un blocage est toujours permis : on peut donc annuler un retrait.
    func removed(_ name: String, undo: @escaping () -> Void) {
        show(Note(text: String(localized: "\(name) n'est plus bloqué"), locks: false, undo: undo), seconds: 6)
    }
    func hide() { hiding?.cancel(); note = nil }

    private func show(_ note: Note, seconds: Double) {
        self.note = note
        AccessibilityNotification.Announcement(note.text).post()
        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self.note = nil }
        }
    }
}

struct FlashBar: ViewModifier {
    /// Faux sous une feuille : c'est elle qui montre la confirmation.
    var active = true
    @ObservedObject private var flash = Flash.shared

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            ZStack {
                if active, let note = flash.note {
                    Capsule(note: note).id(note.id).transition(Motion.rise)
                }
            }
            .padding(.bottom, 18)
            .fading(Motion.enter, value: flash.note?.id)
        }
    }

    private struct Capsule: View {
        let note: Flash.Note
        @State private var closed = false

        var body: some View {
            HStack(spacing: 8) {
                Image(systemName: note.locks == closed ? "lock.fill" : "lock.open.fill")
                    .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(note.text).lineLimit(1)
                if let undo = note.undo {
                    Button("Annuler") { undo(); Flash.shared.hide() }
                        .buttonStyle(.plain).fontWeight(.bold).underline()
                        .padding(.horizontal, 8).padding(.vertical, 10).contentShape(Rectangle())
                        .padding(.vertical, -10).padding(.trailing, -8)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Ambiance.calm.color)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.white, in: SwiftUI.Capsule())
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            // Le cadenas se ferme (ou s'ouvre) juste après l'arrivée.
            .task {
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(Motion.reduced ? nil : Motion.enter) { closed = true }
            }
        }
    }
}

// MARK: - Maintenir pour confirmer

/// Se remplit tant qu'on maintient, revient si on lâche. Souris, barre d'espace ou VoiceOver.
struct HoldButton: View {
    let title: String
    var seconds = 1.2
    let action: () -> Void

    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    @State private var holding = false
    @State private var run: Task<Void, Never>?

    var body: some View {
        // Un clic bref ne fait rien : c'est l'appui maintenu qui compte.
        Button(title) {}
            .buttonStyle(Fill(holding: holding, focused: focused, enabled: enabled, seconds: seconds, pressed: hold))
            .focusable(enabled, interactions: .edit)
            .focused($focused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.space], phases: .all) { press in
                if press.phase == .up { hold(false) } else if press.phase == .down { hold(true) }
                return .handled
            }
            .onChange(of: enabled, initial: true) { if enabled { focused = true } }
            .onChange(of: focused) { if !focused { hold(false) } }
            .onDisappear { run?.cancel() }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            // Maintenir n'a pas de sens avec VoiceOver : l'activer suffit.
            .accessibilityAction { if enabled { action() } }
    }

    private struct Fill: ButtonStyle {
        let holding: Bool, focused: Bool, enabled: Bool
        let seconds: Double
        let pressed: (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.4))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background {
                    ZStack {
                        Color.white.opacity(0.14)
                        Color(hex: 0xC2345E)
                            .scaleEffect(x: holding || Motion.reduced ? 1 : 0, anchor: .leading)
                            .opacity(holding || !Motion.reduced ? 1 : 0)
                    }
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(focused ? 0.9 : 0.2), lineWidth: focused ? 1.5 : 0.5))
                // Progression : vitesse constante en avançant, retour rapide si on lâche.
                .animation(holding ? .linear(duration: seconds) : .easeOut(duration: 0.2), value: holding)
                .contentShape(Capsule())
                .onChange(of: configuration.isPressed) { pressed(configuration.isPressed) }
        }
    }

    private func hold(_ on: Bool) {
        guard on != holding, enabled || !on else { return }
        holding = on
        run?.cancel()
        guard on else { return }
        run = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            action()
        }
    }
}
