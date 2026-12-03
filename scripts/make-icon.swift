import AppKit

// Icône de l'app : Nimbus en Perle, au repos.
// Compilé par build-app.sh avec Sources/Rempart/Mascot/NimbusArt.swift, pour un dessin identique à l'app.
// Usage : make-icon <sortie.iconset>
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    NSBitmapImageRep(cgImage: NimbusArt.appIcon(.perle, .calm, pixels: px))
        .representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
