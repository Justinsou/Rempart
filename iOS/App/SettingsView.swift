import SwiftUI
import UserNotifications

extension View {
    /// Les réglages s'ouvrent depuis tous les onglets, toujours au même endroit.
    func settingsButton() -> some View { modifier(SettingsButton()) }
}

private struct SettingsButton: ViewModifier {
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { open = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Réglages")
                }
            }
            .sheet(isPresented: $open) { SettingsView() }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var supporting = false
    @State private var notifications: UNAuthorizationStatus?

    var body: some View {
        NavigationStack {
            List {
                if AppStore.usesCloud {
                    AccountSections()
                    AccountActions()
                }
                Section(header: Text("Protection").note()) {
                    LabeledContent { Text(store.authorized ? "Actif" : "Inactif").note() } label: {
                        Label("Accès à Temps d'écran", systemImage: store.authorized ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    }
                    if !store.authorized { Button("Redonner l'accès") { Task { await store.authorize() } } }
                    if let notifications {
                        LabeledContent { Text(notifications == .authorized ? "Activées" : "Désactivées").note() } label: {
                            Label("Notifications", systemImage: notifications == .authorized ? "bell.fill" : "bell.slash.fill")
                        }
                        if notifications != .authorized { Button("Activer les notifications", action: enableNotifications) }
                    }
                }.rowGlass()

                Section {
                    Button { supporting = true } label: {
                        HStack {
                            Label("Soutenir \(AppInfo.name)", systemImage: "heart.fill")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.bold()).opacity(0.6).accessibilityHidden(true)
                        }
                    }
                } footer: { Text("L'app est gratuite. Contribuer est facultatif et ne débloque rien.").note() }
                .rowGlass()

                Section(header: Text("Comment ça marche").note()) {
                    Label("Ajouter un blocage est libre. En retirer un demande une pause.", systemImage: "lock.fill")
                    Label("Un proche accorde la pause. Sans réponse en 30 minutes, la demande expire.", systemImage: "person.2.fill")
                    Label("À la fin de la pause, le blocage revient seul.", systemImage: "hourglass")
                }.rowGlass()

                Section {
                    LabeledContent("Version") {
                        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "").note()
                    }
                }.rowGlass()
            }
            .navigationTitle("Réglages")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Terminé") { dismiss() } } }
            .sheetBackground()
            .task(id: phase) { await readNotifications() }
        }
        .sheet(isPresented: $supporting) { SupportView() }
    }

    private func readNotifications() async {
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// iOS ne pose la question qu'une fois. Après un refus, il faut passer par les réglages de l'iPhone.
    private func enableNotifications() {
        guard notifications == .notDetermined else {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            return
        }
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await readNotifications()
        }
    }
}
