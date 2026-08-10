import Foundation

// MARK: - Référentiel des ingrédients (miroir de domain.py §3)

/// Conditionnement magasin — OPTIONNEL (opt-in A3).
public struct PackagingUnit: Codable, Sendable, Equatable {
    public let packSize: Quantity
    public let pricePerPack: Money?
    public let label: String?

    public init(packSize: Quantity, pricePerPack: Money? = nil, label: String? = nil) {
        self.packSize = packSize
        self.pricePerPack = pricePerPack
        self.label = label
    }
}

public struct Ingredient: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let category: IngredientCategory
    public let defaultUnit: Unit
    /// Beurre, sel… : affiché comme restant mais jamais compté comme « plat de restes ».
    public let isStaple: Bool
    /// `nil` → on affiche la dose brute (A3).
    public let packaging: PackagingUnit?
    /// Conversion masse↔volume si pertinent (farine, crème…).
    public let densityGPerML: Decimal?
    /// Prix approximatif par UNITÉ PAR DÉFAUT (ex. par g, par ml, par pièce).
    /// Permet un budget cohérent quelle que soit l'unité utilisée dans les recettes.
    public let unitPrice: Money?
    public let notes: String?
    /// Icône personnalisée (emoji ou symbole Apple). `nil` → icône dérivée de la
    /// catégorie. Type partagé avec les recettes (`RecipeIcon`).
    public let icon: RecipeIcon?
    /// Photo FACULTATIVE de l'ingrédient : représente la version habituellement
    /// achetée (marque, conditionnement, emballage…). Référencée, jamais embarquée.
    public let photo: MediaRef?
    /// Si `true` et qu'une `photo` existe, celle-ci sert d'icône à l'ingrédient.
    public let usePhotoAsIcon: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        category: IngredientCategory,
        defaultUnit: Unit,
        isStaple: Bool = false,
        packaging: PackagingUnit? = nil,
        densityGPerML: Decimal? = nil,
        unitPrice: Money? = nil,
        notes: String? = nil,
        icon: RecipeIcon? = nil,
        photo: MediaRef? = nil,
        usePhotoAsIcon: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.defaultUnit = defaultUnit
        self.isStaple = isStaple
        self.packaging = packaging
        self.densityGPerML = densityGPerML
        self.unitPrice = unitPrice
        self.notes = notes
        self.icon = icon
        self.photo = photo
        self.usePhotoAsIcon = usePhotoAsIcon
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, category, defaultUnit, isStaple, packaging,
             densityGPerML, unitPrice, notes, icon, photo, usePhotoAsIcon
    }

    /// Décodage tolérant : les champs de personnalisation absents (anciennes
    /// données) prennent leurs valeurs par défaut (aucune icône / photo).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(IngredientCategory.self, forKey: .category)
        defaultUnit = try c.decode(Unit.self, forKey: .defaultUnit)
        isStaple = try c.decodeIfPresent(Bool.self, forKey: .isStaple) ?? false
        packaging = try c.decodeIfPresent(PackagingUnit.self, forKey: .packaging)
        densityGPerML = try c.decodeIfPresent(Decimal.self, forKey: .densityGPerML)
        unitPrice = try c.decodeIfPresent(Money.self, forKey: .unitPrice)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        icon = try c.decodeIfPresent(RecipeIcon.self, forKey: .icon)
        photo = try c.decodeIfPresent(MediaRef.self, forKey: .photo)
        usePhotoAsIcon = try c.decodeIfPresent(Bool.self, forKey: .usePhotoAsIcon) ?? false
    }
}
