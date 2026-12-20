import SwiftUI

extension Color { init(hex: UInt32) { self.init(cgColor: NimbusArt.color(hex)) } }

extension MascotMood {
    /// Mêmes couleurs que l'app Mac, assez sombres pour du texte blanc.
    var background: Color {
        switch self {
        case .calm: Color(hex: 0x2B2670)
        case .pause: Color(hex: 0x8A4708)
        case .waiting: Color(hex: 0x0B5563)
        case .blocked: Color(hex: 0x6E1F45)
        case .broken: Color(hex: 0x3A3A44)
        }
    }
}

/// Le fond prend la couleur de la situation, dans tous les onglets.
struct MoodBackground: ViewModifier {
    @EnvironmentObject var store: AppStore
    var mood: MascotMood?
    func body(content: Content) -> some View {
        let color = (mood ?? store.mood(.now)).background
        content
            .scrollContentBackground(.hidden)
            .background(LinearGradient(colors: [color, color.mix(0.45)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
}

private extension Color {
    /// Assombrit vers le noir.
    func mix(_ amount: CGFloat) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(red: r * (1 - amount), green: g * (1 - amount), blue: b * (1 - amount))
    }
}

extension View {
    func moodBackground(_ mood: MascotMood? = nil) -> some View { modifier(MoodBackground(mood: mood)) }
    /// Titres et notes de section : le gris d'iOS est trop pâle sur ces fonds.
    func note() -> some View { foregroundStyle(.white.opacity(0.85)) }
    func rowGlass() -> some View { listRowBackground(Color.white.opacity(0.12)) }
}

struct NimbusView: View {
    let mood: MascotMood
    var size: CGFloat = 200
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        Image(uiImage: NimbusCache.image(mood))
            .resizable()
            .frame(width: size, height: size)
            .offset(y: up ? -5 : 5)
            .animation(reduceMotion ? nil : .easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: up)
            .onAppear { if !reduceMotion { up = true } }
            .accessibilityElement()
            .accessibilityLabel("Nimbus, \(mood.label.lowercased())")
    }
}

@MainActor private enum NimbusCache {
    private static var images: [MascotMood: UIImage] = [:]
    static func image(_ mood: MascotMood) -> UIImage {
        if let i = images[mood] { return i }
        let i = NimbusArt.portrait(mood, pixels: 720)
        images[mood] = i
        return i
    }
}

struct BigButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(Color(hex: 0x14103A))
            .background(.white.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
            .opacity(enabled ? 1 : 0.45)
    }
}
