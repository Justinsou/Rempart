import StoreKit

/// Contribution volontaire, par achat intégré : sur iPhone, c'est la voie prévue par Apple.
/// Trois montants payés une seule fois, ou deux montants par mois (le second pour qui veut donner plus). Les prix viennent de l'App Store, jamais du code.
/// Si Apple ne fournit pas l'abonnement (pas créé, refusé), l'app n'offre que les montants uniques.
@MainActor
final class TipStore: ObservableObject {
    static let ids = ["petite", "moyenne", "grande"].map { "com.rempart.app.contribution.\($0)" }

    /// Même groupe d'abonnement chez Apple : on passe de l'un à l'autre sans payer deux fois.
    static let monthlyIDs = ["mensuelle", "mensuelle.super"].map { "com.rempart.app.contribution.\($0)" }

    /// La contribution mensuelle en cours.
    struct Plan: Equatable { let end: Date?; let renews: Bool }

    enum Phase: Equatable { case loading, ready, unavailable }

    @Published private(set) var products: [Product] = []
    @Published private(set) var monthly: [Product] = []
    @Published private(set) var plan: Plan?
    @Published private(set) var phase = Phase.loading
    @Published private(set) var buying = false
    @Published private(set) var thanked = false
    @Published private(set) var note: String?

    private var updates: Task<Void, Never>?

    init() {
        // Achat approuvé plus tard (Demander d'acheter) ou interrompu : il arrive par ici.
        updates = Task { [weak self] in
            for await result in Transaction.updates { await self?.settle(result, bought: false) }
        }
    }
    deinit { updates?.cancel() }

    func load() async {
        guard products.isEmpty else { return await refreshPlan() }
        phase = .loading
        let all = (try? await Product.products(for: Self.ids + Self.monthlyIDs)) ?? []
        products = all.filter { Self.ids.contains($0.id) }.sorted { $0.price < $1.price }
        monthly = all.filter { Self.monthlyIDs.contains($0.id) }.sorted { $0.price < $1.price }
        await refreshPlan()
        phase = products.isEmpty ? .unavailable : .ready
    }

    func refreshPlan() async {
        let statuses = (try? await monthly.first?.subscription?.status) ?? []
        let active = statuses.first { $0.state == .subscribed || $0.state == .inGracePeriod }
        guard let active, case .verified(let transaction) = active.transaction, case .verified(let renewal) = active.renewalInfo
        else { plan = nil; return }
        plan = Plan(end: transaction.expirationDate, renews: renewal.willAutoRenew)
    }

    /// Nouvel iPhone ou réinstallation : retrouve une contribution mensuelle déjà en cours.
    func restore() async {
        guard !buying else { return }
        buying = true
        note = nil
        defer { buying = false }
        do { try await StoreKit.AppStore.sync() } catch StoreKitError.userCancelled { return } catch {
            note = String(localized: "Apple ne répond pas. Réessaie plus tard.")
            return
        }
        await refreshPlan()
        if plan == nil { note = String(localized: "Aucune contribution mensuelle en cours.") } else { SupportState.shared.thank() }
    }

    func buy(_ product: Product) async {
        guard !buying else { return }
        buying = true
        note = nil
        defer { buying = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                if await !settle(result, bought: true) { note = String(localized: "Apple n'a pas pu confirmer le paiement.") }
            case .pending: note = String(localized: "Ta contribution attend une approbation. Rien d'autre à faire.")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { note = String(localized: "Le paiement n'a pas abouti. Vérifie ta connexion, puis réessaie.") }
    }

    /// Un nouveau passage dans l'écran repart de zéro.
    func reset() { thanked = false; note = nil }

    @discardableResult
    private func settle(_ result: VerificationResult<Transaction>, bought: Bool) async -> Bool {
        guard case .verified(let transaction) = result else { return false }
        await transaction.finish()
        if Self.monthlyIDs.contains(transaction.productID) {
            // Juste après l'achat, l'état donné par Apple peut encore être l'ancien : l'achat confirmé fait foi.
            if bought { plan = Plan(end: transaction.expirationDate, renews: true) } else { await refreshPlan() }
        }
        guard (Self.ids + Self.monthlyIDs).contains(transaction.productID), transaction.revocationDate == nil else { return true }
        SupportState.shared.thank()
        note = nil
        // Un renouvellement arrive sans que la personne ait rien fait : pas d'écran « Merci ».
        if bought || transaction.id == transaction.originalID { thanked = true }
        return true
    }
}
