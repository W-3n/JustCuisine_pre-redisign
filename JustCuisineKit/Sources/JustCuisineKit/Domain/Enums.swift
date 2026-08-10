import Foundation

// MARK: - Énumérations métier (miroir de domain.py §2)

public enum MealType: String, Codable, Sendable, CaseIterable {
    case breakfast, lunch, dinner

    public var order: Int {
        switch self {
        case .breakfast: return 0
        case .lunch: return 1
        case .dinner: return 2
        }
    }

    public var displayName: String {
        switch self {
        case .breakfast: return String(localized: "Matin")
        case .lunch: return String(localized: "Midi")
        case .dinner: return String(localized: "Soir")
        }
    }
}

public enum Weekday: Int, Codable, Sendable, CaseIterable {
    case mon = 0, tue, wed, thu, fri, sat, sun

    public var displayName: String {
        switch self {
        case .mon: return String(localized: "Lundi")
        case .tue: return String(localized: "Mardi")
        case .wed: return String(localized: "Mercredi")
        case .thu: return String(localized: "Jeudi")
        case .fri: return String(localized: "Vendredi")
        case .sat: return String(localized: "Samedi")
        case .sun: return String(localized: "Dimanche")
        }
    }
}

public enum Location: String, Codable, Sendable, CaseIterable {
    case home, away

    public var displayName: String { self == .home ? String(localized: "Maison") : String(localized: "Extérieur") }
}

public enum CookingAppliance: String, Codable, Sendable, CaseIterable {
    case oven, stovetop, microwave, airfryer, none

    public var displayName: String {
        switch self {
        case .oven: return String(localized: "Four")
        case .stovetop: return String(localized: "Plaques")
        case .microwave: return String(localized: "Micro-ondes")
        case .airfryer: return String(localized: "Airfryer")
        case .none: return String(localized: "Aucun")
        }
    }
}

/// COMBIEN DE TEMPS le repas emporté reste hors du frigo, entre le moment où il
/// quitte le réfrigérateur de la maison et celui où il est mangé.
///
/// C'est bien une DURÉE que l'on décrit ici, pas un contenant : boîte en verre,
/// boîte plastique ou sac isotherme, l'app n'en sait rien et n'en a pas besoin.
/// Le vocabulaire évite donc soigneusement de supposer un équipement que
/// l'utilisateur n'a pas forcément (glacière, pain de glace…).
///
/// Trois situations, et non deux : le cas le plus courant n'est ni « frigo sur
/// place » ni « toute la journée dehors », mais « je sors le plat du frigo en
/// partant, je le mange le midi ». Avec un simple interrupteur oui/non, ce cas
/// obligeait à mentir : dire « pas de frigo » écartait tous les plats à
/// conserver au frais, alors qu'ils tiennent une demi-journée ; dire « frigo »
/// laissait passer des plats qui, eux, ne tiendraient pas du matin au soir.
///
/// `case` volontairement ordonnés du plus au moins protecteur — c'est l'ordre
/// d'affichage dans les réglages.
public enum StorageOption: String, Codable, Sendable, CaseIterable {
    /// Un vrai réfrigérateur sur le lieu de repas (bureau, cantine…) : le plat
    /// n'attend quasiment jamais hors du froid.
    case fridge
    /// Pas de frigo sur place : le plat sort du réfrigérateur au départ et est
    /// mangé dans la demi-journée (4 à 6 h), dans une boîte ordinaire. Cas
    /// typique : sorti à 8 h, mangé à 12 h 30.
    case shortTrip
    /// Pas de frigo, et le plat reste à température ambiante toute la journée.
    case noFridge

    /// Libellé COURT : doit tenir dans un sélecteur segmenté. Décrit la durée,
    /// jamais le contenant. Le sens complet est porté par `explanation`,
    /// affichée juste en dessous.
    public var displayName: String {
        switch self {
        case .fridge: return String(localized: "Frigo sur place")
        case .shortTrip: return String(localized: "Une demi-journée")
        case .noFridge: return String(localized: "Toute la journée")
        }
    }

    /// Explication affichée sous l'option choisie.
    public var explanation: String {
        switch self {
        case .fridge:
            return String(localized: "Vous rangez le plat au frais en arrivant : aucune recette n'est écartée pour cette raison.")
        case .shortTrip:
            return String(localized: "Le plat sort du frigo le matin et se mange le midi, 4 à 6 h plus tard, dans une boîte ordinaire — pas besoin de glacière. Les plats à conserver au frais restent proposés.")
        case .noFridge:
            return String(localized: "Le plat reste à température ambiante du matin au soir : les recettes marquées « doit rester au frais » ne sont pas proposées pour les repas à l'extérieur.")
        }
    }

    /// Formulation destinée aux prompts LLM et aux réponses lues par Siri (pas
    /// d'abréviation, pas d'ellipse : ces textes doivent se comprendre seuls).
    public var promptDescription: String {
        switch self {
        case .fridge:
            return String(localized: "réfrigérateur disponible sur place")
        case .shortTrip:
            return String(localized: "pas de réfrigérateur sur place : le plat sort du frigo le matin et est mangé le midi, 4 à 6 h plus tard, dans une boîte ordinaire")
        case .noFridge:
            return String(localized: "aucun froid : le plat reste à température ambiante toute la journée")
        }
    }

    /// Une recette marquée « doit rester au frais » peut-elle être proposée pour
    /// un repas pris à l'extérieur dans cette configuration ? Seul le cas « toute
    /// la journée » l'exclut : une demi-journée hors du froid reste tenable pour
    /// un plat cuisiné (voir la nuance sanitaire dans le tutoriel Équipement).
    public var allowsRefrigeratedDishes: Bool { self != .noFridge }
}

/// Moyens de réchauffage disponibles sur le lieu de repas (multi-sélection ;
/// un ensemble VIDE = aucun réchauffage = repas froid obligatoire).
public enum ReheatOption: String, Codable, Sendable, CaseIterable {
    case microwave, oven

    public var displayName: String {
        switch self {
        case .microwave: return String(localized: "Micro-ondes")
        case .oven: return String(localized: "Four")
        }
    }
}

public enum IngredientCategory: String, Codable, Sendable, CaseIterable {
    case produce, meatFish, dairy, grocery, spiceCondiment, frozen, bakery, other

    public var displayName: String {
        switch self {
        case .produce: return String(localized: "Fruits & légumes")
        case .meatFish: return String(localized: "Viande & poisson")
        case .dairy: return String(localized: "Crèmerie")
        case .grocery: return String(localized: "Épicerie")
        case .spiceCondiment: return String(localized: "Épices & condiments")
        case .frozen: return String(localized: "Surgelés")
        case .bakery: return String(localized: "Boulangerie")
        case .other: return String(localized: "Autre")
        }
    }
}

public enum Granularity: String, Codable, Sendable, CaseIterable {
    case perMeal, perDay

    public var displayName: String { self == .perMeal ? String(localized: "Un plat par repas") : String(localized: "Un plat par jour") }
}
