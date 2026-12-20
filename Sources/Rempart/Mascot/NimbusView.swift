import SwiftUI
import QuartzCore

/// Nimbus animé.
struct Nimbus: View {
    let mood: MascotMood
    var size: CGFloat = 170

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        NimbusLayers(mood: mood,
                     paused: reduceMotion || Motion.reduced || activeState == .inactive)
            .frame(width: size, height: size)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// Core Animation : le système joue les mouvements, l'app ne redessine pas à chaque image.
private struct NimbusLayers: NSViewRepresentable {
    let mood: MascotMood
    let paused: Bool

    func makeNSView(context: Context) -> NimbusNSView { NimbusNSView() }
    func updateNSView(_ view: NimbusNSView, context: Context) {
        view.show(mood)
        view.paused = paused
    }
}

private final class NimbusNSView: NSView {
    private var mood = MascotMood.calm
    private let stage = CALayer()

    /// Un Nimbus dessiné. Pendant un changement d'humeur, l'ancien reste un instant par-dessus le nouveau.
    private struct Look {
        let layer = CALayer()
        let eyes = CALayer()
        let mood: MascotMood
        let side: CGFloat
    }
    private var look: Look?
    private var leaving: [Look] = []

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

    func show(_ mood: MascotMood) {
        self.mood = mood
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let old = look
        let changed = old?.mood != mood
        if changed || (old?.side ?? 0) < side {
            // Dessiné grand, puis réduit : changer de taille ne redessine rien.
            let new = build(side: max(side, 170), reacts: changed)
            stage.insertSublayer(new.layer, at: 0)
            look = new
            if let old {
                if changed && !paused { morph(from: old, to: new) } else {
                    old.layer.removeFromSuperlayer()
                    if changed { fade() }
                }
            }
        }
        place(side)
    }

    private func place(_ side: CGFloat) {
        stage.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        stage.anchorPoint = CGPoint(x: 0.5, y: 22 / NimbusArt.side)
        stage.position = CGPoint(x: side / 2, y: side * 22 / NimbusArt.side)
        for l in leaving + [look].compactMap({ $0 }) {
            l.layer.setAffineTransform(CGAffineTransform(scaleX: side / l.side, y: side / l.side))
        }
    }

    // MARK: Changement d'humeur

    /// Les yeux se ferment, la couleur passe de l'une à l'autre, les yeux se rouvrent.
    private func morph(from old: Look, to new: Look) {
        leaving.append(old)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            old.layer.removeFromSuperlayer()
            self?.leaving.removeAll { $0.layer === old.layer }
        }
        let out = CABasicAnimation(keyPath: "opacity")
        out.fromValue = 1
        out.toValue = 0
        out.duration = 0.34
        out.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        old.layer.opacity = 0
        old.layer.add(out, forKey: "leave")
        once(old.eyes, "transform.scale.y", [1, 0.08, 0.08], at: [0, 0.4, 1], seconds: 0.34)
        once(old.eyes, "opacity", [1, 1, 0, 0], at: [0, 0.35, 0.45, 1], seconds: 0.34)
        once(new.eyes, "transform.scale.y", [0.08, 0.08, 1], at: [0, 0.45, 1], seconds: 0.36)
        once(stage, "transform.scale.y", [1, 0.93, 1.03, 1], at: [0, 0.35, 0.7, 1], seconds: 0.46)
        once(stage, "transform.scale.x", [1, 1.05, 0.985, 1], at: [0, 0.35, 0.7, 1], seconds: 0.46)
        CATransaction.commit()
    }

    private func once(_ layer: CALayer, _ key: String, _ values: [CGFloat], at times: [NSNumber], seconds: CFTimeInterval) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.keyTimes = times
        a.duration = seconds
        a.timingFunctions = values.dropFirst().map { _ in CAMediaTimingFunction(name: .easeInEaseOut) }
        layer.add(a, forKey: "once-" + key)
    }

    /// Animations réduites, ou fenêtre à l'arrière : un fondu court, sans mouvement.
    private func fade() {
        let t = CATransition()
        t.type = .fade
        t.duration = 0.15
        layer?.add(t, forKey: "fade")
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        look?.layer.removeFromSuperlayer()
        look = nil
        needsLayout = true
    }

    // MARK: Construction

    private func build(side s: CGFloat, reacts: Bool) -> Look {
        let look = Look(mood: mood, side: s)
        let k = s / NimbusArt.side
        let scale = window?.backingScaleFactor ?? 2
        let pixels = Int(s * scale)
        // Espace du dessin (origine en haut) vers l'espace des calques (origine en bas).
        var flip = CGAffineTransform(a: k, b: 0, c: 0, d: -k, tx: 0, ty: s)
        let cloud = NimbusArt.cloud.copy(using: &flip)!
        let square = CGRect(x: 0, y: 0, width: s, height: s)

        look.layer.bounds = square
        look.layer.anchorPoint = .zero

        // Deux étages : la réaction à l'arrivée, puis le mouvement de repos. Pivot sous le nuage.
        let reaction = CALayer(), idle = CALayer()
        for l in [reaction, idle] {
            l.bounds = square
            l.anchorPoint = CGPoint(x: 0.5, y: 22 / NimbusArt.side)
            l.position = CGPoint(x: s / 2, y: s * 22 / NimbusArt.side)
        }
        look.layer.addSublayer(reaction)
        reaction.addSublayer(idle)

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
        spin.beginTime = Self.sharedStart
        sheen.add(spin, forKey: "spin")
        body.addSublayer(sheen)
        let light = CALayer()
        light.frame = square
        light.contents = NimbusArt.image(pixelsWide: pixels) { ctx, _ in NimbusArt.pearlHighlight(ctx) }
        body.addSublayer(light)
        idle.addSublayer(body)
        idle.add(loop("transform.translation.y", from: -1.8 * k, to: 2.4 * k, seconds: 1.8), forKey: "float")

        // Visage
        let eyes = look.eyes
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
        guard reacts else { return look }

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
        return look
    }

    /// Même départ pour les mouvements de repos : l'ancien et le nouveau nuage restent superposés.
    private static let sharedStart: CFTimeInterval = 1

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
        a.beginTime = Self.sharedStart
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
        leaving.forEach { $0.layer.removeFromSuperlayer() }
        leaving = []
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
