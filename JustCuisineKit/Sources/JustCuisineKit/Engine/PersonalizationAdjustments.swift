import Foundation

// MARK: - Couche de personnalisation (ajustements de score)
//
// Le score de BASE calculé par le `Scorer` (chaînage d'ingrédients, diversité,
// anti-gaspillage, budget — les recettes non réalisables ayant déjà été filtrées
// en amont selon l'équipement, la péremption, le calendrier…) reste le facteur
// PRINCIPAL de sélection. Cette couche vient seulement *ajuster* ce score en
// fonction de signaux propres à l'utilisateur.
//
// Chaque signal est un `ScoreAdjustment` indépendant renvoyant un facteur
// MULTIPLICATIF centré sur 1.0 :
//   • > 1  → la recette est favorisée (probabilité de tirage augmentée) ;
//   • = 1  → neutre ;
//   • < 1  → la recette est défavorisée.
//
// Ajouter un futur critère de personnalisation (nouveauté, historique, diversité
// avancée, préférences explicites…) ne demande AUCUNE refonte du moteur : il
// suffit d'écrire une nouvelle implémentation de `ScoreAdjustment` et de
// l'ajouter à `Scorer.defaultAdjustments`. Le `Scorer` applique le produit de
// tous les facteurs au score de base.

/// Un ajustement de personnalisation multiplicatif appliqué au score de base.
public protocol ScoreAdjustment: Sendable {
    /// Facteur (centré sur 1.0) pour cette recette/variante dans le contexte courant.
    /// > 1 favorise, < 1 défavorise, 1 = neutre.
    func factor(
        recipe: Recipe,
        variant: RecipeVariant,
        context: GenerationContext,
        weights: GenerationWeights,
        prefs: UserPreferences
    ) -> Double
}

/// Ajuste le score selon la note utilisateur de la variante.
///
/// - Une recette **non notée** reçoit un léger bonus (`discoveryFraction`) pour
///   encourager sa découverte, sans jamais dominer les critères de base.
/// - Une recette **bien notée** est favorisée, une **mal notée** défavorisée,
///   par interpolation linéaire autour de la note neutre (3/5).
///
/// L'intensité globale de l'effet est pilotée par le poids `weights.rating`
/// (0 = la note n'a aucun effet ; valeur par défaut 0,5 = effet modéré). Ce
/// poids reste ainsi le point de réglage unique, comme pour les autres critères.
public struct RatingAdjustment: ScoreAdjustment {
    /// Note considérée comme neutre (facteur 1.0).
    public var neutralRating: Double
    /// Écart entre la note neutre et une note extrême (1 ou 5).
    public var ratingSpan: Double
    /// Position d'une recette non notée entre « neutre » (0) et « excellente » (1) :
    /// un petit bonus de découverte, volontairement modeste.
    public var discoveryFraction: Double
    /// Plancher du facteur : évite qu'une note très basse (ou un poids élevé)
    /// n'annule complètement le score de base.
    public var minimumFactor: Double

    public init(
        neutralRating: Double = 3.0,
        ratingSpan: Double = 2.0,
        discoveryFraction: Double = 0.25,
        minimumFactor: Double = 0.05
    ) {
        self.neutralRating = neutralRating
        self.ratingSpan = ratingSpan
        self.discoveryFraction = discoveryFraction
        self.minimumFactor = minimumFactor
    }

    public func factor(
        recipe: Recipe,
        variant: RecipeVariant,
        context: GenerationContext,
        weights: GenerationWeights,
        prefs: UserPreferences
    ) -> Double {
        let strength = max(DecimalMath.double(weights.rating), 0)
        guard strength > 0 else { return 1 }

        let offset: Double
        if let rating = variant.rating {
            // Bien notée (> neutre) → offset > 0 → facteur > 1.
            // Mal notée (< neutre) → offset < 0 → facteur < 1.
            offset = (Double(rating) - neutralRating) / ratingSpan
        } else {
            // Non notée → léger bonus de découverte.
            offset = discoveryFraction
        }
        return max(1 + strength * offset, minimumFactor)
    }
}
