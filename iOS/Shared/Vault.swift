import Foundation
import FamilyControls

/// Ce que l'app et ses extensions partagent, dans le dossier commun du groupe.
/// Les jetons d'apps d'Apple restent ici : ils ne quittent jamais l'appareil.
enum Vault {
    private static let defaults = UserDefaults(suiteName: AppInfo.group)
    private static let dataKey = "data", selectionKey = "selection", askKey = "openAsk"

    /// nil si rien n'a encore été enregistré ou si la lecture échoue.
    static func loadData() -> AppData? { load(dataKey) }
    static func loadSelection() -> FamilyActivitySelection? { load(selectionKey) }
    static func save(_ data: AppData) { save(data, dataKey) }
    static func save(_ selection: FamilyActivitySelection) { save(selection, selectionKey) }

    /// Posé par l'écran de blocage : à l'ouverture, l'app va droit à la demande de pause.
    static func requestAskScreen() { defaults?.set(true, forKey: askKey) }
    static func consumeAskScreen() -> Bool {
        defer { defaults?.removeObject(forKey: askKey) }
        return defaults?.bool(forKey: askKey) ?? false
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    private static func save<T: Encodable>(_ value: T, _ key: String) {
        if let d = try? JSONEncoder().encode(value) { defaults?.set(d, forKey: key) }
    }
}
