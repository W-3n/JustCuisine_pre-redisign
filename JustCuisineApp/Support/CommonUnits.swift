import JustCuisineKit

/// Unités proposées dans les sélecteurs de quantité (ingrédients, ajouts
/// manuels, ajustements personnels…). Centralisé ici pour éviter que chaque
/// écran maintienne sa propre liste (risque de divergence si une unité est
/// ajoutée d'un côté et oubliée de l'autre).
enum CommonUnits {
    static let all: [JustCuisineKit.Unit] = [
        Units.gram, Units.kilogram, Units.milliliter, Units.liter,
        Units.piece, Units.tablespoon, Units.teaspoon,
    ]
}
