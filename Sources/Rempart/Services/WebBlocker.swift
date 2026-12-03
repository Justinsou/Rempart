import AppKit
import Foundation

@MainActor
final class WebBlocker {
    static let shared = WebBlocker()

    private struct Browser { let bundleID: String; let tabKind: String }
    private let browsers = [
        Browser(bundleID: "com.apple.Safari", tabKind: "current tab"),
        Browser(bundleID: "com.google.Chrome", tabKind: "active tab"),
        Browser(bundleID: "com.brave.Browser", tabKind: "active tab"),
        Browser(bundleID: "com.microsoft.edgemac", tabKind: "active tab"),
        Browser(bundleID: "company.thebrowser.Browser", tabKind: "active tab")
    ]
    private var timer: Timer?
    /// Navigateurs qui ont refusé l'automatisation, avec l'heure du dernier essai.
    private(set) var denied: [String: Date] = [:]
    private(set) var allowed = Set<String>()

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.scan() }
        }
    }

    private func scan() {
        let store = RulesStore.shared
        guard !store.sites.isEmpty else { return }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        // Après un refus, nouvel essai toutes les 30 s : l'autorisation a pu être accordée.
        for b in browsers where running.contains(b.bundleID)
            && denied[b.bundleID].map({ Date().timeIntervalSince($0) > 30 }) ?? true {
            let listScript = """
            tell application id "\(b.bundleID)"
              set out to ""
              repeat with i from 1 to (count of windows)
                try
                  set out to out & i & "|" & (URL of \(b.tabKind) of window i) & linefeed
                end try
              end repeat
              return out
            end tell
            """
            guard let result = run(listScript, bundle: b.bundleID) else { continue }
            for line in result.components(separatedBy: "\n") {
                let parts = line.split(separator: "|", maxSplits: 1).map(String.init)
                guard parts.count == 2, let idx = Int(parts[0]),
                      let host = URLComponents(string: parts[1])?.host,
                      let domain = store.isSiteBlocked(host: host) else { continue }
                redirect(b, window: idx, domain: domain)
            }
        }
    }

    private func redirect(_ b: Browser, window: Int, domain: String) {
        guard let res = Bundle.main.resourcePath else { return }
        let page = "file://" + res + "/block.html#" + domain + "|" + MascotStyle.current.rawValue
        let script = """
        tell application id "\(b.bundleID)"
          set URL of \(b.tabKind) of window \(window) to "\(page)"
        end tell
        """
        _ = run(script, bundle: b.bundleID)
        RulesStore.shared.recordBlock()
    }

    private func run(_ source: String, bundle: String) -> String? {
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        if let err, let code = err[NSAppleScript.errorNumber] as? Int, code == -1743 {
            denied[bundle] = Date()
            allowed.remove(bundle)
        } else if err == nil {
            denied[bundle] = nil
            allowed.insert(bundle)
        }
        return result?.stringValue
    }
}
