import Foundation

// MARK: - Recettes, variantes & contraintes (miroir de domain.py §4)

/// Vidéo RÉFÉRENCÉE (jamais embarquée dans le JSON).
public struct MediaRef: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let relativePath: String
    public let kind: String

    public init(id: UUID = UUID(), relativePath: String, kind: String = "video") {
        self.id = id
        self.relativePath = relativePath
        self.kind = kind
    }
}

/// Icône personnalisée d'une recette : emoji du clavier OU symbole Apple (SF Symbol).
public enum RecipeIcon: Codable, Sendable, Equatable, Hashable {
    case emoji(String)
    case symbol(String)
}

/// Tous les champs optionnels ; `nil` = inconnu = permissif (A7).
public struct RecipeConstraints: Codable, Sendable, Equatable {
    public let requiredEquipment: Set<CookingAppliance>
    public let requiresReheating: Bool?
    public let requiresRefrigeration: Bool?
    public let canBeEatenCold: Bool?
    public let isTransportable: Bool?

    public init(
        requiredEquipment: Set<CookingAppliance> = [],
        requiresReheating: Bool? = nil,
        requiresRefrigeration: Bool? = nil,
        canBeEatenCold: Bool? = nil,
        isTransportable: Bool? = nil
    ) {
        self.requiredEquipment = requiredEquipment
        self.requiresReheating = requiresReheating
        self.requiresRefrigeration = requiresRefrigeration
        self.canBeEatenCold = canBeEatenCold
        self.isTransportable = isTransportable
    }
}

public struct RecipeIngredient: Codable, Sendable, Equatable {
    public let ingredientID: UUID
    public let quantity: Quantity
    public let optional: Bool
    public let note: String?

    public init(ingredientID: UUID, quantity: Quantity, optional: Bool = false, note: String? = nil) {
        self.ingredientID = ingredientID
        self.quantity = quantity
        self.optional = optional
        self.note = note
    }
}

// MARK: - Étapes & pédagogie (« Pourquoi ? »)

/// Explication pédagogique FACULTATIVE d'une étape. Tous les champs sont
/// optionnels : on n'affiche que ce qui est renseigné, rien ne gêne la lecture.
/// La structure est volontairement extensible — ajouter un champ optionnel
/// n'exige aucune refonte ni migration (décodage tolérant).
public struct StepExplanation: Codable, Sendable, Equatable {
    /// Pourquoi cette étape est importante (résumé affiché en tête du « Pourquoi ? »).
    public var importance: String?
    /// Phénomènes culinaires ou chimiques impliqués (réaction de Maillard, gluten…).
    public var science: String?
    /// Signes indiquant que l'étape est correctement réalisée.
    public var successSigns: [String]
    /// Erreurs fréquentes à éviter.
    public var commonMistakes: [String]
    /// Conseils pratiques.
    public var tips: [String]
    /// Variantes possibles de l'étape.
    public var variants: [String]
    /// Substitutions d'ingrédients pertinentes.
    public var substitutions: [String]

    public init(
        importance: String? = nil,
        science: String? = nil,
        successSigns: [String] = [],
        commonMistakes: [String] = [],
        tips: [String] = [],
        variants: [String] = [],
        substitutions: [String] = []
    ) {
        self.importance = importance
        self.science = science
        self.successSigns = successSigns
        self.commonMistakes = commonMistakes
        self.tips = tips
        self.variants = variants
        self.substitutions = substitutions
    }

    /// Décodage tolérant : tout champ absent prend sa valeur par défaut.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        importance = try c.decodeIfPresent(String.self, forKey: .importance)
        science = try c.decodeIfPresent(String.self, forKey: .science)
        successSigns = try c.decodeIfPresent([String].self, forKey: .successSigns) ?? []
        commonMistakes = try c.decodeIfPresent([String].self, forKey: .commonMistakes) ?? []
        tips = try c.decodeIfPresent([String].self, forKey: .tips) ?? []
        variants = try c.decodeIfPresent([String].self, forKey: .variants) ?? []
        substitutions = try c.decodeIfPresent([String].self, forKey: .substitutions) ?? []
    }

    /// Vrai s'il y a au moins une information à montrer.
    public var isEmpty: Bool {
        (importance?.isEmpty ?? true) && (science?.isEmpty ?? true)
            && successSigns.isEmpty && commonMistakes.isEmpty && tips.isEmpty
            && variants.isEmpty && substitutions.isEmpty
    }
}

/// Étape d'une recette : une instruction, une durée éventuelle, et une
/// explication pédagogique facultative. Rétro-compatible : décode aussi bien
/// une simple chaîne (« ancien » format) qu'un objet complet, et s'écrit à
/// partir d'un littéral de chaîne (`"Découper l'oignon"`).
public struct RecipeStep: Codable, Sendable, Equatable {
    public var instruction: String
    public var duration: TimeSpan?
    public var explanation: StepExplanation?

    public init(instruction: String, duration: TimeSpan? = nil, explanation: StepExplanation? = nil) {
        self.instruction = instruction
        self.duration = duration
        self.explanation = explanation
    }

    private enum CodingKeys: String, CodingKey { case instruction, duration, explanation }

    public init(from decoder: Decoder) throws {
        // Ancien format : une étape était une simple chaîne.
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            instruction = text
            duration = nil
            explanation = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        instruction = try c.decodeIfPresent(String.self, forKey: .instruction) ?? ""
        duration = try c.decodeIfPresent(TimeSpan.self, forKey: .duration)
        explanation = try c.decodeIfPresent(StepExplanation.self, forKey: .explanation)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(instruction, forKey: .instruction)
        try c.encodeIfPresent(duration, forKey: .duration)
        try c.encodeIfPresent(explanation, forKey: .explanation)
    }

    /// Y a-t-il une explication « Pourquoi ? » à proposer ?
    public var hasExplanation: Bool { !(explanation?.isEmpty ?? true) }
}

extension RecipeStep: ExpressibleByStringLiteral {
    /// Permet d'écrire `steps: ["Étape 1", "Étape 2"]` comme avant.
    public init(stringLiteral value: String) { self.init(instruction: value) }
}

public struct RecipeVariant: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let label: String
    public let ingredients: [RecipeIngredient]
    public let servingsBase: Int
    public let activePrepTime: TimeSpan
    public let activePrepTimeOverride: TimeSpan?
    public let totalTime: TimeSpan
    public let shelfLifeDays: Int?
    public let rating: Int?
    public let constraints: RecipeConstraints
    public let steps: [RecipeStep]
    public let video: MediaRef?
    /// Lien vidéo externe (YouTube, Instagram…), par version.
    public let videoURL: URL?
    /// Photo locale de la recette (référencée), par version.
    public let imageRef: MediaRef?
    public let notes: String?

    public init(
        id: UUID = UUID(),
        label: String,
        ingredients: [RecipeIngredient],
        servingsBase: Int = 1,
        activePrepTime: TimeSpan,
        activePrepTimeOverride: TimeSpan? = nil,
        totalTime: TimeSpan,
        shelfLifeDays: Int? = nil,
        rating: Int? = nil,
        constraints: RecipeConstraints = RecipeConstraints(),
        steps: [RecipeStep] = [],
        video: MediaRef? = nil,
        videoURL: URL? = nil,
        imageRef: MediaRef? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.label = label
        self.ingredients = ingredients
        self.servingsBase = servingsBase
        self.activePrepTime = activePrepTime
        self.activePrepTimeOverride = activePrepTimeOverride
        self.totalTime = totalTime
        self.shelfLifeDays = shelfLifeDays
        self.rating = rating
        self.constraints = constraints
        self.steps = steps
        self.video = video
        self.videoURL = videoURL
        self.imageRef = imageRef
        self.notes = notes
    }

    /// Temps actif effectif : override si présent, sinon valeur native.
    public var effectiveActivePrep: TimeSpan { activePrepTimeOverride ?? activePrepTime }
}

public struct Recipe: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let name: String
    public let variants: [RecipeVariant]
    public let defaultVariantID: UUID
    public let isFavorite: Bool
    public let isArchived: Bool
    public let tags: Set<String>
    /// Icône personnalisée (emoji ou SF Symbol), au niveau de la recette.
    public let icon: RecipeIcon?
    /// Recette fournie par JustCuisine (« recette de base »), par opposition à
    /// une recette créée par l'utilisateur. Permet de les afficher, masquer ou
    /// supprimer en bloc sans toucher aux recettes personnelles.
    public let isBuiltIn: Bool
    /// Date d'ajout à la bibliothèque (création ou import). `nil` pour les
    /// recettes de base initiales. Sert au tag système virtuel « Ajout récent ».
    public let addedAt: Date?

    public init(
        id: UUID = UUID(),
        name: String,
        variants: [RecipeVariant],
        defaultVariantID: UUID,
        isFavorite: Bool = false,
        isArchived: Bool = false,
        tags: Set<String> = [],
        icon: RecipeIcon? = nil,
        isBuiltIn: Bool = false,
        addedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.variants = variants
        self.defaultVariantID = defaultVariantID
        self.isFavorite = isFavorite
        self.isArchived = isArchived
        self.tags = tags
        self.icon = icon
        self.isBuiltIn = isBuiltIn
        self.addedAt = addedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, variants, defaultVariantID, isFavorite, isArchived, tags, icon, isBuiltIn, addedAt
    }

    /// Décodage tolérant : `isBuiltIn` / `addedAt` absents (anciennes données)
    /// prennent leurs valeurs par défaut (`false` / `nil`).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        variants = try c.decode([RecipeVariant].self, forKey: .variants)
        defaultVariantID = try c.decode(UUID.self, forKey: .defaultVariantID)
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        tags = try c.decodeIfPresent(Set<String>.self, forKey: .tags) ?? []
        icon = try c.decodeIfPresent(RecipeIcon.self, forKey: .icon)
        isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt)
    }

    /// Variante active : celle par défaut, sinon la mieux notée (A6/A8).
    public var activeVariant: RecipeVariant {
        if let match = variants.first(where: { $0.id == defaultVariantID }) {
            return match
        }
        return variants.max(by: { ($0.rating ?? 0) < ($1.rating ?? 0) }) ?? variants[0]
    }
}
