import SwiftUI
import AppKit

// Éléments repris de l'app iPhone, pour que les deux apps se ressemblent.

/// Texte foncé posé sur du blanc (boutons principaux, choix retenus).
extension Color {
    static let ink = Color(hex: 0x14103A)
}

/// L'initiale d'une personne sur une pastille nacrée, avec un anneau d'état au besoin.
struct Avatar: View {
    let name: String
    var size: CGFloat = 40
    var ring: Color? = nil

    var body: some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(Color.ink)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [Color(hex: 0xFFD6E8), Color(hex: 0xC9D8FF), Color(hex: 0xB8F0DF)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .padding(ring == nil ? 0 : 3)
            .overlay { if let ring { Circle().strokeBorder(ring, lineWidth: 2.5) } }
            .accessibilityHidden(true)
    }
}

/// La pastille des personnes qui ont contribué. Décorative : elle ne débloque rien.
struct SupportBadge: View {
    var body: some View {
        Label("Soutien", systemImage: "heart.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(LinearGradient(colors: [Color(hex: 0xFFD27A), Color(hex: 0xFF8FB8)], startPoint: .leading, endPoint: .trailing),
                        in: Capsule())
            .accessibilityLabel("Pastille Soutien")
    }
}

/// Le grand bouton blanc de l'iPhone : l'action principale d'un écran.
struct BigButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Content(configuration: configuration) }
    private struct Content: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false
        var body: some View {
            configuration.label
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Color.ink)
                .background(.white.opacity(configuration.isPressed ? 0.8 : hovered && enabled ? 0.92 : 1), in: Capsule())
                .opacity(enabled ? 1 : 0.45)
                .contentShape(Capsule())
                .onHover { hovered = $0 }
                .pressed(configuration.isPressed)
                .fading(Motion.enter, value: enabled)
        }
    }
}

/// Titre de section, comme sur iPhone.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.headline).accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Une carte translucide aux coins arrondis, comme les groupes de l'iPhone.
extension View {
    func group(radius: CGFloat = 18, opacity: Double = 0.12) -> some View {
        background(.white.opacity(opacity), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Icône carrée colorée, comme dans les Réglages de l'iPhone.
struct Tile: View {
    let icon: String
    let color: UInt32
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(Color(hex: color), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Une ligne de réglage : tuile, titre, détail, chevron. Toute la ligne se clique.
struct TileRow: View {
    let icon: String
    let color: UInt32
    let title: String
    var detail: String? = nil
    var value: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Tile(icon: icon, color: color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let detail { Text(detail).font(.caption).faded().lineLimit(2) }
                }
                Spacer(minLength: 8)
                if let value { Text(value).faded() }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).opacity(0.55)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14).frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverStyle(radius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Plusieurs lignes dans une seule carte. Placer un `RowDivider` entre deux lignes.
struct RowGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }.padding(4).group()
    }
}

struct RowDivider: View {
    var inset: CGFloat = 54
    var body: some View { Divider().overlay(.white.opacity(0.15)).padding(.leading, inset) }
}

// MARK: - Durée

/// Quatre crans, comme sur iPhone. « Ce soir » se calcule au moment de l'envoi.
enum PauseDuration: CaseIterable, Identifiable {
    case quarter, half, hour, midnight
    var id: Self { self }

    var label: String {
        switch self {
        case .quarter: "15 min"
        case .half: "30 min"
        case .hour: "1 h"
        case .midnight: String(localized: "Ce soir")
        }
    }

    var minutes: Int {
        switch self {
        case .quarter: return 15
        case .half: return 30
        case .hour: return 60
        case .midnight:
            let end = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86400)
            return max(1, Int(end.timeIntervalSinceNow / 60))
        }
    }
}

/// La roulette : on la fait tourner à la souris, aux flèches du clavier, ou on clique une durée en dessous.
struct Dial: View {
    @Binding var length: PauseDuration
    private let all = PauseDuration.allCases
    private let side: CGFloat = 200
    private let width: CGFloat = 16
    @FocusState private var focused: Bool

    private var index: Int { all.firstIndex(of: length) ?? 0 }
    private var fraction: CGFloat { CGFloat(index + 1) / CGFloat(all.count) }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: width)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(AngularGradient(colors: [Color(hex: 0xFFD25E), Color(hex: 0xFF6FAE), Color(hex: 0xFFD25E)], center: .center),
                            style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                // La poignée, au bout de l'arc, posée sur l'anneau.
                Circle().fill(.white).frame(width: width + 10, height: width + 10)
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    .overlay(Circle().strokeBorder(Color.ink.opacity(focused ? 0.6 : 0), lineWidth: 2))
                    .offset(y: -side / 2)
                    .rotationEffect(.degrees(Double(fraction) * 360))
                VStack(spacing: 0) {
                    Nimbus(mood: .pause, size: 52).accessibilityHidden(true)
                    Text(big).font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
                        .contentTransition(Motion.reduced ? .identity : .numericText())
                    Text(unit).font(.callout).faded()
                }
            }
            .frame(width: side, height: side)
            .padding(width / 2)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { turn(to: $0.location) })
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in step(-1); return .handled }
            .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in step(1); return .handled }
            .motion(Motion.move, value: index)
            .onChange(of: index) {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            }
            .accessibilityElement()
            .accessibilityLabel("Durée de la pause")
            .accessibilityValue(length == .midnight ? String(localized: "Ce soir, jusqu'à minuit") : length.label)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }

            HStack(spacing: 4) {
                ForEach(all) { l in
                    Button { length = l } label: {
                        Text(l.label)
                            .font(.system(size: 13, weight: l == length ? .bold : .regular))
                            .opacity(l == length ? 1 : 0.75)
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(HoverStyle(radius: 8))
                    .accessibilityAddTraits(l == length ? .isSelected : [])
                }
            }
            .frame(width: side + 60)
        }
        .frame(maxWidth: .infinity)
    }

    private var big: String {
        switch length {
        case .quarter: "15"
        case .half: "30"
        case .hour: "1"
        case .midnight: String(localized: "Ce soir")
        }
    }

    private var unit: String {
        switch length {
        case .quarter, .half: "minutes"
        case .hour: "heure"
        case .midnight: String(localized: "jusqu'à minuit")
        }
    }

    private func step(_ delta: Int) {
        length = all[min(max(index + delta, 0), all.count - 1)]
    }

    /// L'angle du pointeur, compté depuis le haut dans le sens horaire, donne le cran.
    private func turn(to p: CGPoint) {
        let c = (side + width) / 2
        var angle = atan2(p.x - c, c - p.y)
        if angle < 0 { angle += 2 * .pi }
        let slot = min(all.count - 1, Int(angle / (2 * .pi) * CGFloat(all.count)))
        if all[slot] != length { length = all[slot] }
    }
}

/// Un proche à qui envoyer la demande.
struct ContactChoice: View {
    let contact: TrustedContact
    let selected: Bool
    var note: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Avatar(name: contact.name, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(contact.name).font(.system(size: 14, weight: .semibold))
                    if let note { Text(note).font(.caption).faded() }
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                    .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12).frame(minHeight: 52)
            .background(.white.opacity(selected ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(selected ? 0.9 : 0), lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .fading(Motion.press, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Le champ « Pourquoi ? » : un vrai cadre, bien visible, à remplir soi-même.
struct ReasonBox: View {
    @Binding var text: String
    let placeholder: String
    var maxLength = 500
    @FocusState private var writing: Bool

    var body: some View {
        TextField("", text: $text, axis: .vertical)
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .lineLimit(3...6)
            .focused($writing)
            // macOS ignore la couleur d'un « prompt » : exemple dessiné à part.
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder).font(.system(size: 14)).foregroundStyle(.white.opacity(0.6))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .padding(12)
            .frame(minHeight: 84, alignment: .topLeading)
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(writing ? 0.9 : 0.45), lineWidth: writing ? 2 : 1.5))
            .contentShape(Rectangle())
            .onTapGesture { writing = true }
            .onChange(of: text) { if text.count > maxLength { text = String(text.prefix(maxLength)) } }
            .fading(Motion.press, value: writing)
    }
}
