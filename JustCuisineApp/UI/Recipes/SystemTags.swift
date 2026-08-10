import Foundation

// MARK: - Tags système (virtuels)
//
// Ces tags ne sont PAS stockés sur la recette : ils sont dérivés à la volée de
// son état. Ils se mettent donc à jour tout seuls, sans migration ni nettoyage :
//  • « Non noté » disparaît dès qu'une note est attribuée à la variante active.
//  • « Ajout récent » disparaît passé la fenêtre récente (depuis `addedAt`).
// Ils apparaissent comme des puces dans la barre de tags, aux côtés des tags
// utilisateur, et servent au filtrage exactement comme un tag normal.

enum SystemTag {
    // Recalculés à chaque lancement (jamais persistés — voir commentaire en tête
    // de fichier) : `String(localized:)` peut donc s'appliquer ici sans risque
    // d'incohérence entre une valeur stockée dans une langue et affichée dans une autre.
    static let unrated = String(localized: "Non noté")
    static let recent = String(localized: "Ajout récent")

    /// Fenêtre pendant laquelle une recette est considérée « Ajout récent ».
    static let recentWindow: TimeInterval = 14 * 24 * 60 * 60

    static let all: Set<String> = [unrated, recent]

    static func isSystem(_ tag: String) -> Bool { all.contains(tag) }

    /// SF Symbol associé (pour distinguer visuellement dans la barre de tags).
    static func icon(for tag: String) -> String {
        switch tag {
        case unrated: return "star.slash"
        case recent: return "clock.badge"
        default: return "tag"
        }
    }
}
