import AppKit

/// D'où viennent les logos des sites. Chaque logo est demandé une seule fois, puis gardé sur le Mac.
enum SiteIconSource: String, CaseIterable, Identifiable {
    case google, duckduckgo, off
    static let defaultsKey = "siteIconSource"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .google: "Google"
        case .duckduckgo: "DuckDuckGo"
        case .off: "Hors ligne"
        }
    }

    var detail: String {
        switch self {
        case .google: "Logos nets (128 px)"
        case .duckduckgo: "Plus discret, moins net"
        case .off: "Initiales, rien n'est envoyé"
        }
    }

    static var current: SiteIconSource {
        SiteIconSource(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .google
    }

    /// `domain` a déjà été validé (lettres, chiffres, tirets et points).
    func url(for domain: String) -> URL? {
        switch self {
        case .google: URL(string: "https://www.google.com/s2/favicons?domain=\(domain)&sz=128")
        case .duckduckgo: URL(string: "https://icons.duckduckgo.com/ip3/\(domain).ico")
        case .off: nil
        }
    }
}

/// Logos des sites bloqués. Cache sur disque : un site déjà vu ne redemande rien, même hors ligne.
@MainActor
final class SiteIcons: ObservableObject {
    static let shared = SiteIcons()

    /// Change à chaque nouveau logo, pour rafraîchir l'affichage.
    @Published private(set) var revision = 0
    private let directory: URL
    private var memory: [String: NSImage] = [:]
    private var inFlight = Set<String>()
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral   // ni cookies ni cache partagé
        config.timeoutIntervalForRequest = 10
        config.httpAdditionalHeaders = ["User-Agent": "icon-fetch"]
        return URLSession(configuration: config)
    }()

    private init() {
        directory = RulesStore.shared.supportURL.appendingPathComponent("icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
    }

    /// Un nom venu du fichier d'état ne doit jamais servir de chemin tel quel.
    private func valid(_ domain: String) -> Bool { RulesStore.normalize(domain) == domain }
    private func file(_ domain: String, _ ext: String) -> URL { directory.appendingPathComponent("\(domain).\(ext)") }

    func image(for domain: String) -> NSImage? {
        guard valid(domain) else { return nil }
        if let cached = memory[domain] { return cached }
        guard let image = NSImage(contentsOf: file(domain, "png")) else { return nil }
        memory[domain] = image
        return image
    }

    func fetch(_ domain: String) async {
        guard valid(domain), image(for: domain) == nil, !inFlight.contains(domain),
              let url = SiteIconSource.current.url(for: domain) else { return }
        // Un site sans logo n'est pas redemandé avant une semaine.
        if let stamp = try? file(domain, "none").resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           Date().timeIntervalSince(stamp) < 7 * 86400 { return }
        inFlight.insert(domain)
        defer { inFlight.remove(domain) }
        do {
            let (data, response) = try await session.data(from: url)
            if (response as? HTTPURLResponse)?.statusCode == 200, ingest(data, for: domain) { return }
            try? Data().write(to: file(domain, "none"))
        } catch {
            // Hors ligne ou service injoignable : on réessaiera au prochain lancement.
        }
    }

    func prefetch(_ domains: [String]) async {
        for domain in domains { await fetch(domain) }
    }

    /// Demande des logos sans dépendre de la vue qui les affiche : fermer ou retaper ne l'interrompt pas.
    func request(_ domains: [String]) {
        let wanted = domains.filter { valid($0) && image(for: $0) == nil }
        guard !wanted.isEmpty else { return }
        Task { await prefetch(wanted) }
    }

    /// Enregistre un logo s'il est bien une image exploitable. Retourne false sinon.
    @discardableResult
    func ingest(_ data: Data, for domain: String) -> Bool {
        guard valid(domain), let source = NSImage(data: data),
              let rep = source.representations.max(by: { $0.pixelsWide < $1.pixelsWide }),
              rep.pixelsWide >= 16, rep.pixelsHigh >= 16 else { return false }
        // Ramené à 128 px au plus et réécrit en PNG : un format unique, un poids faible.
        let longest = CGFloat(max(rep.pixelsWide, rep.pixelsHigh))
        let scale = min(1, 128 / longest)
        let width = max(1, Int(CGFloat(rep.pixelsWide) * scale)), height = max(1, Int(CGFloat(rep.pixelsHigh) * scale))
        guard let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: out) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = out.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: file(domain, "png"), options: .atomic)
        } catch { return false }
        try? FileManager.default.removeItem(at: file(domain, "none"))
        memory[domain] = NSImage(data: png)
        revision += 1
        return true
    }

    /// Un site retiré de la liste n'a plus besoin de son logo.
    func forget(_ domain: String) {
        guard valid(domain) else { return }
        memory[domain] = nil
        try? FileManager.default.removeItem(at: file(domain, "png"))
        try? FileManager.default.removeItem(at: file(domain, "none"))
        revision += 1
    }
}
