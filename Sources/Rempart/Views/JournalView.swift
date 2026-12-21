import SwiftUI

/// L'historique : pauses accordées, puis demandes restées sans pause.
struct HistorySheet: View {
    @EnvironmentObject var store: RulesStore
    @State private var day: Date?
    @State private var picking = false

    private var groups: [(day: Date, entries: [JournalEntry])] {
        let cal = Calendar.current
        let entries = store.journal.filter { e in day.map { cal.isDate(e.date, inSameDayAs: $0) } ?? true }
        return Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }
            .map { (day: $0.key, entries: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private var unanswered: [ApprovalRequest] {
        store.requests.filter { r in
            r.status != .pending && r.status != .approved
                && (day.map { Calendar.current.isDate(r.created, inSameDayAs: $0) } ?? true)
        }
    }

    var body: some View {
        SheetFrame(title: String(localized: "Historique"), height: 560) {
            VStack(spacing: 0) {
                HStack {
                    Button { picking.toggle() } label: {
                        Label(day.map(Fmt.day) ?? String(localized: "Toutes les dates"), systemImage: "calendar")
                    }
                    .buttonStyle(GlassPill(small: true))
                    .popover(isPresented: $picking, arrowEdge: .bottom) { datePicker }
                    Spacer()
                    if store.requests.contains(where: { $0.status != .pending }) {
                        Button("Effacer les demandes terminées") { store.deleteFinishedRequests() }
                            .buttonStyle(GlassPill(small: true))
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if groups.isEmpty {
                            Text(day == nil ? "Aucune pause pour l'instant. Moins il y en a, mieux tu tiens."
                                 : "Aucune pause accordée à cette date.")
                                .faded().glassCard(radius: 14)
                        }
                        ForEach(groups, id: \.day) { g in
                            HStack {
                                Text(Fmt.day(g.day))
                                Spacer()
                                Text(ApprovalService.format(g.entries.map(\.minutes).reduce(0, +)))
                            }
                            .font(.caption).faded().padding(.top, 6)
                            ForEach(g.entries) { row($0) }
                        }
                        if !unanswered.isEmpty {
                            Text("Demandes sans pause").font(.caption).faded().padding(.top, 10)
                            ForEach(unanswered) { requestRow($0).transition(Motion.row) }
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
                    .motion(Motion.move, value: store.requests.map(\.id))
                }
                .softEdges()
            }
        }
    }

    private var datePicker: some View {
        VStack {
            DatePicker("Date", selection: Binding(get: { day ?? Date() }, set: { day = $0 }),
                       in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.locale, Fmt.locale)
            Button("Tout afficher") { day = nil; picking = false }
        }
        .padding()
    }

    private func row(_ e: JournalEntry) -> some View {
        let a = Approval(reason: e.reason)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(e.itemNames.joined(separator: ", ")).fontWeight(.medium)
                Spacer()
                Text(ApprovalService.format(e.minutes)).monospacedDigit()
            }
            Text("« \(a.message) »").faded().fixedSize(horizontal: false, vertical: true)
            Text([Fmt.time(e.date), a.by].compactMap { $0 }.joined(separator: " · "))
                .font(.caption).faded()
        }
        .glassCard(radius: 14)
        .accessibilityElement(children: .combine)
    }

    private func requestRow(_ r: ApprovalRequest) -> some View {
        let state = switch r.status {
        case .denied: String(localized: "Refusée")
        case .expired: String(localized: "Expirée")
        default: String(localized: "Annulée")
        }
        return ListRow(title: r.items.map(store.name(for:)).joined(separator: ", "),
                       subtitle: "\(state) · \(r.contactName) · \(Fmt.day(r.created).lowercased()), \(Fmt.time(r.created))") {
            Image(systemName: r.status == .denied ? "xmark.circle.fill" : "minus.circle").frame(width: 22)
        } trailing: {
            Button { store.deleteRequest(r.id) } label: {
                Image(systemName: "trash").frame(width: 26, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(HoverStyle(radius: 7)).faded()
            .accessibilityLabel("Supprimer")
        }
        .glassCard(radius: 14)
    }
}
