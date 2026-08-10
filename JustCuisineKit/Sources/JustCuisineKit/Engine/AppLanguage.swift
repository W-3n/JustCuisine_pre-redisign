import Foundation

/// Détection minimale de la langue d'affichage, pour les contenus générés côté
/// moteur qui ne passent PAS par le système de localisation standard de l'UI
/// (String(localized:)) : catalogue de données par défaut, prompts destinés à
/// un LLM externe. Règle : français si la langue préférée est le français,
/// anglais pour toute autre langue (l'anglais sert de secours universel).
public enum AppLanguage {
    public static var isFrench: Bool {
        let topLanguage = Locale.preferredLanguages.first ?? "fr"
        let code = Locale(identifier: topLanguage).language.languageCode?.identifier ?? "fr"
        return code == "fr"
    }
}
