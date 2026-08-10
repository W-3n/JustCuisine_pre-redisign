import Foundation
import JustCuisineKit

/// Article ajouté manuellement à la liste de courses (ex. le manquant d'une
/// recette « cuisiner mon frigo »), indépendant du planning généré.
struct ShoppingExtra: Codable, Equatable, Identifiable {
    let id: UUID
    let ingredientID: UUID
    var quantity: Quantity

    init(id: UUID = UUID(), ingredientID: UUID, quantity: Quantity) {
        self.id = id
        self.ingredientID = ingredientID
        self.quantity = quantity
    }
}

/// Persistance fichier des extras (pas de SwiftData → aucune migration).
enum ManualExtrasStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JustCuisine", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("manual_extras.json")
    }

    static func load() -> [ShoppingExtra] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return AppJSON.decode([ShoppingExtra].self, from: data) ?? []
    }

    static func save(_ extras: [ShoppingExtra]) {
        try? AppJSON.encoder.encode(extras).write(to: fileURL, options: .atomic)
    }
}
