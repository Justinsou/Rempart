import DeviceActivity
import Foundation
import UserNotifications

/// Réveillée par iOS à la fin d'une pause, même si l'app est fermée.
final class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity == .pause else { return }
        // iOS peut appeler quelques secondes trop tôt.
        Blocker.restore(now: .now.addingTimeInterval(60))
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Ta pause est terminée")
        content.body = String(localized: "Tes apps sont de nouveau bloquées.")
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "pauseEnd", content: content, trigger: nil))
    }
}
