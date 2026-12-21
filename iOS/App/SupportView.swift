import StoreKit
import SwiftUI

/// Contribuer, si on veut. Rien n'est bridé sans, rien n'est débloqué avec.
struct SupportView: View {
    @EnvironmentObject var tips: TipStore
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: String?
    @State private var chosenMonthly: String?
    @State private var everyMonth = false
    @State private var managing = false

    /// Le plus petit montant par défaut : le choix d'avance ne doit jamais coûter plus cher.
    private var product: Product? {
        everyMonth ? tips.monthly.first { $0.id == chosenMonthly } ?? tips.monthly.first
            : tips.products.first { $0.id == chosen } ?? tips.products.first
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
                Text(String(localized: "Offre un nuage à Nimbus").tied).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(String(localized: "L'app est gratuite et complète. Un don ne débloque rien : c'est juste un merci.").tied)
                    .opacity(0.9)
                switch tips.phase {
                case .loading: ProgressView("Chargement des montants…").padding(.top, 20)
                case .unavailable: unavailable
                case .ready:
                    if everyMonth, let plan = tips.plan { current(plan) }
                    else if everyMonth { monthly }
                    else { clouds }
                    HStack(spacing: 12) {
                        SupportBadge()
                        Text("Une pastille apparaîtra dans ton profil. Rien d'autre ne change.")
                            .font(.subheadline).multilineTextAlignment(.leading).opacity(0.9)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.25)))
                    .accessibilityElement(children: .combine)
                    // « Une fois » d'avance : on ne s'engage jamais chaque mois sans l'avoir choisi.
                    if !tips.monthly.isEmpty {
                        Toggle(isOn: $everyMonth) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chaque mois").font(.headline)
                                Text("Annulable en tout temps").font(.subheadline).opacity(0.85)
                            }
                        }
                        .tint(Color(hex: 0x7CF2C4))
                        .padding(14)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .disabled(tips.buying)
                        .multilineTextAlignment(.leading)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { if everyMonth, tips.plan != nil { manageBar } else if let product { bar(product) } }
    }

    /// Trois nuages, du plus petit au plus grand. Le plus petit est choisi d'avance.
    private var clouds: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(tips.products.enumerated()), id: \.element.id) { i, p in
                let on = p.id == product?.id
                Button { chosen = p.id } label: {
                    VStack(spacing: 6) {
                        NimbusView(mood: [.calm, .pause, .waiting][min(i, 2)], size: [58, 70, 82][min(i, 2)])
                            .accessibilityHidden(true)
                        Text(p.displayName).font(.footnote.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
                        Text(p.displayPrice).font(.headline).monospacedDigit()
                    }
                    .foregroundStyle(on ? Color(hex: 0x14103A) : .white)
                    .padding(.vertical, 12).padding(.horizontal, 4)
                    .frame(maxWidth: .infinity)
                    .background(on ? .white : .white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(on ? 0.3 : 0), radius: 10, y: 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fading(Motion.press, value: on)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .disabled(tips.buying)
        .padding(.top, 6)
    }

    private func amounts(_ list: [Product], _ choice: Binding<String?>, perMonth: Bool = false) -> some View {
        VStack(spacing: 10) {
            ForEach(list) { p in
                let on = p.id == product?.id
                Button { choice.wrappedValue = p.id } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                            .contentTransition(Motion.reduced ? .identity : .symbolEffect(.replace))
                            .accessibilityHidden(true)
                        Text(p.displayName).multilineTextAlignment(.leading)
                        Spacer()
                        Text(perMonth ? "\(p.displayPrice) / mois" : p.displayPrice).fontWeight(.semibold).monospacedDigit()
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
            amounts(tips.monthly, $chosenMonthly, perMonth: true).padding(.top, -10)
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
                let day = end.formatted(.dateTime.day().month(.wide))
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
            Button(tips.buying ? String(localized: "Un instant…") : everyMonth ? String(localized: "Offrir \(p.displayPrice) par mois") : String(localized: "Offrir \(p.displayPrice)")) { Task { await tips.buy(p) } }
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
            Text("Ta pastille Soutien est dans ton profil.")
                .multilineTextAlignment(.center).opacity(0.9)
            SupportBadge().scaleEffect(1.15).padding(.top, 4)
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

/// Sur l'accueil, au plus une fois par mois, quand tout est calme. Le X la range pour un mois.
struct SupportCard: View {
    @ObservedObject private var support = SupportState.shared
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NimbusView(mood: .calm, size: 46).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Un petit don pour Nimbus ?").font(.headline)
                Text("\(AppInfo.name) est gratuite. Si elle t'aide, tu peux faire un don.").font(.subheadline).opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Donner", action: open).fontWeight(.semibold).underline().frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { Motion.run { support.remindLater() } } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fermer")
            .accessibilityHint("Range cette carte pour un mois.")
        }
        .padding(.leading, 12).padding(.top, 8)
        .background(LinearGradient(colors: [Color(hex: 0xFF8FB8).opacity(0.22), .white.opacity(0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .contain)
    }
}
