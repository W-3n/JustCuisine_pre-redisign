import SwiftUI

/// Pop-up de nouveautés à la mise à jour (succinct, fermeture immédiate possible).
struct WhatsNewView: View {
    let version: String
    var onClose: () -> Void
    @Environment(\.dismiss) private var dismiss

    private let items: [(String, String)] = [
        ("bag", String(localized: "Repas emporté : on décrit désormais le temps passé hors du frigo — frigo sur place, une demi-journée, ou toute la journée")),
        ("snowflake", String(localized: "Une recette peut enfin être marquée « doit rester au frais » (Recettes ▸ Modifier)")),
        ("calendar.badge.clock", String(localized: "En fin de semaine, l'onglet Semaine propose de générer le menu suivant en reportant votre inventaire")),
        ("square.and.arrow.up", String(localized: "Partage plus rapide : préparation en arrière-plan avec indicateur, plus de blocage au premier envoi")),
        ("tray.and.arrow.down", String(localized: "Réception de recettes fiabilisée : l'écran de sélection et le bilan d'import s'affichent à tous les coups")),
    ]

    var body: some View {
        VStack(spacing: 20) {
            Text("Nouveautés").font(.largeTitle).bold()
            Text(String(format: String(localized: "Version %@"), version)).font(.subheadline).foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 14) {
                        Image(systemName: item.0).font(.title2).foregroundStyle(Theme.accent).frame(width: 34)
                        Text(item.1)
                    }
                }
            }
            .padding(.vertical, 8)

            Spacer()

            Button("Continuer") { onClose(); dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(28)
    }
}
