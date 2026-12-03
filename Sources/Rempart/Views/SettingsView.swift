import SwiftUI

/// Les préférences. Pour l'instant : l'allure de Nimbus.
struct SettingsSheet: View {
    @AppStorage(MascotStyle.defaultsKey) private var stored = MascotStyle.perle.rawValue
    @AppStorage(SiteIconSource.defaultsKey) private var iconSource = SiteIconSource.google.rawValue
    @State private var preview = MascotMood.calm

    var body: some View {
        SheetFrame(title: "Réglages", height: 640) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Ton nuage").font(.headline)
                HStack(spacing: 14) {
                    ForEach(MascotStyle.allCases) { card($0) }
                }
                Text("Voir ses humeurs").font(.caption).faded().padding(.top, 4)
                FlowLayout(spacing: 8) {
                    ForEach(MascotMood.allCases) { mood in
                        Chip(selected: preview == mood) { preview = mood } label: { Text(mood.label) }
                    }
                }
                Text("Logos des sites").font(.headline).padding(.top, 10)
                Picker("Source des logos", selection: $iconSource) {
                    ForEach(SiteIconSource.allCases) { Text($0.name).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: iconSource) {
                    Task { await SiteIcons.shared.prefetch(RulesStore.shared.sites.map(\.domain)) }
                }
                Text(sourceNote).font(.caption).faded()
                Spacer()
                Text("Le style s'applique à l'app, au Dock, à la barre des menus et aux pages bloquées.")
                    .font(.caption).faded()
            }
            .padding(20)
        }
    }

    private var sourceNote: String {
        switch SiteIconSource(rawValue: iconSource) ?? .google {
        case .off: "Aucune requête : les sites gardent leur initiale."
        case let source: "Chaque logo est demandé une seule fois à \(source.name), puis gardé sur ce Mac. Le service voit le nom du site et ton adresse IP, jamais ton historique."
        }
    }

    private func card(_ style: MascotStyle) -> some View {
        let selected = stored == style.rawValue
        return Button { stored = style.rawValue } label: {
            VStack(spacing: 6) {
                Nimbus(mood: preview, size: 140, style: style)
                HStack(spacing: 5) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    Text(style.name).fontWeight(.semibold)
                }
                Text(style.detail).font(.caption).faded().multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14).padding(.horizontal, 8)
            .background(.white.opacity(selected ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(selected ? 0.9 : 0.18), lineWidth: selected ? 2 : 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Style \(style.name). \(style.detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
