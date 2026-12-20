import UIKit

extension NimbusArt {
    /// Nimbus en nacre, sans fond : l'app et l'écran de blocage.
    static func portrait(_ mood: MascotMood, pixels: Int) -> UIImage {
        UIImage(cgImage: image(pixelsWide: pixels) { ctx, k in
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: 9 * k, color: color(pearl(mood)[1], 0.7))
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
            drawFace(ctx, mood)
        })
    }
}
