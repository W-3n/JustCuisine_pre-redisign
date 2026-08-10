import Foundation
import JustCuisineKit

/// Un événement d'ajustement manuel du stock d'un ingrédient, EN PLUS de ce
/// que calculent les courses de la semaine (planning/recettes) — pour un
/// écart ponctuel non planifié. Ex. : « j'ai acheté 40 g de plus » (positif),
/// « j'ai mangé 60 g de plus que prévu » (négatif).
///
/// PLUSIEURS événements peuvent s'accumuler dans la même semaine pour le même
/// ingrédient (achat surprise, puis grignotage, puis nouvel achat…) : la
/// quantité effective est la SOMME de tous les événements de la semaine (voir
/// `AppEnvironment.personalAdjustment(for:)`), jamais un remplacement.
///
/// Indépendant des courses : ce n'est PAS un ajout à la liste de courses (pas
/// d'impact sur le budget ni sur ce qu'il faut acheter), uniquement une
/// correction du stock affiché. Toute la liste est remise à zéro à chaque
/// nouveau plan (nouvelle semaine) — cf.
/// `AppEnvironment.reconcileWeeklyUIState()` — car elle représente des écarts
/// PROPRES À LA SEMAINE EN COURS.
struct PersonalAdjustmentEvent: Codable, Equatable, Identifiable {
    let id: UUID
    let ingredientID: UUID
    var quantity: Quantity
    var note: String?
    var date: Date

    init(id: UUID = UUID(), ingredientID: UUID, quantity: Quantity, note: String? = nil, date: Date = Date()) {
        self.id = id
        self.ingredientID = ingredientID
        self.quantity = quantity
        self.note = note
        self.date = date
    }
}

/// Persistance fichier (pas de SwiftData → aucune migration), même schéma que
/// `ManualExtrasStore` / `CheckedItemsStore`.
enum PersonalAdjustmentsStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("personal_adjustments.json")
    }

    static func load() -> [PersonalAdjustmentEvent] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return AppJSON.decode([PersonalAdjustmentEvent].self, from: data) ?? []
    }

    static func save(_ items: [PersonalAdjustmentEvent]) {
        try? AppJSON.encoder.encode(items).write(to: fileURL, options: .atomic)
    }
}
