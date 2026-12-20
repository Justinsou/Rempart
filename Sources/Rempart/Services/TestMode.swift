import Foundation

/// Essais de l'interface sans toucher aux vrais blocages, à Messages ni au service système.
/// N'existe que dans les versions de développement : dans la version installée, ce serait un contournement.
enum TestMode {
    #if DEBUG
    /// Dossier de données à part, donné par IMMERSEAL_ESSAI.
    static let folder: URL? = ProcessInfo.processInfo.environment["IMMERSEAL_ESSAI"]
        .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
    #else
    static let folder: URL? = nil
    #endif
    /// Pour essayer « Réduire les animations » sans toucher au réglage du Mac.
    static let lessMotion = isOn && ProcessInfo.processInfo.environment["IMMERSEAL_SANS_MOUVEMENT"] != nil
    static var isOn: Bool { folder != nil }
}
