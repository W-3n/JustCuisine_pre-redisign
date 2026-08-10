import Foundation
import JustCuisineKit

/// État « coché » de la liste de courses (fonctionnalité additive : cocher un
/// article ne modifie ni le planning ni le calcul des courses, uniquement un
/// repère visuel persistant pour en faire une VRAIE liste de courses).
///
/// Portée par `planID` (== `ShoppingList.generatedForPlanID`) : un changement
/// de plan (nouvelle semaine, régénération) remet les coches à zéro, mais une
/// simple modification d'un repas (`editMeal`) ou un relancement de l'app les
/// conserve. Les ingrédients ajoutés manuellement (`ShoppingExtra`) utilisent
/// la même clé (`ingredientID`), un ingrédient n'apparaissant jamais deux fois
/// dans les ajouts manuels.
struct CheckedShoppingState: Codable, Equatable {
    var planID: UUID?
    var checkedIngredientIDs: Set<UUID>

    static let empty = CheckedShoppingState(planID: nil, checkedIngredientIDs: [])
}

/// Persistance fichier (pas de SwiftData → aucune migration), même schéma que
/// `ManualExtrasStore`.
enum CheckedItemsStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("checked_shopping_items.json")
    }

    static func load() -> CheckedShoppingState {
        guard let data = try? Data(contentsOf: fileURL) else { return .empty }
        return AppJSON.decode(CheckedShoppingState.self, from: data) ?? .empty
    }

    static func save(_ state: CheckedShoppingState) {
        try? AppJSON.encoder.encode(state).write(to: fileURL, options: .atomic)
    }
}
