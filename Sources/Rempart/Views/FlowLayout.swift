import SwiftUI

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var centered = false
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 600, subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(bounds.width, subviews)
        // Largeur de chaque rangée, pour la centrer au besoin.
        var rowWidth: [CGFloat: CGFloat] = [:]
        for (i, p) in r.points.enumerated() {
            rowWidth[p.y] = max(rowWidth[p.y] ?? 0, p.x + subviews[i].sizeThatFits(.unspecified).width)
        }
        for (i, p) in r.points.enumerated() {
            let shift = centered ? max(0, (bounds.width - (rowWidth[p.y] ?? bounds.width)) / 2) : 0
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x + shift, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        var pts: [CGPoint] = []
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y))
            x += s.width + spacing; rowH = max(rowH, s.height); maxW = max(maxW, x)
        }
        return (CGSize(width: maxW, height: y + rowH), pts)
    }
}
