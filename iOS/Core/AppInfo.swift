import Foundation

enum AppInfo {
    /// Vient de Config/Nom.xcconfig, par l'Info.plist de chaque cible.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Rempart"
    static let group = "group.com.rempart.app"
}
