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
    /// Une feuille est un cran plus claire que la page : une ombre ne se voit pas sur un fond sombre.
    var raised = false
    func body(content: Content) -> some View {
        let shown = mood ?? store.mood(.now)
        let color = raised ? Color(hex: 0x37328A) : shown.background
        content
            .environment(\.barTint, color.mix(raised ? 0.3 : 0.45))
            .scrollContentBackground(.hidden)
            .background(LinearGradient(colors: [color, color.mix(raised ? 0.3 : 0.45)], startPoint: .top, endPoint: .bottom)
                .fading(.easeInOut(duration: 0.6), value: shown)
                .overlay { Image(decorative: Grain.tile, scale: 3).resizable(resizingMode: .tile) }
                .ignoresSafeArea())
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
    func sheetBackground() -> some View { modifier(MoodBackground(mood: .calm, raised: true)) }
    /// Grand titre : passe à la ligne au lieu d'être coupé par « … ».
    func bigTitle() -> some View {
        font(.largeTitle.bold()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
    /// Titres et notes de section : le gris d'iOS est trop pâle sur ces fonds.
    func note() -> some View { foregroundStyle(.white.opacity(0.85)) }
    func rowGlass() -> some View { listRowBackground(Color.white.opacity(0.12)) }
    /// L'action principale reste en bas de l'écran, même quand la page défile ou que le clavier s'ouvre.
    func bottomBar() -> some View {
        frame(maxWidth: .infinity)
            .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 12)
            .background { BarBackground() }
    }
}

private struct BarTint: EnvironmentKey { static let defaultValue = Color.clear }
extension EnvironmentValues {
    /// Le bas du fond de l'écran. Le flou d'iOS seul virerait au gris sur ces couleurs.
    var barTint: Color { get { self[BarTint.self] } set { self[BarTint.self] = newValue } }
}

private struct BarBackground: View {
    @Environment(\.barTint) private var tint

    var body: some View {
        // Fondu en haut : la barre se détache sans trait dur.
        Rectangle().fill(.ultraThinMaterial).overlay(tint.opacity(0.85))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22)], startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea()
    }
}

/// Les mouvements de l'app, au même endroit. Courts, et absents si « Réduire les animations » est activé.
enum Motion {
    @MainActor static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }
    static let press = Animation.easeOut(duration: 0.12)
    static let enter = Animation.easeOut(duration: 0.2)
    static let move = Animation.snappy(duration: 0.28)
    /// Petit dépassement, pour ce qui est rare : un crochet.
    static let pop = Animation.spring(duration: 0.3, bounce: 0.4)
    /// Passage d'une situation à l'autre.
    static let scene = Animation.easeInOut(duration: 0.35)

    @MainActor static var popIn: AnyTransition { reduced ? .opacity : .opacity.combined(with: .scale(scale: 0.4)) }
    @MainActor static var rise: AnyTransition { reduced ? .opacity : .opacity.combined(with: .offset(y: 10)) }
    /// Un texte en remplace un autre : léger flou.
    @MainActor static var swap: AnyTransition { reduced ? .opacity : AnyTransition(.blurReplace) }

    /// Pour une liste qui gagne ou perd une ligne.
    @MainActor static func run(_ animation: Animation = move, _ change: () -> Void) {
        withAnimation(reduced ? nil : animation, change)
    }
}

extension View {
    func motion<V: Equatable>(_ animation: Animation, value: V) -> some View {
        self.animation(Motion.reduced ? nil : animation, value: value)
    }
    /// Garde un fondu court quand les animations sont réduites. Seulement là où rien ne se déplace.
    func fading<V: Equatable>(_ animation: Animation, value: V) -> some View {
        self.animation(Motion.reduced ? .easeOut(duration: 0.12) : animation, value: value)
    }
}

struct NimbusView: View {
    let mood: MascotMood
    var size: CGFloat = 200
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false
    /// L'humeur d'avant, posée par-dessus la nouvelle le temps de s'effacer.
    @State private var old: MascotMood?
    @State private var veil = 0.0

    var body: some View {
        ZStack {
            Image(uiImage: NimbusCache.image(mood)).resizable()
            if let old { Image(uiImage: NimbusCache.image(old)).resizable().opacity(veil) }
        }
            .frame(width: size, height: size)
            .offset(y: up ? -5 : 5)
            .animation(reduceMotion ? nil : .easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: up)
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: mood) { view, s in
                view.scaleEffect(reduceMotion ? CGSize(width: 1, height: 1) : s, anchor: .bottom)
            } keyframes: { _ in
                // Il s'écrase un peu, s'étire, puis se pose.
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.93, duration: 0.16); CubicKeyframe(1.03, duration: 0.16); CubicKeyframe(1, duration: 0.14)
                }
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.05, duration: 0.16); CubicKeyframe(0.985, duration: 0.16); CubicKeyframe(1, duration: 0.14)
                }
            }
            .onAppear { if !reduceMotion { up = true } }
            .onChange(of: mood) { before, _ in
                old = before
                veil = 1
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Motion.scene) { veil = 0 } completion: {
                    if veil == 0 { old = nil }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Nimbus, \(mood.label.lowercased())")
    }
}

/// « YouTube est bloqué », en bas de l'écran, puis plus rien.
@MainActor
final class Flash: ObservableObject {
    static let shared = Flash()

    struct Note: Identifiable {
        let id = UUID()
        let text: String
        let locks: Bool
        let undo: (() -> Void)?
    }
    @Published private(set) var note: Note?
    private var hiding: Task<Void, Never>?

    func blocked(_ name: String) { show(Note(text: String(localized: "\(name) est bloqué"), locks: true, undo: nil), seconds: 2.4) }
    /// Remettre un blocage est toujours permis : on peut donc annuler un retrait.
    func removed(_ name: String, undo: @escaping () -> Void) {
        show(Note(text: String(localized: "\(name) n'est plus bloqué"), locks: false, undo: undo), seconds: 6)
    }
    func hide() { hiding?.cancel(); note = nil }

    private func show(_ note: Note, seconds: Double) {
        self.note = note
        AccessibilityNotification.Announcement(note.text).post()
        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self.note = nil }
        }
    }
}

struct FlashBar: ViewModifier {
    @ObservedObject private var flash = Flash.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let note = flash.note { FlashCapsule(note: note).id(note.id).transition(Motion.rise) }
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
                .fading(Motion.enter, value: flash.note?.id)
            }
            .sensoryFeedback(trigger: flash.note?.id) { _, new in
                new == nil ? nil : flash.note?.locks == true ? .success : .impact(weight: .light)
            }
    }
}

private struct FlashCapsule: View {
    let note: Flash.Note
    @State private var settled = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: note.locks == settled ? "lock.fill" : "lock.open.fill")
                .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(note.text).lineLimit(2)
            if let undo = note.undo {
                Button("Annuler") { undo(); Flash.shared.hide() }
                    .buttonStyle(.plain).fontWeight(.bold).underline()
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color(hex: 0x14103A))
        .padding(.horizontal, 18).padding(.vertical, note.undo == nil ? 13 : 3)
        .background(.white, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        // Le cadenas se ferme (ou s'ouvre) juste après l'arrivée.
        .task {
            try? await Task.sleep(for: .milliseconds(160))
            withAnimation(Motion.reduced ? nil : Motion.enter) { settled = true }
        }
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
            .fading(Motion.enter, value: enabled)
            .scaleEffect(configuration.isPressed && !Motion.reduced ? 0.97 : 1)
            .motion(Motion.press, value: configuration.isPressed)
    }
}

// MARK: - Logos des sites

/// Logos des sites, gardés sur l'iPhone : un site déjà vu ne redemande rien, même hors ligne.
/// Même service que sur Mac. Il voit le nom du site, jamais ce que tu fais dessus.
@MainActor
final class SiteIcons: ObservableObject {
    static let shared = SiteIcons()
    @Published private(set) var images: [String: UIImage] = [:]
    private var asked = Set<String>()
    private let folder: URL = {
        let f = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("logos", isDirectory: true)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral   // ni cookies ni historique
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    func image(_ domain: String) -> UIImage? {
        if let i = images[domain] { return i }
        fetch(domain)
        return nil
    }

    private func fetch(_ domain: String) {
        // Un nom venu des données ne sert jamais de chemin ou d'adresse tel quel.
        guard SiteAddress.normalize(domain) == domain, !asked.contains(domain) else { return }
        asked.insert(domain)
        let file = folder.appendingPathComponent(domain + ".png")
        Task {
            if let data = try? Data(contentsOf: file), let i = UIImage(data: data) { images[domain] = i; return }
            guard let url = URL(string: "https://www.google.com/s2/favicons?domain=\(domain)&sz=128"),
                  let (data, response) = try? await session.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let i = UIImage(data: data), i.size.width >= 16 else { return }
            try? data.write(to: file, options: .atomic)
            images[domain] = i
        }
    }
}

/// Logo d'un site. L'initiale s'affiche le temps qu'il arrive, ou s'il n'existe pas.
struct SiteLogo: View {
    let domain: String
    var size: CGFloat = 28
    @ObservedObject private var icons = SiteIcons.shared

    var body: some View {
        ZStack {
            if let image = icons.image(domain) {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else {
                Text(domain.prefix(1).uppercased())
                    .font(.system(size: size * 0.48, weight: .semibold, design: .rounded))
                    .frame(width: size, height: size)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            }
        }
        .frame(width: size, height: size)
        .fading(Motion.enter, value: icons.images[domain] != nil)
        .accessibilityHidden(true)
    }
}

/// Une phrase en haut d'un onglet : à quoi sert la page, en mots simples.
struct Intro: View {
    let text: String
    var body: some View {
        Section {} header: {
            Text(text).font(.body).foregroundStyle(.white.opacity(0.9)).textCase(nil)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
        }
    }
}

/// L'initiale d'une personne sur une pastille nacrée, avec un anneau d'état au besoin.
struct Avatar: View {
    let name: String
    var size: CGFloat = 40
    var ring: Color? = nil

    var body: some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(Color(hex: 0x14103A))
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
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(hex: 0x14103A))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(LinearGradient(colors: [Color(hex: 0xFFD27A), Color(hex: 0xFF8FB8)], startPoint: .leading, endPoint: .trailing),
                        in: Capsule())
            .accessibilityLabel("Pastille Soutien")
    }
}
