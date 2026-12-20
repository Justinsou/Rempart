import AppKit

// Icône iPhone : Nimbus au repos, plein cadre et sans transparence (exigé par l'App Store).
// cp iOS/scripts/make-icon.swift /tmp/x/main.swift && swiftc Sources/Rempart/Mascot/NimbusArt.swift /tmp/x/main.swift -o /tmp/x/icon && /tmp/x/icon <sortie.png>
let px = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let k = CGFloat(px) / 104
ctx.translateBy(x: 0, y: CGFloat(px)); ctx.scaleBy(x: k, y: -k)
let bg = CGGradient(colorsSpace: cs, colors: [NimbusArt.color(0x2B2670), NimbusArt.color(0x0C0726)] as CFArray, locations: nil)!
ctx.drawLinearGradient(bg, start: .zero, end: CGPoint(x: 0, y: 104), options: [])
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 14 * k, color: NimbusArt.color(NimbusArt.pearl(.calm)[1], 0.85))
ctx.addPath(NimbusArt.cloud); ctx.setFillColor(NimbusArt.color(NimbusArt.pearl(.calm)[1])); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(NimbusArt.cloud); ctx.clip()
NimbusArt.pearlSheen(ctx, .calm); NimbusArt.pearlHighlight(ctx)
ctx.restoreGState()
NimbusArt.drawFace(ctx, .calm)
try! NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
