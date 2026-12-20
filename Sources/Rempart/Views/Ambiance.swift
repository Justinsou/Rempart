import SwiftUI

// Direction « immersive » : la fenêtre entière prend la couleur de la situation,
// et une pause se lit comme une marée ambre que l'indigo reprend peu à peu.

/// Une situation, une couleur. Toutes assez sombres pour du texte blanc.
/// La couleur n'est jamais seule : le titre et l'icône changent avec elle.
enum Ambiance: Equatable {
    case calm, pause, waiting, blocked, broken

    var color: Color {
        switch self {
        case .calm: Color(hex: 0x2B2670)      // protégé
        case .pause: Color(hex: 0x8A4708)     // pause
        case .waiting: Color(hex: 0x0B5563)   // demande envoyée
        case .blocked: Color(hex: 0x6E1F45)   // app ou site bloqué
        case .broken: Color(hex: 0x3A3A44)    // protection incomplète
        }
    }

    /// Feuilles : un cran plus clair que la fenêtre, parce qu'une ombre ne se voit pas sur un fond sombre.
    static let sheet = Color(hex: 0x37328A)

    static let tide = Color(hex: 0x984F08)

    init(_ mood: MascotMood) {
        switch mood {
        case .calm: self = .calm
        case .pause: self = .pause
        case .waiting: self = .waiting
        case .blocked: self = .blocked
        case .broken: self = .broken
        }
    }

    /// Les deux teintes de halo du fond vivant. Assez douces pour garder le texte lisible.
    var glows: (Color, Color) {
        switch self {
        case .calm: (Color(hex: 0x78AAFF).opacity(0.34), Color(hex: 0xE868C8).opacity(0.26))
        case .pause: (Color(hex: 0xFFAA3C).opacity(0.22), Color(hex: 0xE0485A).opacity(0.26))
        case .waiting: (Color(hex: 0x46D2DC).opacity(0.24), Color(hex: 0x5C8CFF).opacity(0.26))
        case .blocked: (Color(hex: 0xFF6E8C).opacity(0.28), Color(hex: 0x965AE6).opacity(0.28))
        case .broken: (Color(hex: 0xB4B4C8).opacity(0.14), Color(hex: 0x8C8CA0).opacity(0.14))
        }
    }
}

/// Halos qui dérivent très lentement. Immobiles si « Réduire les animations » est activé
/// ou si la fenêtre n'est pas au premier plan : Immerseal tourne toute la journée.
struct LivingGlow: View {
    let ambiance: Ambiance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    private var paused: Bool { reduceMotion || Motion.reduced || activeState == .inactive }

    var body: some View {
        HaloLayers(first: NSColor(ambiance.glows.0), second: NSColor(ambiance.glows.1), paused: paused)
            .overlay { Image(decorative: Grain.tile, scale: 2).resizable(resizingMode: .tile) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// Core Animation plutôt que SwiftUI : le mouvement est joué par le système,
// sans redessiner l'app à chaque image.
private struct HaloLayers: NSViewRepresentable {
    let first: NSColor
    let second: NSColor
    let paused: Bool

    func makeNSView(context: Context) -> HaloView { HaloView() }
    func updateNSView(_ view: HaloView, context: Context) {
        view.tint(first, second)
        view.paused = paused
    }
}

private final class HaloView: NSView {
    /// Positions en fraction de la fenêtre (origine en bas à gauche).
    private static let paths: [(from: CGPoint, to: CGPoint, seconds: CFTimeInterval, radius: CGFloat)] = [
        (CGPoint(x: 0.04, y: 0.92), CGPoint(x: 0.42, y: 0.66), 19, 0.48),
        (CGPoint(x: 0.96, y: 0.08), CGPoint(x: 0.64, y: 0.40), 23, 0.52),
        (CGPoint(x: 0.22, y: 0.02), CGPoint(x: 0.80, y: 0.16), 29, 0.30)
    ]
    private static let falloff: [(at: NSNumber, light: CGFloat)] =
        [(0, 1), (0.2, 0.9), (0.4, 0.65), (0.6, 0.35), (0.8, 0.1), (1, 0)]
    private let stage = CALayer()
    private let halos = paths.map { _ in CAGradientLayer() }
    private var laidOut = CGSize.zero

    var paused = false {
        didSet { if paused != oldValue { paused ? freeze() : resume() } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(stage)
        for halo in halos {
            halo.type = .radial
            halo.locations = Self.falloff.map(\.at)
            halo.startPoint = CGPoint(x: 0.5, y: 0.5)
            halo.endPoint = CGPoint(x: 1, y: 1)
            stage.addSublayer(halo)
        }
    }

    required init?(coder: NSCoder) { fatalError("non utilisé") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { true }

    func tint(_ first: NSColor, _ second: NSColor) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.8)
        for (i, halo) in halos.enumerated() {
            let color = i == 1 ? second : first
            // La lumière s'éteint en courbe : deux points seulement laisseraient un bord visible.
            halo.colors = Self.falloff.map { color.withAlphaComponent(color.alphaComponent * $0.light).cgColor }
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        place()
    }

    private func place() {
        let side = max(bounds.width, bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.frame = bounds
        for (halo, path) in zip(halos, Self.paths) {
            let r = side * path.radius
            let from = CGPoint(x: bounds.width * path.from.x, y: bounds.height * path.from.y)
            let to = CGPoint(x: bounds.width * path.to.x, y: bounds.height * path.to.y)
            halo.bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
            halo.position = from
            let drift = CABasicAnimation(keyPath: "position")
            drift.fromValue = NSValue(point: from)
            drift.toValue = NSValue(point: to)
            drift.duration = path.seconds
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            drift.isRemovedOnCompletion = false
            halo.add(drift, forKey: "drift")
        }
        CATransaction.commit()
    }

    // Arrêt et reprise sans saut (recette Core Animation).
    private func freeze() {
        let now = stage.convertTime(CACurrentMediaTime(), from: nil)
        stage.speed = 0
        stage.timeOffset = now
    }

    private func resume() {
        let stopped = stage.timeOffset
        stage.speed = 1
        stage.timeOffset = 0
        stage.beginTime = 0
        stage.beginTime = stage.convertTime(CACurrentMediaTime(), from: nil) - stopped
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// Fond de la fenêtre. `tide` : part de la pause qui reste (1 = pleine fenêtre), nil hors pause.
struct AmbientBackground: View {
    let ambiance: Ambiance
    var tide: Double?

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                (tide == nil ? ambiance.color : Ambiance.calm.color)
                Ambiance.tide
                    .frame(height: g.size.height * (tide ?? 0))
                    .overlay(alignment: .top) {
                        Color.white.opacity(0.4).frame(height: tide == nil ? 0 : 1.5)
                    }
                LivingGlow(ambiance: ambiance)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea()
        .motion(.easeInOut(duration: 0.8), value: ambiance)
        .motion(.linear(duration: 1), value: tide)
        .accessibilityHidden(true)
    }
}

// MARK: - Verre

extension View {
    /// Carte de verre. Liquid Glass sur macOS 26 et plus, voile translucide avant.
    @ViewBuilder func glass(radius: CGFloat = 18) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(macOS 26.0, *) {
            glassEffect(.regular.tint(.white.opacity(0.04)), in: shape)
        } else {
            background(.white.opacity(0.11), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
        }
    }

    func glassCard(radius: CGFloat = 18) -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(radius: radius)
    }

    /// Champ de saisie posé sur le fond coloré.
    func glassField() -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// Une liste qui défile s'efface à ses bords au lieu d'être coupée net.
    /// Un masque, pas une couleur posée dessus : il marche sur n'importe quel fond.
    func softEdges(_ length: CGFloat = 12, bottom: Bool = true) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: length)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom ? length : 0)
            }
        }
    }

    /// Texte secondaire sur fond coloré.
    func faded() -> some View { foregroundStyle(.white.opacity(0.84)) }
}

/// L'unique action principale d'un écran : pastille blanche.
struct PrimaryPill: ButtonStyle {
    var tint = Ambiance.calm.color
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, tint: tint, wide: wide)
    }
    private struct Content: View {
        let configuration: Configuration
        let tint: Color
        let wide: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false
        var body: some View {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(enabled ? tint : .white.opacity(0.55))
                .padding(.horizontal, 22).padding(.vertical, 10)
                .frame(maxWidth: wide ? .infinity : nil)
                .background(enabled ? Color.white : .white.opacity(0.14), in: Capsule())
                .opacity(configuration.isPressed ? 0.82 : hovered && enabled ? 0.92 : 1)
                .contentShape(Capsule())
                .onHover { hovered = $0 }
                .fading(Motion.press, value: hovered)
                .pressed(configuration.isPressed)
                .fading(Motion.enter, value: enabled)
        }
    }
}

/// Action secondaire : pastille translucide.
struct GlassPill: ButtonStyle {
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, small: small)
    }
    private struct Content: View {
        let configuration: Configuration
        let small: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false
        var body: some View {
            configuration.label
                .font(.system(size: small ? 12 : 13, weight: .medium))
                .foregroundStyle(.white.opacity(enabled ? 1 : 0.4))
                .padding(.horizontal, small ? 11 : 16).padding(.vertical, small ? 5 : 8)
                .background(.white.opacity(configuration.isPressed ? 0.28 : hovered && enabled ? 0.21 : 0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
                .contentShape(Capsule())
                .onHover { hovered = $0 }
                .pressed(configuration.isPressed)
                .fading(Motion.press, value: hovered)
        }
    }
}

/// Choix à cocher en forme de pastille.
struct Chip<Label: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder var label: Label
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            label
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(selected ? Ambiance.calm.color : .white)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(selected ? Color.white : .white.opacity(hovered && enabled ? 0.2 : 0.1), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0 : 0.34), lineWidth: 0.5))
                .contentShape(Capsule())
                .onHover { hovered = $0 }
                .fading(Motion.press, value: selected)
                .fading(Motion.press, value: hovered)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
