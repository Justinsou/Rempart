import SwiftUI
import QuartzCore

/// Nimbus animé. Le style suit le réglage, sauf si on en impose un (aperçus).
struct Nimbus: View {
    let mood: MascotMood
    var size: CGFloat = 170
    var style: MascotStyle?

    @AppStorage(MascotStyle.defaultsKey) private var stored = MascotStyle.perle.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        NimbusLayers(style: style ?? MascotStyle(rawValue: stored) ?? .perle, mood: mood,
                     paused: reduceMotion || activeState == .inactive)
            .frame(width: size, height: size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// Core Animation : le système joue les mouvements, l'app ne redessine pas à chaque image.
private struct NimbusLayers: NSViewRepresentable {
    let style: MascotStyle
    let mood: MascotMood
    let paused: Bool

    func makeNSView(context: Context) -> NimbusNSView { NimbusNSView() }
    func updateNSView(_ view: NimbusNSView, context: Context) {
        view.show(style, mood)
        view.paused = paused
    }
}

private final class NimbusNSView: NSView {
    private var style = MascotStyle.perle
    private var mood = MascotMood.calm
    private var built: (MascotStyle, MascotMood, CGSize)?
    private let stage = CALayer()

    var paused = false {
        didSet { if paused != oldValue { paused ? freeze() : resume() } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(stage)
    }
    required init?(coder: NSCoder) { fatalError("non utilisé") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var mouseDownCanMoveWindow: Bool { true }

    func show(_ style: MascotStyle, _ mood: MascotMood) {
        self.style = style
        self.mood = mood
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0 else { return }
        if let built, built.0 == style, built.1 == mood, built.2 == bounds.size { return }
        built = (style, mood, bounds.size)
        build()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        built = nil
        needsLayout = true
    }

    // MARK: Construction

    private func build() {
        let s = min(bounds.width, bounds.height)
        let k = s / NimbusArt.side
        let scale = window?.backingScaleFactor ?? 2
        let pixels = Int(s * scale)
        // Espace du dessin (origine en haut) vers l'espace des calques (origine en bas).
        var flip = CGAffineTransform(a: k, b: 0, c: 0, d: -k, tx: 0, ty: s)
        let cloud = NimbusArt.cloud.copy(using: &flip)!
        let square = CGRect(x: 0, y: 0, width: s, height: s)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        stage.sublayers?.forEach { $0.removeFromSuperlayer() }
        stage.frame = square

        if style == .gelee {
            let shadow = CALayer()
            shadow.frame = square
            shadow.contents = NimbusArt.image(pixelsWide: pixels) { ctx, _ in
                NimbusArt.glow(ctx, x: 52, y: 91, rx: 34, ry: 7, NimbusArt.jelly(mood)[1], 0.55)
            }
            stage.addSublayer(shadow)
        }

        // Deux étages : la réaction à l'arrivée, puis le mouvement de repos. Pivot sous le nuage.
        let reaction = CALayer(), idle = CALayer()
        for l in [reaction, idle] {
            l.bounds = square
            l.anchorPoint = CGPoint(x: 0.5, y: 22 / NimbusArt.side)
            l.position = CGPoint(x: s / 2, y: s * 22 / NimbusArt.side)
        }
        stage.addSublayer(reaction)
        reaction.addSublayer(idle)

        switch style {
        case .perle:
            let color = NimbusArt.color(NimbusArt.pearl(mood)[1])
            let halo = CAShapeLayer()
            halo.frame = square
            halo.path = cloud
            halo.fillColor = color
            halo.shadowPath = cloud
            halo.shadowColor = color
            halo.shadowOffset = .zero
            halo.shadowRadius = 9 * k
            halo.shadowOpacity = 1
            halo.opacity = 0.7
            halo.add(loop("opacity", from: 0.45, to: 0.9, seconds: 1.9), forKey: "pulse")
            idle.addSublayer(halo)

            let body = masked(square, cloud)
            let region = CGRect(x: -30, y: -30, width: 164, height: 164)
            let sheen = CALayer()
            sheen.bounds = CGRect(x: 0, y: 0, width: region.width * k, height: region.height * k)
            sheen.position = CGPoint(x: 52 * k, y: s - 52 * k)
            sheen.contents = NimbusArt.image(pixelsWide: Int(region.width * k * scale), region: region) { ctx, _ in
                NimbusArt.pearlSheen(ctx, mood)
            }
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi
            spin.duration = 12
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            sheen.add(spin, forKey: "spin")
            body.addSublayer(sheen)
            let light = CALayer()
            light.frame = square
            light.contents = NimbusArt.image(pixelsWide: pixels) { ctx, _ in NimbusArt.pearlHighlight(ctx) }
            body.addSublayer(light)
            idle.addSublayer(body)
            idle.add(loop("transform.translation.y", from: -1.8 * k, to: 2.4 * k, seconds: 1.8), forKey: "float")

        case .gelee:
            let body = CALayer()
            body.frame = square
            body.contents = NimbusArt.image(pixelsWide: pixels) { ctx, px in
                NimbusArt.jellyBody(ctx, mood, pixels: px)
            }
            idle.addSublayer(body)
            idle.add(frames("transform.scale.x", [1, 1.06, 0.96, 1.02, 1], seconds: 2.8), forKey: "wx")
            idle.add(frames("transform.scale.y", [1, 0.93, 1.05, 0.98, 1], seconds: 2.8), forKey: "wy")
        }

        // Visage
        let eyes = CALayer()
        eyes.frame = square
        for feature in NimbusArt.face(mood) {
            let path = feature.path.copy(using: &flip)!
            let box = path.boundingBoxOfPath.insetBy(dx: -feature.lineWidth * k - 1, dy: -feature.lineWidth * k - 1)
            var local = CGAffineTransform(translationX: -box.minX, y: -box.minY)
            let shape = CAShapeLayer()
            shape.frame = box   // pivot au centre du trait, pour cligner sur place
            shape.path = path.copy(using: &local)
            shape.contentsScale = scale
            if feature.lineWidth > 0 {
                shape.strokeColor = NimbusArt.ink
                shape.fillColor = nil
                shape.lineWidth = feature.lineWidth * k
                shape.lineCap = .round
            } else {
                shape.fillColor = NimbusArt.ink
            }
            if feature.blinks {
                let blink = frames("transform.scale.y", [1, 1, 0.08, 1], seconds: 4)
                blink.keyTimes = [0, 0.9, 0.94, 1]
                shape.add(blink, forKey: "blink")
            }
            eyes.addSublayer(shape)
        }
        if mood == .waiting {
            eyes.add(loop("transform.translation.x", from: -4 * k, to: 4 * k, seconds: 1.3), forKey: "look")
        }
        idle.addSublayer(eyes)

        // Réaction de quelques secondes quand l'humeur arrive, puis retour au calme.
        switch mood {
        case .pause:
            let hop = frames("transform.translation.y", [0, 9 * k, 0], seconds: 0.9)
            hop.repeatCount = 6
            reaction.add(hop, forKey: "react")
        case .blocked:
            let no = frames("transform.translation.x", [0, -6 * k, 6 * k, -4 * k, 3 * k, 0, 0], seconds: 1.6)
            no.repeatCount = 3
            reaction.add(no, forKey: "react")
        case .broken:
            let tremble = frames("transform.translation.x", [0, -1.4 * k, 1.4 * k, 0], seconds: 0.28)
            tremble.repeatCount = 14
            reaction.add(tremble, forKey: "react")
        case .calm, .waiting:
            break
        }
    }

    private func masked(_ frame: CGRect, _ path: CGPath) -> CALayer {
        let layer = CALayer()
        layer.frame = frame
        let mask = CAShapeLayer()
        mask.frame = frame
        mask.path = path
        layer.mask = mask
        return layer
    }

    private func loop(_ key: String, from: CGFloat, to: CGFloat, seconds: CFTimeInterval) -> CABasicAnimation {
        let a = CABasicAnimation(keyPath: key)
        a.fromValue = from
        a.toValue = to
        a.duration = seconds
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.isRemovedOnCompletion = false
        return a
    }

    private func frames(_ key: String, _ values: [CGFloat], seconds: CFTimeInterval) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.duration = seconds
        a.repeatCount = .infinity
        a.calculationMode = .cubic
        a.isRemovedOnCompletion = false
        return a
    }

    // Arrêt et reprise sans saut.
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
