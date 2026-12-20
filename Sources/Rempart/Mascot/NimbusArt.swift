#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

// Nimbus, le nuage d'Immerseal. Dessin pur (Core Graphics), partagé par l'app,
// le Dock, la barre des menus et le script qui fabrique l'icône (scripts/make-icon.swift).
// Ne rien importer d'autre ici : le script compile ce fichier seul.

enum MascotStyle: String, CaseIterable, Identifiable {
    case perle, gelee
    static let defaultsKey = "mascotStyle"
    var id: String { rawValue }
    var name: String { self == .perle ? "Perle" : "Gelée" }
    var detail: String { self == .perle ? "Nacre irisée qui tourne lentement" : "Translucide et moelleux" }

    /// Perle tant que rien d'autre n'a été choisi.
    static var current: MascotStyle {
        MascotStyle(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .perle
    }
}

enum MascotMood: String, CaseIterable, Identifiable {
    case calm, pause, waiting, blocked, broken
    var id: String { rawValue }
    var label: String {
        switch self {
        case .calm: "Protégé"
        case .pause: "En pause"
        case .waiting: "En attente"
        case .blocked: "Bloqué"
        case .broken: "À réparer"
        }
    }
}

/// Un trait du visage, dans l'espace 104 × 104 (origine en haut à gauche).
struct MascotFeature {
    let path: CGPath
    /// 0 = forme pleine ; sinon épaisseur du trait.
    var lineWidth: CGFloat = 0
    var blinks = false
}

enum NimbusArt {
    static let side: CGFloat = 104
    static let ink = color(0x14103A)

    static func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    // MARK: Forme

    private static let lobes: [(CGFloat, CGFloat, CGFloat)] = [
        (52, 53, 22), (27, 57, 15), (37, 40, 16), (56, 35, 19), (73, 44, 15),
        (78, 60, 14), (66, 68, 14), (47, 69, 15), (31, 68, 13)
    ]

    /// Contour unique : l'union des bulles, sans aucun arc intérieur.
    static let cloud: CGPath = {
        func circle(_ c: (CGFloat, CGFloat, CGFloat)) -> CGPath {
            CGPath(ellipseIn: CGRect(x: c.0 - c.2, y: c.1 - c.2, width: c.2 * 2, height: c.2 * 2), transform: nil)
        }
        return lobes.dropFirst().reduce(circle(lobes[0])) { $0.union(circle($1)) }
    }()

    // MARK: Couleurs

    /// Quatre teintes de nacre.
    static func pearl(_ mood: MascotMood) -> [UInt32] {
        switch mood {
        case .calm: [0xE9D5FF, 0xFF9CF3, 0x6FC3FF, 0x9DFCE0]
        case .pause: [0xFFF1B8, 0xFF9E7A, 0xFF6FAE, 0xFFD25E]
        case .waiting: [0xD6FFF2, 0x5EE7D0, 0x5A9DFF, 0xC4A5FF]
        case .blocked: [0xFFD6E8, 0xFF5D9E, 0x8E5BFF, 0xFF9A7A]
        case .broken: [0xE6E6EE, 0xA9A9C0, 0x7C829C, 0xC9BFD0]
        }
    }

    /// Gelée : haut, bas, puis les deux teintes du fond d'icône.
    static func jelly(_ mood: MascotMood) -> [UInt32] {
        switch mood {
        case .calm: [0xA9D6FF, 0x3F8FEA, 0xEEF6FF, 0xCFE4FB]
        case .pause: [0xFFD08A, 0xFF7A45, 0xFFF7EA, 0xFFE2C4]
        case .waiting: [0xA5F0E2, 0x1FB5B0, 0xECFFFB, 0xC6EFE9]
        case .blocked: [0xFFB3D1, 0xE0447F, 0xFFF0F6, 0xFBD3E4]
        case .broken: [0xD3D6E0, 0x8B90A6, 0xF4F5F8, 0xDDE0E8]
        }
    }

    // MARK: Visage

    static func face(_ mood: MascotMood) -> [MascotFeature] {
        func line(_ x: CGFloat, _ y: CGFloat, to x2: CGFloat, control: CGPoint? = nil) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: y))
            if let control { p.addQuadCurve(to: CGPoint(x: x2, y: y), control: control) }
            else { p.addLine(to: CGPoint(x: x2, y: y)) }
            return p
        }
        func pill(_ cx: CGFloat, _ cy: CGFloat, _ w: CGFloat, _ h: CGFloat, _ degrees: CGFloat = 0) -> CGPath {
            var t = CGAffineTransform(translationX: cx, y: cy).rotated(by: degrees * .pi / 180)
            return CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h),
                          cornerWidth: min(w, h) / 2, cornerHeight: min(w, h) / 2, transform: &t)
        }
        switch mood {
        case .calm:
            return [MascotFeature(path: line(36, 55, to: 47), lineWidth: 3.6),
                    MascotFeature(path: line(58, 55, to: 69), lineWidth: 3.6)]
        case .pause:
            return [MascotFeature(path: line(36, 57, to: 47, control: CGPoint(x: 41.5, y: 49)), lineWidth: 3.8),
                    MascotFeature(path: line(58, 57, to: 69, control: CGPoint(x: 63.5, y: 49)), lineWidth: 3.8)]
        case .waiting:
            return [MascotFeature(path: pill(42, 53, 8, 17), blinks: true),
                    MascotFeature(path: pill(63, 53, 8, 17), blinks: true)]
        case .blocked:
            return [MascotFeature(path: pill(42, 56, 8, 13, -62)),
                    MascotFeature(path: pill(63, 56, 8, 13, 62))]
        case .broken:
            return [MascotFeature(path: pill(41, 52, 9, 18), blinks: true),
                    MascotFeature(path: CGPath(ellipseIn: CGRect(x: 60, y: 52, width: 8, height: 8), transform: nil))]
        }
    }

    // MARK: Matières (contexte déjà dans l'espace 104, origine en haut)

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    private static func gradient(_ colors: [CGColor]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    }

    /// Halo elliptique qui s'efface vers le bord.
    static func glow(_ ctx: CGContext, x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat, _ hex: UInt32, _ alpha: CGFloat = 1) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.scaleBy(x: 1, y: ry / rx)
        ctx.drawRadialGradient(gradient([color(hex, alpha), color(hex, 0)]), startCenter: .zero, startRadius: 0,
                               endCenter: .zero, endRadius: rx, options: [])
        ctx.restoreGState()
    }

    /// La nacre : plus grande que le nuage pour pouvoir tourner sans montrer ses coins.
    static func pearlSheen(_ ctx: CGContext, _ mood: MascotMood) {
        ctx.setFillColor(color(mood == .broken ? 0x55566E : 0x3A2870))
        ctx.fill(CGRect(x: -30, y: -30, width: 164, height: 164))
        let spots: [(CGFloat, CGFloat)] = [(30, 34), (76, 36), (70, 78), (26, 74)]
        let colors = pearl(mood)
        for radius in [CGFloat(40), 24] {
            for (spot, hex) in zip(spots, colors) { glow(ctx, x: spot.0, y: spot.1, rx: radius, ry: radius, hex) }
        }
    }

    static func pearlHighlight(_ ctx: CGContext) {
        glow(ctx, x: 42, y: 30, rx: 20, ry: 11, 0xFFFFFF)
    }

    /// `pixels` = pixels par unité : les ombres Core Graphics ignorent la transformation courante.
    static func jellyBody(_ ctx: CGContext, _ mood: MascotMood, pixels: CGFloat) {
        let c = jelly(mood)
        ctx.saveGState()
        ctx.addPath(cloud)
        ctx.clip()
        ctx.setAlpha(0.94)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.drawLinearGradient(gradient([color(c[0]), color(c[1])]), start: CGPoint(x: 52, y: 20),
                               end: CGPoint(x: 52, y: 86), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        // Bord plus dense, comme de la gélatine : ombre intérieure.
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12 * pixels, color: color(c[1]))
        ctx.addRect(CGRect(x: -40, y: -40, width: 184, height: 184))
        ctx.addPath(cloud)
        ctx.setFillColor(color(c[1]))
        ctx.fillPath(using: .evenOdd)
        ctx.restoreGState()
        glow(ctx, x: 54, y: 77, rx: 32, ry: 13, c[0])
        ctx.endTransparencyLayer()
        ctx.restoreGState()
        // Reflets
        ctx.saveGState()
        ctx.translateBy(x: 43, y: 31)
        ctx.rotate(by: -18 * .pi / 180)
        ctx.setFillColor(color(0xFFFFFF, 0.9))
        ctx.fillEllipse(in: CGRect(x: -15, y: -5.5, width: 30, height: 11))
        ctx.restoreGState()
        ctx.setFillColor(color(0xFFFFFF, 0.85))
        ctx.fillEllipse(in: CGRect(x: 73, y: 39, width: 7, height: 7))
    }

    static func drawFace(_ ctx: CGContext, _ mood: MascotMood, color: CGColor = ink, weight: CGFloat = 1) {
        ctx.setLineCap(.round)
        ctx.setFillColor(color)
        ctx.setStrokeColor(color)
        for f in face(mood) {
            ctx.addPath(f.path)
            if f.lineWidth > 0 {
                ctx.setLineWidth(f.lineWidth * weight)
                ctx.strokePath()
            } else {
                ctx.fillPath()
            }
        }
    }

    // MARK: Images

    /// Image dont le contexte est dans l'espace 104, origine en haut. `region` permet de déborder.
    static func image(pixelsWide: Int, region: CGRect = CGRect(x: 0, y: 0, width: 104, height: 104),
                      _ draw: (CGContext, CGFloat) -> Void) -> CGImage {
        let k = CGFloat(pixelsWide) / region.width
        let high = Int((region.height * k).rounded())
        let ctx = CGContext(data: nil, width: max(1, pixelsWide), height: max(1, high), bitsPerComponent: 8,
                            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(high))
        ctx.scaleBy(x: k, y: -k)
        ctx.translateBy(x: -region.minX, y: -region.minY)
        draw(ctx, k)
        return ctx.makeImage()!
    }

    /// Icône complète (Dock, Finder), sur la grille macOS. `lift` soulève le nuage.
    static func appIcon(_ style: MascotStyle, _ mood: MascotMood, pixels: Int, lift: CGFloat = 0) -> CGImage {
        image(pixelsWide: pixels) { ctx, k in
            let inset = side * 100 / 1024
            let tile = CGRect(x: inset, y: inset, width: side - 2 * inset, height: side - 2 * inset)
            let radius = side * 185 / 1024
            ctx.addPath(CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.clip()
            let background = style == .perle
                ? [color(0x1D1440), color(0x070418)]
                : [color(jelly(mood)[2]), color(jelly(mood)[3])]
            ctx.drawLinearGradient(gradient(background), start: CGPoint(x: 52, y: tile.minY),
                                   end: CGPoint(x: 52, y: tile.maxY), options: [])
            ctx.translateBy(x: 52, y: 54)
            ctx.scaleBy(x: 0.9, y: 0.9)
            ctx.translateBy(x: -52, y: -52)
            if style == .gelee { glow(ctx, x: 52, y: 90, rx: 34, ry: 7, jelly(mood)[1], 0.5) }
            ctx.translateBy(x: 0, y: -lift)
            switch style {
            case .perle:
                ctx.saveGState()
                ctx.setShadow(offset: .zero, blur: 14 * k, color: color(pearl(mood)[1], 0.85))
                ctx.addPath(cloud)
                ctx.setFillColor(color(pearl(mood)[1]))
                ctx.fillPath()
                ctx.restoreGState()
                ctx.saveGState()
                ctx.addPath(cloud)
                ctx.clip()
                pearlSheen(ctx, mood)
                pearlHighlight(ctx)
                ctx.restoreGState()
            case .gelee:
                jellyBody(ctx, mood, pixels: k * 0.8)
            }
            drawFace(ctx, mood)
        }
    }

    #if canImport(AppKit)
    /// Petit nuage sans fond pour la barre des menus (20 × 15 points).
    static func menuImage(_ style: MascotStyle, _ mood: MascotMood, lift: CGFloat = 0) -> NSImage {
        let region = CGRect(x: 10, y: 13, width: 84, height: 74)
        let size = NSSize(width: 20, height: 20 * region.height / region.width)
        let cg = image(pixelsWide: Int(size.width) * 3, region: region) { ctx, _ in
            ctx.translateBy(x: 0, y: -lift)
            let stops = style == .perle
                ? [color(pearl(mood)[0]), color(pearl(mood)[1]), color(pearl(mood)[2])]
                : [color(jelly(mood)[0]), color(jelly(mood)[1])]
            ctx.saveGState()
            ctx.addPath(cloud)
            ctx.clip()
            ctx.drawLinearGradient(gradient(stops), start: CGPoint(x: 20, y: 22), end: CGPoint(x: 82, y: 82),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
            // Visage agrandi pour rester lisible en tout petit.
            ctx.translateBy(x: 52, y: 55)
            ctx.scaleBy(x: 1.3, y: 1.3)
            ctx.translateBy(x: -52.5, y: -55)
            drawFace(ctx, mood, weight: 1.5)
        }
        let image = NSImage(cgImage: cg, size: size)
        image.isTemplate = false
        image.accessibilityDescription = "Immerseal, \(mood.label.lowercased())"
        return image
    }
    #endif
}
