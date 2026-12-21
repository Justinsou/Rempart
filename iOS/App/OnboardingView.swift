import SwiftUI

/// Sept écrans, environ deux minutes. Le compte n'est demandé qu'au moment d'inviter le proche.
/// La règle, une question, la fenêtre d'iOS préparée, quoi fermer, le proche, la promesse, la fête.
struct OnboardingView: View {
    /// Appelé par « Aller à l'accueil », une fois le blocage activé.
    var finished: () -> Void = {}
    @EnvironmentObject var store: AppStore
    @State private var step = 0
    @State private var habit: String?
    @State private var refused = false
    @State private var signingIn = false

    private static let total = 7
    private static let habits = ["Réseaux sociaux", "Vidéos", "Jeux", "Nouvelles", "Magasinage", "Autre"]

    var body: some View {
        ZStack {
            Group {
                switch step {
                case 0: rule
                case 1: question
                case 2: access
                case 3: blocks
                case 4: contact
                case 5: promise
                default: done
                }
            }
            .id(step)
            .transition(.asymmetric(insertion: Motion.rise, removal: .opacity))
        }
        .moodBackground(step == 2 ? .waiting : step >= 5 ? .pause : .calm)
        .sheet(isPresented: $signingIn) { AccountSheet(reason: .existing) }
    }

    private func go(_ next: Int) {
        withAnimation(Motion.reduced ? .easeOut(duration: 0.12) : Motion.scene) { step = next }
        AccessibilityNotification.ScreenChanged().post()
    }

    // MARK: 1 · La règle

    private var rule: some View {
        page(back: false) {
            NimbusView(mood: .calm, size: 200)
            VStack(alignment: .leading, spacing: 10) {
                pact("hand.tap.fill", "Tu choisis.")
                pact("person.fill.checkmark", "Un proche décide.")
                pact("lock.fill", "Ça se referme seul.")
            }
            .font(.title2.bold())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text("\(AppInfo.name) ferme les apps qui te prennent trop de temps. Pour les rouvrir, il faut l'accord d'une personne de confiance.".tied)
                .multilineTextAlignment(.center).opacity(0.9)
        } bottom: {
            Button("Commencer") { go(1) }.buttonStyle(BigButton())
            if AppStore.usesCloud, store.session == nil {
                Button("J'ai déjà un compte") { signingIn = true }.fontWeight(.semibold).frame(minHeight: 44)
            }
        }
    }

    private func pact(_ icon: String, _ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon).frame(width: 32).foregroundStyle(Color(hex: 0x7CF2C4)) }
    }

    // MARK: 2 · Une question

    private var question: some View {
        page {
            HStack(alignment: .top, spacing: 10) {
                NimbusView(mood: .calm, size: 56)
                Text("Qu'est-ce qui te prend le plus de temps ?")
                    .font(.title3.bold())
                    .padding(14)
                    .background(.white.opacity(0.14), in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18))
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                ForEach(Self.habits, id: \.self) { h in Choice(title: h, selected: habit == h) { habit = h } }
            }
            if let habit {
                Text(habit == "Autre" ? "Noté. Tu les choisiras toi-même à la prochaine étape."
                     : "Noté. Cherche-les dans la liste d'iOS à la prochaine étape : \(habit.lowercased()).")
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .transition(Motion.rise)
            }
        } bottom: {
            Button("Continuer") { go(2) }.buttonStyle(BigButton()).disabled(habit == nil)
        }
        .fading(Motion.enter, value: habit)
    }

    // MARK: 3 · La fenêtre d'iOS, préparée

    private var access: some View {
        page {
            NimbusView(mood: .waiting, size: 150)
            Text(refused ? "iOS n'a pas donné l'accès" : "iOS va te demander l'accès").bigTitle()
            Text(refused ? "Sans lui, rien ne peut être bloqué. Réessaie, puis touche « Continuer » dans la fenêtre d'Apple.".tied
                 : "C'est iOS qui ferme les apps. Dans la fenêtre qui s'ouvre, touche « Continuer », puis entre ton code.".tied)
                .multilineTextAlignment(.center).opacity(0.9)
            VStack(alignment: .leading, spacing: 10) {
                pact("iphone", "Ta liste reste sur ton iPhone")
                pact("eye.slash.fill", "Je ne vois pas ce que tu fais dans tes apps")
            }
            .padding(16)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } bottom: {
            Button(refused ? "Réessayer" : "J'ai compris") {
                Task {
                    await store.authorize()
                    if store.authorized { refused = false; go(3) } else { Motion.run { refused = true } }
                }
            }
            .buttonStyle(BigButton())
            #if targetEnvironment(simulator)
            Button("Continuer sans blocage (simulateur)") { go(3) }.font(.footnote).frame(minHeight: 44)
            #endif
        }
    }

    // MARK: 4 · Quoi fermer

    private var blocks: some View {
        NavigationStack {
            List {
                Section {} header: {
                    Text("Rien n'est verrouillé avant la fin. Tu peux encore changer d'avis.").font(.body).note().textCase(nil)
                }
                BlockSections()
            }
            .navigationTitle("Qu'est-ce qu'on ferme ?")
            .toolbar { backButton }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button("Continuer") { go(4) }.buttonStyle(BigButton()).disabled(store.blockedCount == 0)
                    footnote(store.blockedCount == 0 ? "Choisis au moins une app ou un site." : nil)
                }
                .bottomBar()
            }
            .moodBackground(.calm)
            .modifier(FlashBar())
        }
    }

    // MARK: 5 · Le proche

    private var contact: some View {
        page(alignment: .leading) {
            Text("Qui garde la clé ?").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text("Quelqu'un qui te connaît et qui osera dire non. C'est ce qui rend \(AppInfo.name) efficace.").opacity(0.9)
            if let c = store.data.contacts.first {
                HStack(spacing: 12) {
                    Avatar(name: c.name, size: 48, ring: c.ring)
                    VStack(alignment: .leading) {
                        Text(c.name).font(.headline)
                        Text(c.joined ? "Ajouté" : "Invitation envoyée").font(.subheadline).note()
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
            } else {
                InviteForm { go(5) }
            }
        } bottom: {
            if !store.data.contacts.isEmpty { Button("Continuer") { go(5) }.buttonStyle(BigButton()) }
        }
    }

    // MARK: 6 · La promesse

    private var promise: some View {
        let name = store.data.contacts.first?.name ?? "ton proche"
        return page(alignment: .leading) {
            Text("Ta promesse").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 14) {
                pact("lock.fill", "\(blockedSummary) \(store.blockedCount > 1 ? "seront fermés" : "sera fermé").")
                pact("person.fill.checkmark", "Pour une pause, tu la demandes à \(name).")
                pact("hourglass", "À la fin, tout se referme seul.")
            }
            .font(.title3)
        } bottom: {
            HoldButton(title: "Maintiens pour t'engager") {
                store.finishOnboarding()
                go(6)
            }
            footnote("Ajouter un blocage restera toujours libre.")
        }
    }

    // MARK: 7 · C'est fermé

    private var done: some View {
        page(back: false) {
            NimbusView(mood: .pause, size: 200)
            Text("C'est fermé.").bigTitle()
            Text(blockedSummary + (store.blockedCount > 1 ? " sont bloqués." : " est bloqué.")).opacity(0.9)
            if let c = store.data.contacts.first, !c.joined { Text("\(c.name) a reçu ton invitation.").opacity(0.9) }
        } bottom: {
            Button("Aller à l'accueil", action: finished).buttonStyle(BigButton())
        }
        .sensoryFeedback(.success, trigger: step)
    }

    // MARK: Morceaux

    /// « 3 apps et 2 sites »
    private var blockedSummary: String {
        let apps = store.selection.applicationTokens.count + store.selection.categoryTokens.count
        let sites = store.selection.webDomainTokens.count + store.data.sites.count
        let a = apps == 0 ? nil : "\(apps) app\(apps > 1 ? "s" : "")"
        let s = sites == 0 ? nil : "\(sites) site\(sites > 1 ? "s" : "")"
        return [a, s].compactMap { $0 }.joined(separator: " et ").capitalizedFirst
    }

    @ToolbarContentBuilder private var backButton: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Button("Retour", systemImage: "chevron.left") { go(step - 1) } }
    }

    private func footnote(_ extra: String?) -> some View {
        Text([extra, "Étape \(step + 1) sur \(Self.total)"].compactMap { $0 }.joined(separator: " · "))
            .font(.footnote).note().multilineTextAlignment(.center)
    }

    private func page(back: Bool = true, alignment: HorizontalAlignment = .center,
                      @ViewBuilder content: () -> some View, @ViewBuilder bottom: () -> some View) -> some View {
        let main = content(), foot = bottom()
        return NavigationStack {
            GeometryReader { g in
                ScrollView {
                    VStack(alignment: alignment, spacing: 18) {
                        Spacer(minLength: 0)
                        main
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: Alignment(horizontal: alignment, vertical: .center))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    foot
                    if step < 6 && step != 5 { footnote(nil) }
                }
                .padding(.horizontal, 24).padding(.bottom, 12)
            }
            .toolbar { if back { backButton } }
            .moodBackground(step == 2 ? .waiting : step >= 5 ? .pause : .calm)
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// On garde le doigt appuyé : le geste est voulu, pas un toucher par erreur.
/// Avec VoiceOver ou le Contrôle de sélection, une activation suffit.
struct HoldButton: View {
    let title: String
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var fired = false
    private let duration = 1.4

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.white.opacity(0.25))
            Capsule().fill(.white).frame(maxWidth: .infinity).scaleEffect(x: progress, anchor: .leading)
            Text(title).font(.headline).foregroundStyle(Color(hex: 0x14103A)).frame(maxWidth: .infinity)
                .blendMode(.normal)
        }
        .frame(minHeight: 56)
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: duration, maximumDistance: 40) {
            fire()
        } onPressingChanged: { pressing in
            guard !fired else { return }
            withAnimation(pressing ? .linear(duration: duration) : .easeOut(duration: 0.2)) { progress = pressing ? 1 : 0 }
        }
        .sensoryFeedback(.success, trigger: fired)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Active le blocage. Après, retirer un blocage demandera l'accord de ton proche.")
        .accessibilityAction { fire() }
    }

    private func fire() {
        guard !fired else { return }
        fired = true
        progress = 1
        action()
    }
}
