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
        case welcome, apps, sites, profile, contact, permissions, promise

        var title: String {
            switch self {
            case .welcome: String(localized: "Bienvenue dans Immerseal")
            case .apps: String(localized: "Quelles apps bloquer ?")
            case .sites: String(localized: "Quels sites bloquer ?")
            case .profile: String(localized: "Tes coordonnées")
            case .contact: String(localized: "Qui peut t'aider à tenir ?")
            case .permissions: String(localized: "Dernières autorisations")
            case .promise: String(localized: "Ta promesse")
            }
        }
        var subtitle: String {
            switch self {
            case .welcome: String(localized: "Un engagement pris à tête reposée, qui tient quand l'envie arrive.")
            case .apps: String(localized: "Tu pourras en ajouter d'autres à tout moment.")
            case .sites: String(localized: "Choisis dans les suggestions ou entre une adresse.")
            case .profile: String(localized: "Pour que personne ne puisse approuver à ta place avec ton propre compte.")
            case .contact: String(localized: "Cette personne reçoit tes demandes de pause et répond OUI ou NON.")
            case .permissions: String(localized: "Elles permettent au blocage de tenir.")
            case .promise: String(localized: "Rien n'est verrouillé avant la fin. Tu peux encore changer d'avis.")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if step == .welcome || step == .promise {
                    Nimbus(mood: step == .promise ? .pause : .calm, size: 120)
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
                    if step == .profile { saveProfile() }
                    move(1)
                }
                .buttonStyle(PrimaryPill())
                .keyboardShortcut(.defaultAction)
                .disabled(step == .profile && !profileReady)
                // À la dernière étape, c'est le bouton à maintenir qui engage.
                .opacity(step == .promise ? 0 : 1)
                .disabled(step == .promise)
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
        if step == .contact && store.eligibleContacts.isEmpty { return String(localized: "Plus tard") }
        return String(localized: "Continuer")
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
                feature("hand.raised.fill", String(localized: "Bloque ce qui te distrait"), String(localized: "Les apps se ferment et les sites sont redirigés."))
                feature("person.2.fill", String(localized: "Un proche accorde les pauses"), String(localized: "Par Messages, sans rien installer de son côté."))
                feature("lock.fill", String(localized: "Difficile à défaire sur un coup de tête"), String(localized: "Ajouter est libre, retirer demande une pause."))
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
                    CheckedField(title: String(localized: "Mon courriel"), text: $myEmail, prompt: "toi@gmail.com") {
                        Handle.isEmail($0) ? nil : String(localized: "Il manque une partie, par exemple « .com ».")
                    }
                    .textContentType(.emailAddress)
                    CheckedField(title: String(localized: "Mon numéro"), text: $myPhone, prompt: "+1 514 000 0000") {
                        Handle.isPhone($0) ? nil : String(localized: "Écris le numéro complet, avec l'indicatif.")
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
                                Avatar(name: c.name, size: 32)
                            } trailing: {
                                Button("Envoyer un test") {
                                    testNote = switch ApprovalService.shared.sendTest(to: c) {
                                    case .sent: String(localized: "Message test envoyé à \(c.name).")
                                    case .draft: String(localized: "Brouillon ouvert dans Messages : envoie-le.")
                                    default: String(localized: "Pas parti : autorise Immerseal à contrôler Messages.")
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
                    ListRow(title: String(localized: "Protection permanente"),
                            subtitle: String(localized: "Bloque même si Immerseal est quitté. Mot de passe administrateur requis.")) {
                        SymbolTile(symbol: "lock.shield.fill", color: .indigo)
                    } trailing: {
                        if daemon {
                            Label("Installée", systemImage: "checkmark.circle.fill")
                        } else {
                            Button("Installer…") { daemon = HostsHelperInstaller.install() }
                                .buttonStyle(GlassPill(small: true))
                        }
                    }
                    ListRow(title: String(localized: "Lire les réponses"), subtitle: String(localized: "Accès complet au disque, puis relance Immerseal.")) {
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
        case .promise:
            let name = store.eligibleContacts.first?.name ?? String(localized: "ton proche")
            let total = store.apps.count + store.sites.count
            VStack(alignment: .leading, spacing: 16) {
                pact("lock.fill", total == 0 ? String(localized: "Tu pourras choisir quoi bloquer ensuite.")
                     : total == 1 ? String(localized: "\(Fmt.apps(store.apps.count)) et \(Fmt.sites(store.sites.count)) sera tenu à distance.")
                     : String(localized: "\(Fmt.apps(store.apps.count)) et \(Fmt.sites(store.sites.count)) seront tenus à distance."))
                pact("person.fill.checkmark", String(localized: "Pour une pause, tu la demandes à \(name)."))
                pact("hourglass", String(localized: "À la fin, tout se referme seul."))
                Spacer(minLength: 0)
                HoldButton(title: String(localized: "Maintiens pour t'engager"), seconds: 1.5) { store.setOnboarded() }
                Text("Ajouter un blocage restera toujours libre.").font(.caption).faded()
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 56).padding(.top, 16)
        }
    }

    private func pact(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).frame(width: 22).accessibilityHidden(true)
            Text(text).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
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
