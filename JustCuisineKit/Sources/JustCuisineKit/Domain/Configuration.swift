import Foundation

// MARK: - Configuration & préférences (miroir de domain.py §5)

/// Profil d'équipement (3 axes du CdC). Le réchauffage est multi-sélection :
/// un ensemble vide = aucun réchauffage (repas froid obligatoire à l'extérieur).
public struct EquipmentProfile: Codable, Sendable, Equatable {
    public let homeCooking: Set<CookingAppliance>
    public let awayStorage: StorageOption
    public let awayReheat: Set<ReheatOption>

    public init(homeCooking: Set<CookingAppliance>, awayStorage: StorageOption, awayReheat: Set<ReheatOption>) {
        self.homeCooking = homeCooking
        self.awayStorage = awayStorage
        self.awayReheat = awayReheat
    }

    enum CodingKeys: String, CodingKey { case homeCooking, awayStorage, awayReheat }

    /// Décodage tolérant : `awayReheat` peut venir d'un ancien enregistrement au
    /// format valeur unique ("none"/"microwave"/"oven") ou du nouveau tableau.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        homeCooking = try c.decodeIfPresent(Set<CookingAppliance>.self, forKey: .homeCooking) ?? []
        // `try?` et non `try` : une valeur inconnue (sauvegarde produite par une
        // version plus récente de l'app) ne doit pas faire échouer TOUT le
        // décodage du profil — ce qui reviendrait à perdre silencieusement les
        // réglages d'équipement. On retombe sur la valeur la plus permissive.
        awayStorage = (try? c.decodeIfPresent(StorageOption.self, forKey: .awayStorage)) ?? .fridge
        if let set = try? c.decode(Set<ReheatOption>.self, forKey: .awayReheat) {
            awayReheat = set
        } else if let single = try? c.decode(String.self, forKey: .awayReheat) {
            switch single {
            case "microwave": awayReheat = [.microwave]
            case "oven": awayReheat = [.oven]
            default: awayReheat = []                 // "none" ou inconnu -> aucun
            }
        } else {
            awayReheat = [.microwave]
        }
    }
}

/// Clé stable d'un créneau dans la semaine, indépendante des dates réelles.
public struct SlotKey: Codable, Sendable, Equatable, Hashable {
    public let dayOffset: Int
    public let meal: MealType

    public init(dayOffset: Int, meal: MealType) {
        self.dayOffset = dayOffset
        self.meal = meal
    }
}

/// Un créneau de repas potentiel.
public struct SlotTemplate: Codable, Sendable, Equatable {
    public let key: SlotKey
    public let isActive: Bool
    public let location: Location
    public let personsOverride: Int?

    public init(key: SlotKey, isActive: Bool = true, location: Location = .home, personsOverride: Int? = nil) {
        self.key = key
        self.isActive = isActive
        self.location = location
        self.personsOverride = personsOverride
    }
}

/// Un moment de préparation (batch cooking) alimentant plusieurs repas.
public struct PrepTemplate: Codable, Sendable, Equatable {
    public let dayOffset: Int
    public let covers: [SlotKey]
    public let label: String?

    public init(dayOffset: Int, covers: [SlotKey], label: String? = nil) {
        self.dayOffset = dayOffset
        self.covers = covers
        self.label = label
    }
}

public struct WeeklyTemplate: Codable, Sendable, Equatable {
    public let shoppingDay: Weekday
    public let granularity: Granularity
    public let slots: [SlotTemplate]
    public let prepMoments: [PrepTemplate]
    public let leftoverSlot: SlotKey?

    public init(
        shoppingDay: Weekday,
        granularity: Granularity,
        slots: [SlotTemplate],
        prepMoments: [PrepTemplate],
        leftoverSlot: SlotKey? = nil
    ) {
        self.shoppingDay = shoppingDay
        self.granularity = granularity
        self.slots = slots
        self.prepMoments = prepMoments
        self.leftoverSlot = leftoverSlot
    }
}

/// Arbitrage multi-objectifs (défauts fournis, configurables A9).
public struct GenerationWeights: Codable, Sendable, Equatable {
    public var chaining: Decimal
    public var diversity: Decimal
    public var rating: Decimal
    public var waste: Decimal
    public var budget: Decimal

    public init(
        chaining: Decimal = 1,
        diversity: Decimal = 1,
        rating: Decimal = Decimal(string: "0.5")!,
        waste: Decimal = 1,
        budget: Decimal = 0
    ) {
        self.chaining = chaining
        self.diversity = diversity
        self.rating = rating
        self.waste = waste
        self.budget = budget
    }
}

/// Traitement du petit-déjeuner (distinct des repas midi/soir).
public enum BreakfastMode: String, Codable, Sendable, CaseIterable {
    case none, fixed, rotation

    public var displayName: String {
        switch self {
        case .none: return String(localized: "Aucun petit-déjeuner")
        case .fixed: return String(localized: "Le même chaque jour")
        case .rotation: return String(localized: "Sélection automatique")
        }
    }
}

/// Configuration du petit-déjeuner. Les petits-déjeuners sont des recettes du
/// référentiel, référencées par id (aucune duplication).
public struct BreakfastConfig: Codable, Sendable, Equatable {
    public var mode: BreakfastMode
    public var fixedRecipeID: UUID?
    public var rotationRecipeIDs: [UUID]

    public init(mode: BreakfastMode = .none, fixedRecipeID: UUID? = nil, rotationRecipeIDs: [UUID] = []) {
        self.mode = mode
        self.fixedRecipeID = fixedRecipeID
        self.rotationRecipeIDs = rotationRecipeIDs
    }
}

public struct UserPreferences: Codable, Sendable, Equatable {
    public var defaultPersons: Int
    public var granularity: Granularity
    public var antiRedundancy: Bool
    public var weights: GenerationWeights
    public var defaultShelfLifeDays: Int
    public var dayPersonsOverride: [Int: Int]
    public var budgetEnabled: Bool
    public var packagingEnabled: Bool
    public var budgetLimit: Money?
    public var currency: String
    /// `true` = tirage pondéré ; `false` = argmax déterministe.
    public var variety: Bool
    /// Personnalisation du petit-déjeuner.
    public var breakfast: BreakfastConfig
    /// Tag identifiant les recettes réservées au petit-déjeuner.
    public var breakfastTag: String
    /// Seuil de couverture (0…1) pour suggérer une recette depuis l'inventaire.
    public var leftoverMatchThreshold: Double
    /// Filtre appliqué à la sélection des recettes candidates lors de la
    /// génération du menu de la semaine (tags inclus/exclus, note minimale,
    /// temps, origine…). SOURCE UNIQUE DE VÉRITÉ pour toute exclusion de
    /// recettes à la génération — y compris l'exclusion du petit-déjeuner
    /// (voir `allowBreakfastRecipesAnywhere` ci-dessous), afin qu'il n'existe
    /// jamais deux mécanismes indépendants pouvant se contredire. Vide par
    /// défaut = permissif.
    public var menuFilter: RecipeFilterSet

    public init(
        defaultPersons: Int = 1,
        granularity: Granularity = .perMeal,
        antiRedundancy: Bool = true,
        weights: GenerationWeights = GenerationWeights(),
        defaultShelfLifeDays: Int = 3,
        dayPersonsOverride: [Int: Int] = [:],
        budgetEnabled: Bool = false,
        packagingEnabled: Bool = false,
        budgetLimit: Money? = nil,
        currency: String = "EUR",
        variety: Bool = true,
        breakfast: BreakfastConfig = BreakfastConfig(),
        breakfastTag: String = AppLanguage.isFrench ? "petit-déj" : "breakfast",
        leftoverMatchThreshold: Double = 0.5,
        menuFilter: RecipeFilterSet = RecipeFilterSet()
    ) {
        self.defaultPersons = defaultPersons
        self.granularity = granularity
        self.antiRedundancy = antiRedundancy
        self.weights = weights
        self.defaultShelfLifeDays = defaultShelfLifeDays
        self.dayPersonsOverride = dayPersonsOverride
        self.budgetEnabled = budgetEnabled
        self.packagingEnabled = packagingEnabled
        self.budgetLimit = budgetLimit
        self.currency = currency
        self.variety = variety
        self.breakfast = breakfast
        self.breakfastTag = breakfastTag
        self.leftoverMatchThreshold = leftoverMatchThreshold
        self.menuFilter = menuFilter
    }

    enum CodingKeys: String, CodingKey {
        case defaultPersons, granularity, antiRedundancy, weights, defaultShelfLifeDays,
             dayPersonsOverride, budgetEnabled, packagingEnabled,
             budgetLimit, currency, variety, breakfast,
             breakfastTag, leftoverMatchThreshold, menuFilter
    }

    /// Clé isolée (hors `CodingKeys` principal, pour ne pas perturber la
    /// synthèse d'`encode(to:)`) servant UNIQUEMENT à lire l'ancien champ lors
    /// de la migration d'une sauvegarde antérieure au filtre unifié. Jamais
    /// réécrite : une fois migré, `menuFilter` est la seule source de vérité.
    private enum LegacyCodingKeys: String, CodingKey {
        case allowBreakfastRecipesAnywhere
    }

    /// Décodage tolérant : un champ absent (ancienne sauvegarde) prend sa valeur par défaut.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = UserPreferences()
        defaultPersons = try c.decodeIfPresent(Int.self, forKey: .defaultPersons) ?? d.defaultPersons
        granularity = try c.decodeIfPresent(Granularity.self, forKey: .granularity) ?? d.granularity
        antiRedundancy = try c.decodeIfPresent(Bool.self, forKey: .antiRedundancy) ?? d.antiRedundancy
        weights = try c.decodeIfPresent(GenerationWeights.self, forKey: .weights) ?? d.weights
        defaultShelfLifeDays = try c.decodeIfPresent(Int.self, forKey: .defaultShelfLifeDays) ?? d.defaultShelfLifeDays
        dayPersonsOverride = try c.decodeIfPresent([Int: Int].self, forKey: .dayPersonsOverride) ?? d.dayPersonsOverride
        budgetEnabled = try c.decodeIfPresent(Bool.self, forKey: .budgetEnabled) ?? d.budgetEnabled
        packagingEnabled = try c.decodeIfPresent(Bool.self, forKey: .packagingEnabled) ?? d.packagingEnabled
        budgetLimit = try c.decodeIfPresent(Money.self, forKey: .budgetLimit) ?? d.budgetLimit
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? d.currency
        variety = try c.decodeIfPresent(Bool.self, forKey: .variety) ?? d.variety
        breakfast = try c.decodeIfPresent(BreakfastConfig.self, forKey: .breakfast) ?? d.breakfast
        breakfastTag = try c.decodeIfPresent(String.self, forKey: .breakfastTag) ?? d.breakfastTag
        leftoverMatchThreshold = try c.decodeIfPresent(Double.self, forKey: .leftoverMatchThreshold) ?? d.leftoverMatchThreshold
        if let existing = try c.decodeIfPresent(RecipeFilterSet.self, forKey: .menuFilter) {
            menuFilter = existing
        } else {
            // Migration depuis une sauvegarde antérieure au filtre unifié :
            // on reproduit fidèlement l'ancien comportement
            // (breakfastTag / allowBreakfastRecipesAnywhere) en l'exprimant
            // directement comme exclusion de tag dans le nouveau filtre —
            // pour ne plus jamais avoir deux réglages qui se contredisent.
            var migrated = RecipeFilterSet()
            let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
            let allowedAnywhere = try legacy.decodeIfPresent(Bool.self, forKey: .allowBreakfastRecipesAnywhere) ?? false
            if !allowedAnywhere {
                migrated.excludeTags.insert(breakfastTag)
            }
            menuFilter = migrated
        }
    }

    /// Autoriser les recettes de petit-déjeuner aussi aux repas midi/soir
    /// (ex. céréales au dîner). CALCULÉ à partir de `menuFilter` (source
    /// unique de vérité) : équivaut à « le tag petit-déj n'est pas dans les
    /// tags exclus du filtre du menu ». Modifier ce réglage (depuis l'écran
    /// Petit-déjeuner) et modifier l'exclusion du tag petit-déj (depuis
    /// l'écran Filtre du menu) sont donc rigoureusement la MÊME action : les
    /// deux écrans restent toujours d'accord entre eux, par construction.
    public var allowBreakfastRecipesAnywhere: Bool {
        get {
            !menuFilter.excludeTags.contains { $0.caseInsensitiveCompare(breakfastTag) == .orderedSame }
        }
        set {
            menuFilter.excludeTags = menuFilter.excludeTags.filter {
                $0.caseInsensitiveCompare(breakfastTag) != .orderedSame
            }
            if !newValue {
                menuFilter.excludeTags.insert(breakfastTag)
            }
        }
    }
}
