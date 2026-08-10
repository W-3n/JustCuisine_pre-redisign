import Foundation

/// Les avertissements de planning (`PlanDraft.warnings` / `WeeklyPlanResult.warnings`)
/// sont de simples `String` déjà traduites (fr/en, voir `AppLanguage`), destinées à
/// être affichées telles quelles. Certains écrans (ex. LeftoversView) ont besoin de
/// repérer un TYPE particulier d'avertissement (« suggestion d'avancer le jour des
/// restes ») sans dépendre du texte traduit — d'où ce marqueur invisible, stable
/// quelle que soit la langue, préfixé au texte et retiré à l'affichage.
public enum PlanWarnings {
    /// Marqueur invisible (largeur nulle) préfixé aux avertissements de type
    /// « suggestion d'avancer le jour des restes ».
    private static let advanceSuggestionMarker = "\u{200B}ADVANCE\u{200B}"

    static func markedAdvanceSuggestion(_ text: String) -> String {
        advanceSuggestionMarker + text
    }

    public static func isAdvanceSuggestion(_ warning: String) -> Bool {
        warning.hasPrefix(advanceSuggestionMarker)
    }

    /// Texte à afficher (marqueur retiré, le cas échéant).
    public static func displayText(_ warning: String) -> String {
        warning.hasPrefix(advanceSuggestionMarker)
            ? String(warning.dropFirst(advanceSuggestionMarker.count))
            : warning
    }
}
