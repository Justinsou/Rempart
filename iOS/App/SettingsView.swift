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

/// La liste, avec en tête le compte, puis une carte seulement quand quelque chose manque.
struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var supporting = false
    @State private var linking = false
    @State private var account: AccountSheet.Reason?
    @State private var notifications: UNAuthorizationStatus?

    var body: some View {
        NavigationStack {
            List {
                if AppStore.usesCloud { accountRow }
                health
                Section(header: Text("Protection").note()) {
                    LabeledContent {
                        Text(store.authorized ? "Actif" : "Inactif").note()
                    } label: { TileLabel(String(localized: "Temps d'écran"), icon: "checkmark.shield.fill", color: 0x30B55B) }
                    if notifications != nil {
                        Button(action: enableNotifications) {
                            LabeledContent {
                                Text(notificationsOn ? String(localized: "Activées") : String(localized: "Désactivées"))
                                    .foregroundStyle(notificationsOn ? .white.opacity(0.85) : Color(hex: 0xFFC9A0))
                            } label: { TileLabel(String(localized: "Notifications"), icon: "bell.fill", color: 0xF2484B) }
                        }
                        .disabled(notificationsOn)
                        .accessibilityHint(notificationsOn ? "" : "Ouvre la demande d'iOS.")
                    }
                    Button { dismiss(); store.tab = .circle } label: {
                        LabeledContent {
                            HStack { Text("\(activeContacts) sur \(AppData.maxContacts)").note(); Chevron() }
                        } label: { TileLabel(String(localized: "Proches"), icon: "person.2.fill", color: 0x7457E8) }
                    }
                }.rowGlass()

                Section(header: Text("Appareils").note()) {
                    Button(action: link) {
                        HStack { TileLabel(String(localized: "Relier un autre appareil"), icon: "laptopcomputer.and.iphone", color: 0x2F8CF0); Spacer(); Chevron() }
                    }
                }.rowGlass()

                // iOS gère la langue de chaque app dans ses propres réglages.
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        HStack {
                            TileLabel(String(localized: "Langue"), icon: "globe", color: 0x2F8CF0)
                            Spacer()
                            Text(Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "fr")?.capitalized ?? "").note()
                            Chevron()
                        }
                    }
                    .accessibilityHint(String(localized: "Change la langue d'Immerseal dans les réglages de l'iPhone."))
                } footer: {
                    Text("Change la langue d'Immerseal dans les réglages de l'iPhone.").note()
                }.rowGlass()

                Section {
                    Button { supporting = true } label: {
                        HStack { TileLabel(String(localized: "Soutenir l'app"), icon: "heart.fill", color: 0xFF6F9E); Spacer(); Chevron() }
                    }
                    NavigationLink { HowItWorks() } label: { TileLabel(String(localized: "Comment ça marche"), icon: "questionmark.circle.fill", color: 0x5B6273) }
                    if let privacy = AppLinks.privacy {
                        Link(destination: privacy) {
                            HStack { TileLabel(String(localized: "Confidentialité"), icon: "lock.fill", color: 0x5B6273); Spacer(); Chevron() }
                        }
                    }
                } header: { Text(AppInfo.name).note() } footer: {
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .note().frame(maxWidth: .infinity).padding(.top, 12)
                }.rowGlass()
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .sheetBackground()
            .task(id: phase) { await readNotifications() }
        }
        .sheet(isPresented: $supporting) { SupportView() }
        .sheet(isPresented: $linking) { LinkMacView() }
        .sheet(item: $account, onDismiss: { if account == nil, linkingAfterAccount, store.session != nil { linkingAfterAccount = false; linking = true } }) {
            AccountSheet(reason: $0)
        }
    }

    @State private var linkingAfterAccount = false

    private var notificationsOn: Bool { notifications == .authorized || notifications == .provisional }
    private var activeContacts: Int { store.data.contacts.filter { $0.leaving == nil }.count }

    @ViewBuilder private var accountRow: some View {
        Section {
            if let session = store.session {
                NavigationLink { ProfileView() } label: {
                    HStack(spacing: 14) {
                        Avatar(name: session.name.isEmpty ? "?" : session.name, size: 50)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.name.isEmpty ? String(localized: "Ton profil") : session.name).font(.title3.bold())
                            Text("Profil et compte").font(.subheadline).note()
                        }
                    }
                    .padding(.vertical, 4)
                }
            } else {
                Button { account = .existing } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 44)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Te connecter").font(.title3.bold())
                            Text("Pour inviter tes proches et relier ton Mac").font(.subheadline).note()
                        }
                        Spacer(); Chevron()
                    }
                    .padding(.vertical, 4)
                }
            }
        }.rowGlass()
    }

    /// Ce qui manque en premier, avec le geste pour le régler. Une ligne verte quand tout va bien.
    @ViewBuilder private var health: some View {
        Section {
            if !store.authorized {
                HealthCard(title: String(localized: "Le blocage est inactif"), text: String(localized: "\(AppInfo.name) n'a plus accès à Temps d'écran."),
                           action: String(localized: "Redonner l'accès")) { Task { await store.authorize() } }
            } else if activeContacts == 0 {
                HealthCard(title: String(localized: "Personne ne garde la clé"), text: String(localized: "Sans proche, personne ne peut t'accorder de pause."),
                           action: String(localized: "Inviter un proche")) { dismiss(); store.tab = .circle }
            } else if notifications != nil, !notificationsOn {
                HealthCard(title: String(localized: "Une chose à régler"), text: String(localized: "Sans notifications, tu ne sauras pas quand ton proche répond."),
                           action: String(localized: "Activer les notifications"), run: enableNotifications)
            } else if notifications != nil {
                Label { Text("**Tout est en place.** Accès, notifications et proches.") } icon: {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(Color(hex: 0x7CF2C4))
                }
                .font(.subheadline)
                .listRowBackground(Color(hex: 0x7CF2C4).opacity(0.12))
            }
        }
    }

    private func link() {
        if store.session == nil { linkingAfterAccount = true; account = .linkMac } else { linking = true }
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

extension AccountSheet.Reason: Identifiable {
    var id: String { title }
}

private struct HealthCard: View {
    let title: String
    let text: String
    let action: String
    var run: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NimbusView(mood: .waiting, size: 44).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).note().fixedSize(horizontal: false, vertical: true)
                Button(action, action: run).buttonStyle(SmallButton())
            }
        }
        .padding(.vertical, 6)
        .listRowBackground(LinearGradient(colors: [Color(hex: 0xFFC9A0).opacity(0.22), .white.opacity(0.08)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
        .accessibilityElement(children: .contain)
    }
}

private struct HowItWorks: View {
    var body: some View {
        List {
            Section {
                Label("Ajouter un blocage est libre. En retirer un demande une pause.", systemImage: "lock.fill")
                Label("Tu demandes une pause à un proche. Sans réponse en 30 minutes, elle expire : tu peux la refaire à quelqu'un d'autre.", systemImage: "person.2.fill")
                Label("À la fin de la pause, le blocage revient seul.", systemImage: "hourglass")
                Label("Trois proches au plus. Un proche retiré reste en place encore 3 heures.", systemImage: "person.crop.circle.badge.minus")
            }.rowGlass()
        }
        .navigationTitle("Comment ça marche")
        .sheetBackground()
    }
}

/// Un libellé de réglage : icône blanche sur une tuile de couleur.
struct TileLabel: View {
    let title: String
    let icon: String
    let color: UInt32
    init(_ title: String, icon: String, color: UInt32) { self.title = title; self.icon = icon; self.color = color }

    var body: some View {
        Label {
            Text(title).foregroundStyle(.white)
        } icon: {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color(hex: color), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

struct Chevron: View {
    var body: some View { Image(systemName: "chevron.right").font(.footnote.bold()).opacity(0.6).accessibilityHidden(true) }
}
