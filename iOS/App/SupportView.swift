import StoreKit
import SwiftUI

/// Contribuer, si on veut. Rien n'est bridé sans, rien n'est débloqué avec.
struct SupportView: View {
    @EnvironmentObject var tips: TipStore
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: String?
    @State private var everyMonth = false
    @State private var managing = false

    /// Le plus petit montant par défaut : le choix d'avance ne doit jamais coûter plus cher.
    private var product: Product? {
        everyMonth ? tips.monthly : tips.products.first { $0.id == chosen } ?? tips.products.first
    }

    var body: some View {
        NavigationStack {
            ZStack { if tips.thanked { thanks.transition(.opacity) } else { choices.transition(.opacity) } }
                .fading(Motion.scene, value: tips.thanked)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
                .sheetBackground()
        }
        .task { await tips.load(); if tips.plan != nil { everyMonth = true } }
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: managing) { _, open in if !open { Task { await tips.refreshPlan() } } }
        .onDisappear { tips.reset() }
        .interactiveDismissDisabled(tips.buying)
    }

    private var choices: some View {
        ScrollView {
            VStack(spacing: 14) {
                NimbusView(mood: .calm, size: 130)
                Text("Soutenir \(AppInfo.name)".tied).font(.title.bold())
                Text("L'app est gratuite et complète. Si elle t'aide, tu peux contribuer à la garder en vie.".tied)
                    .opacity(0.9)
                switch tips.phase {
                case .loading: ProgressView("Chargement des montants…").padding(.top, 20)
                case .unavailable: unavailable
                case .ready:
                    // « Une fois » d'avance : on ne s'engage jamais chaque mois sans l'avoir choisi.
                    if tips.monthly != nil {
                        Picker("Fréquence", selection: $everyMonth) {
                            Text("Une fois").tag(false)
                            Text("Chaque mois").tag(true)
                        }
                        .pickerStyle(.segmented).disabled(tips.buying).padding(.top, 6)
                    }
                    if !everyMonth { amounts } else if let plan = tips.plan { current(plan) } else { monthly }
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { if everyMonth, tips.plan != nil { manageBar } else if let product { bar(product) } }
    }

    private var amounts: some View {
        VStack(spacing: 10) {
            ForEach(tips.products) { p in
                let on = p.id == product?.id
                Button { chosen = p.id } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                            .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                        Text(p.displayName).multilineTextAlignment(.leading)
                        Spacer()
                        Text(p.displayPrice).fontWeight(.semibold).monospacedDigit()
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(minHeight: 56)
                    .background(.white.opacity(on ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.white.opacity(on ? 0.9 : 0.15), lineWidth: on ? 2 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fading(Motion.press, value: on)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .disabled(tips.buying)
        .padding(.top, 10)
    }

    private var monthly: some View {
        VStack(spacing: 14) {
            if let p = tips.monthly {
                VStack(spacing: 4) {
                    Text(p.displayName).font(.headline)
                    (Text(p.displayPrice).font(.title.bold()) + Text(" par mois"))
                }
                .padding(16).frame(maxWidth: .infinity)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
            }
            Text("Tu annules quand tu veux, ici ou dans les réglages de l'iPhone, au moins 24 heures avant le renouvellement. L'app reste la même, avec ou sans.")
                .font(.subheadline).opacity(0.9)
            HStack(spacing: 20) {
                Link("Conditions", destination: AppLinks.terms)
                if let privacy = AppLinks.privacy { Link("Confidentialité", destination: privacy) }
                Button("Restaurer") { Task { await tips.restore() } }.disabled(tips.buying)
            }
            .font(.subheadline.weight(.semibold)).underline().frame(minHeight: 44)
        }
        .padding(.top, 10)
    }

    private func current(_ plan: TipStore.Plan) -> some View {
        VStack(spacing: 6) {
            Label("Tu contribues chaque mois. Merci !", systemImage: "heart.fill").font(.headline)
            if let end = plan.end {
                let day = end.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "fr_CA")))
                Text(plan.renews ? "Prochain paiement le \(day)." : "Annulée. Elle prend fin le \(day), sans autre paiement.")
                    .font(.subheadline).opacity(0.9)
            }
        }
        .padding(16).frame(maxWidth: .infinity)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.top, 10)
    }

    private var manageBar: some View {
        Button("Gérer ou annuler") { managing = true }.buttonStyle(BigButton()).bottomBar()
    }

    private var unavailable: some View {
        VStack(spacing: 12) {
            Text("Les montants ne sont pas disponibles pour l'instant.").opacity(0.9)
            Button("Réessayer") { Task { await tips.load() } }.buttonStyle(.bordered)
        }
        .padding(.top, 16)
    }

    private func bar(_ p: Product) -> some View {
        VStack(spacing: 8) {
            if let note = tips.note { Label(note, systemImage: "info.circle.fill").font(.subheadline) }
            Button(tips.buying ? "Un instant…" : "Contribuer \(p.displayPrice)\(everyMonth ? " par mois" : "")") { Task { await tips.buy(p) } }
                .buttonStyle(BigButton()).disabled(tips.buying)
            Text(everyMonth
                 ? "\(p.displayPrice) par mois, plus taxes s'il y a lieu. Renouvelé chaque mois par Apple, jusqu'à ce que tu annules."
                 : "Payé une seule fois, par Apple. Taxes en sus, s'il y a lieu. Une contribution ne débloque rien.")
                .font(.footnote).opacity(0.85).multilineTextAlignment(.center)
        }
        .bottomBar()
    }

    private var thanks: some View {
        VStack(spacing: 14) {
            Spacer()
            NimbusView(mood: .pause, size: 200)
            Text("Merci !").bigTitle()
            Text("Ta contribution aide à garder \(AppInfo.name) gratuite pour tout le monde.")
                .multilineTextAlignment(.center).opacity(0.9)
            Spacer()
            Button("Terminé") { dismiss() }.buttonStyle(BigButton()).padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .sensoryFeedback(.success, trigger: tips.thanked)
    }
}

/// Apple exige ces deux liens à côté d'un abonnement.
enum AppLinks {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// À remplir quand la politique sera en ligne (docs/lancement/confidentialite.md), avant la mise en vente.
    static let privacy: URL? = nil
}

/// Discrète, sur l'accueil seulement, quand tout va bien et après deux semaines.
struct SupportCard: View {
    @ObservedObject private var support = SupportState.shared
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(AppInfo.name) t'aide ?").font(.headline)
            Text("Tu peux soutenir l'app, si tu en as envie.").font(.subheadline).opacity(0.9)
            HStack {
                Button("Soutenir l'app", action: open).fontWeight(.semibold)
                Spacer()
                Button("Plus tard") { Motion.run { support.remindLater() } }.opacity(0.9)
            }
            .frame(minHeight: 44)
        }
        .padding(16)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
