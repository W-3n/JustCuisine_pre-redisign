import Foundation

// MARK: - Filtre de recherche/sélection de recettes (tags, note, temps…)
//
// Modèle UNIQUE, partagé par trois usages :
//  1. Recherche avancée dans l'onglet Recettes (filtre ponctuel, non persisté).
//  2. Filtre du menu de la semaine (persisté dans `UserPreferences.menuFilter`,
//     appliqué par le moteur lors de la génération — même mécanisme que
//     l'exclusion du petit-déjeuner, mais généralisé).
//  3. Remplacement d'un repas (même filtre ponctuel que 1, dans la feuille
//     d'édition d'un créneau).
//
// Reste PUR (Foundation seulement) : peut être évalué aussi bien par le moteur
// (génération de la semaine) que par l'UI (recherche), sans duplication de la
// logique de correspondance.

/// Mode de combinaison des tags à inclure.
public enum TagMatchMode: String, Codable, Sendable, CaseIterable {
    /// Au moins un des tags sélectionnés (OU).
    case any
    /// Tous les tags sélectionnés (ET).
    case all
}

/// Restreint la sélection selon l'origine de la recette.
public enum RecipeOrigin: String, Codable, Sendable, CaseIterable {
    case any
    /// Uniquement les recettes de base (fournies par JustCuisine).
    case builtInOnly
    /// Uniquement les recettes personnelles (créées par l'utilisateur).
    case customOnly
}

/// Un ensemble de critères de filtrage combinables (tags, note, temps,
/// origine, contraintes de conservation, favoris). Tous les champs sont
/// optionnels / permissifs par défaut : un `RecipeFilterSet()` vide ne filtre
/// rien (A7, même logique de permissivité que `RecipeConstraints`).
public struct RecipeFilterSet: Codable, Sendable, Equatable {
    /// Tags requis (combinés selon `tagMatchMode`). Vide = aucune contrainte.
    public var includeTags: Set<String>
    public var tagMatchMode: TagMatchMode
    /// Tags interdits : la recette est exclue dès qu'elle porte l'un d'eux.
    public var excludeTags: Set<String>
    /// Note minimale (1…5) de la variante active. `nil` = aucune contrainte.
    public var minRating: Int?
    /// Temps de préparation ACTIF maximum, en minutes. `nil` = aucune contrainte.
    public var maxActiveMinutes: Int?
    /// Temps TOTAL maximum (actif + attente/cuisson passive), en minutes.
    public var maxTotalMinutes: Int?
    /// Restreint selon l'origine (base JustCuisine / personnelle).
    public var origin: RecipeOrigin
    /// Ne garder que les recettes pouvant être mangées froides (sans réchauffage).
    public var requireCanBeEatenCold: Bool
    /// Exclure les recettes qui NÉCESSITENT une conservation au réfrigérateur
    /// (ex. « peuvent se manger sans avoir été conservées au frigo »).
    public var excludeRequiresRefrigeration: Bool
    /// Ne garder que les favoris.
    public var favoritesOnly: Bool

    public init(
        includeTags: Set<String> = [],
        tagMatchMode: TagMatchMode = .any,
        excludeTags: Set<String> = [],
        minRating: Int? = nil,
        maxActiveMinutes: Int? = nil,
        maxTotalMinutes: Int? = nil,
        origin: RecipeOrigin = .any,
        requireCanBeEatenCold: Bool = false,
        excludeRequiresRefrigeration: Bool = false,
        favoritesOnly: Bool = false
    ) {
        self.includeTags = includeTags
        self.tagMatchMode = tagMatchMode
        self.excludeTags = excludeTags
        self.minRating = minRating
        self.maxActiveMinutes = maxActiveMinutes
        self.maxTotalMinutes = maxTotalMinutes
        self.origin = origin
        self.requireCanBeEatenCold = requireCanBeEatenCold
        self.excludeRequiresRefrigeration = excludeRequiresRefrigeration
        self.favoritesOnly = favoritesOnly
    }

    enum CodingKeys: String, CodingKey {
        case includeTags, tagMatchMode, excludeTags, minRating, maxActiveMinutes,
             maxTotalMinutes, origin, requireCanBeEatenCold, excludeRequiresRefrigeration,
             favoritesOnly
    }

    /// Décodage tolérant : tout champ absent (anciennes sauvegardes) prend sa
    /// valeur par défaut — même convention que `UserPreferences`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RecipeFilterSet()
        includeTags = try c.decodeIfPresent(Set<String>.self, forKey: .includeTags) ?? d.includeTags
        tagMatchMode = try c.decodeIfPresent(TagMatchMode.self, forKey: .tagMatchMode) ?? d.tagMatchMode
        excludeTags = try c.decodeIfPresent(Set<String>.self, forKey: .excludeTags) ?? d.excludeTags
        minRating = try c.decodeIfPresent(Int.self, forKey: .minRating) ?? d.minRating
        maxActiveMinutes = try c.decodeIfPresent(Int.self, forKey: .maxActiveMinutes) ?? d.maxActiveMinutes
        maxTotalMinutes = try c.decodeIfPresent(Int.self, forKey: .maxTotalMinutes) ?? d.maxTotalMinutes
        origin = try c.decodeIfPresent(RecipeOrigin.self, forKey: .origin) ?? d.origin
        requireCanBeEatenCold = try c.decodeIfPresent(Bool.self, forKey: .requireCanBeEatenCold) ?? d.requireCanBeEatenCold
        excludeRequiresRefrigeration = try c.decodeIfPresent(Bool.self, forKey: .excludeRequiresRefrigeration) ?? d.excludeRequiresRefrigeration
        favoritesOnly = try c.decodeIfPresent(Bool.self, forKey: .favoritesOnly) ?? d.favoritesOnly
    }

    /// Vrai si ce filtre ne restreint rien (raccourci d'affichage / court-circuit).
    public var isEmpty: Bool {
        includeTags.isEmpty && excludeTags.isEmpty && minRating == nil
            && maxActiveMinutes == nil && maxTotalMinutes == nil && origin == .any
            && !requireCanBeEatenCold && !excludeRequiresRefrigeration && !favoritesOnly
    }

    /// Nombre de critères actifs (pour affichage type badge « 3 filtres »).
    public var activeCriteriaCount: Int {
        var n = 0
        if !includeTags.isEmpty { n += 1 }
        if !excludeTags.isEmpty { n += 1 }
        if minRating != nil { n += 1 }
        if maxActiveMinutes != nil { n += 1 }
        if maxTotalMinutes != nil { n += 1 }
        if origin != .any { n += 1 }
        if requireCanBeEatenCold { n += 1 }
        if excludeRequiresRefrigeration { n += 1 }
        if favoritesOnly { n += 1 }
        return n
    }

    /// Un tag correspond-il (égalité exacte OU tag hiérarchique enfant, ex.
    /// `plats/rapides` correspond au filtre `plats`) ? Même règle que la barre
    /// de tags de l'onglet Recettes.
    private func tagMatches(_ candidate: String, target: String) -> Bool {
        candidate == target || candidate.hasPrefix(target + "/")
    }

    private func anyTagMatches(_ tags: Set<String>, target: String) -> Bool {
        tags.contains { tagMatches($0, target: target) }
    }

    /// Teste une recette contre ce filtre. `effectiveTags`, si fourni, remplace
    /// `recipe.tags` (permet à l'UI d'y inclure les tags système virtuels comme
    /// « Non noté » / « Ajout récent »). Le moteur (génération de semaine)
    /// utilise les tags bruts de la recette.
    public func matches(_ recipe: Recipe, effectiveTags: Set<String>? = nil) -> Bool {
        if favoritesOnly && !recipe.isFavorite { return false }

        switch origin {
        case .any: break
        case .builtInOnly: if !recipe.isBuiltIn { return false }
        case .customOnly: if recipe.isBuiltIn { return false }
        }

        let tags = effectiveTags ?? recipe.tags
        if !excludeTags.isEmpty, excludeTags.contains(where: { anyTagMatches(tags, target: $0) }) {
            return false
        }
        if !includeTags.isEmpty {
            switch tagMatchMode {
            case .any:
                if !includeTags.contains(where: { anyTagMatches(tags, target: $0) }) { return false }
            case .all:
                if !includeTags.allSatisfy({ anyTagMatches(tags, target: $0) }) { return false }
            }
        }

        let variant = recipe.activeVariant
        if let minRating, (variant.rating ?? 0) < minRating { return false }
        if let maxActiveMinutes, variant.effectiveActivePrep.minutes > maxActiveMinutes { return false }
        if let maxTotalMinutes, variant.totalTime.minutes > maxTotalMinutes { return false }
        if requireCanBeEatenCold && variant.constraints.canBeEatenCold != true { return false }
        if excludeRequiresRefrigeration && variant.constraints.requiresRefrigeration == true { return false }

        return true
    }
}
