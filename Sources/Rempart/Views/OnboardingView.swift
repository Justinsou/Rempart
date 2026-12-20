import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: RulesStore
    @State private var step = Step.welcome
    @State private var apps: [InstalledApp] = []
    @State private var daemon = HostsHelperInstaller.isInstalled
    @State private var login = LoginItem.isEnabled
    @State private var testNote: String?
    @State private var siteInput = ""
    @State private var query = ""
    @State private var myEmail = ""
    @State private var myPhone = ""

    enum Step: Int, CaseIterable {
        case welcome, apps, sites, profile, contact, permissions

        var title: String {
            switch self {
            case .welcome: "Bienvenue dans Immerseal"
            case .apps: "Quelles apps bloquer ?"
            case .sites: "Quels sites bloquer ?"
            case .profile: "Tes coordonnées"
            case .contact: "Qui peut t'aider à tenir ?"
            case .permissions: "Dernières autorisations"
            }
        }
        var subtitle: String {
            switch self {
            case .welcome: "Un engagement pris à tête reposée, qui tient quand l'envie arrive."
            case .apps: "Tu pourras en ajouter d'autres à tout moment."
            case .sites: "Choisis dans les suggestions ou entre une adresse."
            case .profile: "Pour que personne ne puisse approuver à ta place avec ton propre compte."
            case .contact: "Cette personne reçoit tes demandes de pause et répond OUI ou NON."
            case .permissions: "Elles permettent au blocage de tenir."
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if step == .welcome {
                    Nimbus(mood: .calm, size: 120)
                }
                Text(step.title.tied).font(.system(size: 28, weight: .semibold))
                    .multilineTextAlignment(.center)
                Text(step.subtitle.tied)
                    .faded()
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 32).padding(.horizontal, 32).padding(.bottom, 12)

            // Étape rare : on voit qu'on avance. L'ancienne part en fondu, la nouvelle se pose.
            ZStack {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(step)
                    .transition(.asymmetric(insertion: Motion.rise, removal: .opacity))
            }

            HStack {
                Button("Retour") { move(-1) }
                    .buttonStyle(GlassPill())
                    .opacity(step == .welcome ? 0 : 1)
                    .disabled(step == .welcome)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(Step.allCases, id: \.self) {
                        Capsule().fill(.white.opacity($0 == step ? 1 : 0.3))
                            .frame(width: $0 == step ? 18 : 7, height: 7)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Étape \(step.rawValue + 1) sur \(Step.allCases.count)")
                Spacer()
                Button(nextTitle) {
                    if step == .permissions { store.setOnboarded() } else {
                        if step == .profile { saveProfile() }
                        move(1)
                    }
                }
                .buttonStyle(PrimaryPill())
                .keyboardShortcut(.defaultAction)
                .disabled(step == .profile && !profileReady)
            }
            .padding(18)
        }
        .frame(width: 560, height: 580)
        .foregroundStyle(.white)
        .background(LivingGlow(ambiance: .calm))
        .presentationBackground(Ambiance.sheet)
        .preferredColorScheme(.dark)
        .task {
            apps = await Task.detached(priority: .userInitiated) { InstalledApp.scan() }.value
        }
    }

    private var nextTitle: String {
        if step == .permissions { return "Terminer" }
        if step == .contact && store.eligibleContacts.isEmpty { return "Plus tard" }
        return "Continuer"
    }

    private var profileReady: Bool {
        (store.hasOwnEmail || Handle.isEmail(myEmail)) && (store.hasOwnPhone || Handle.isPhone(myPhone))
    }

    private func saveProfile() {
        // Pas encore engagé : on remplace, pour qu'une faute de frappe ne reste pas verrouillée.
        store.ownHandles.forEach(store.removeOwnHandle)
        store.addOwnHandle(myEmail)
        store.addOwnHandle(myPhone)
    }

    private func move(_ delta: Int) {
        withAnimation(Motion.reduced ? .easeOut(duration: 0.12) : Motion.enter) {
            step = Step(rawValue: step.rawValue + delta) ?? step
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            VStack(alignment: .leading, spacing: 18) {
                feature("hand.raised.fill", "Bloque ce qui te distrait", "Les apps se ferment et les sites sont redirigés.")
                feature("person.2.fill", "Un proche accorde les pauses", "Par Messages, sans rien installer de son côté.")
                feature("lock.fill", "Difficile à défaire sur un coup de tête", "Ajouter est libre, retirer demande une pause.")
            }
            .padding(.horizontal, 56)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 20)
        case .apps:
            let found = InstalledApp.search(apps, query)
            VStack(spacing: 8) {
                TextField("Rechercher une app", text: $query).glassField().padding(.horizontal, 28)
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(found) { AppRow(app: $0) }
                    }
                    .padding(.horizontal, 28).padding(.vertical, 12)
                }
                .softEdges()
                .overlay {
                    if apps.isEmpty { ProgressView("Recherche des apps…") }
                    else if found.isEmpty { Text("Aucune app trouvée").faded() }
                }
            }
        case .sites:
            Form {
                Section { AddSiteField(input: $siteInput) }
                Section("Suggestions") { SuggestionChips(showListed: true) }
                if !store.sites.isEmpty {
                    Section("Choisis") { ForEach(store.sites) { SiteRow(site: $0) } }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        case .profile:
            Form {
                Section {
                    CheckedField(title: "Mon courriel", text: $myEmail, prompt: "toi@gmail.com") {
                        Handle.isEmail($0) ? nil : "Il manque une partie, par exemple « .com »."
                    }
                    .textContentType(.emailAddress)
                    CheckedField(title: "Mon numéro", text: $myPhone, prompt: "+1 514 000 0000") {
                        Handle.isPhone($0) ? nil : "Écris le numéro complet, avec l'indicatif."
                    }
                } footer: {
                    Text("Les deux sont requis pour continuer. Ils restent sur ce Mac : indique ceux que tu utilises dans Messages.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .onAppear {
                if myEmail.isEmpty { myEmail = store.ownHandles.first(where: Handle.isEmail) ?? "" }
                if myPhone.isEmpty { myPhone = store.ownHandles.first(where: Handle.isPhone) ?? "" }
            }
        case .contact:
            Form {
                if !store.contacts.isEmpty {
                    Section {
                        ForEach(store.contacts) { c in
                            ListRow(title: c.name, subtitle: c.handle) {
                                Monogram(text: c.name, circle: true)
                            } trailing: {
                                Button("Envoyer un test") {
                                    testNote = switch ApprovalService.shared.sendTest(to: c) {
                                    case .sent: "Message test envoyé à \(c.name)."
                                    case .draft: "Brouillon ouvert dans Messages : envoie-le."
                                    default: "Pas parti : autorise Immerseal à contrôler Messages."
                                    }
                                }
                            }
                        }
                        if let testNote { Text(testNote).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Section {
                    AddContactFields()
                } footer: {
                    if store.contacts.isEmpty {
                        Text("Tu peux le faire plus tard, mais sans proche tu ne pourras rien débloquer.")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        case .permissions:
            Form {
                Section {
                    Toggle("Lancer Immerseal au démarrage du Mac", isOn: $login)
                        .onChange(of: login) { LoginItem.set(login) }
                    ListRow(title: "Protection permanente",
                            subtitle: "Bloque même si Immerseal est quitté. Mot de passe administrateur requis.") {
                        SymbolTile(symbol: "lock.shield.fill", color: .indigo)
                    } trailing: {
                        if daemon {
                            Label("Installée", systemImage: "checkmark.circle.fill")
                        } else {
                            Button("Installer…") { daemon = HostsHelperInstaller.install() }
                                .buttonStyle(GlassPill(small: true))
                        }
                    }
                    ListRow(title: "Lire les réponses", subtitle: "Accès complet au disque, puis relance Immerseal.") {
                        SymbolTile(symbol: "internaldrive.fill", color: .gray)
                    } trailing: {
                        Button("Ouvrir Réglages…") { SystemHealth.openPrivacy("Privacy_AllFiles") }
                    }
                } footer: {
                    Text("macOS demandera aussi à contrôler ton navigateur et Messages la première fois : accepte.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 44, height: 44)
                .glass(radius: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).faded()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
