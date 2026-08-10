import Foundation

// MARK: - Générateur de prompt de CRÉATION de recette (pour un LLM externe)
//
// Produit un prompt prêt à coller dans ChatGPT, Claude, Apple Intelligence… à
// partir de quelques indications de l'utilisateur, en y intégrant le schéma JSON
// attendu par JustCuisine et toutes les consignes pour obtenir une recette
// directement importable (avec étapes détaillées et explications « Pourquoi ? »).
// AUCUN LLM embarqué : l'app formate seulement le texte.

/// Indications facultatives fournies par l'utilisateur.
public struct RecipeCreationPromptInput: Sendable, Equatable {
    public var dishType: String
    public var cuisine: String
    public var dietaryConstraints: String
    public var requiredIngredients: String
    public var servings: Int?
    public var maxActiveMinutes: Int?
    public var extraNotes: String

    public init(
        dishType: String = "",
        cuisine: String = "",
        dietaryConstraints: String = "",
        requiredIngredients: String = "",
        servings: Int? = nil,
        maxActiveMinutes: Int? = nil,
        extraNotes: String = ""
    ) {
        self.dishType = dishType
        self.cuisine = cuisine
        self.dietaryConstraints = dietaryConstraints
        self.requiredIngredients = requiredIngredients
        self.servings = servings
        self.maxActiveMinutes = maxActiveMinutes
        self.extraNotes = extraNotes
    }
}

public enum RecipeCreationPromptBuilder {
    public static func build(_ input: RecipeCreationPromptInput) -> String {
        func clean(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }

        var lines: [String] = []
        let fr = AppLanguage.isFrench
        lines.append(fr
            ? "Tu es un chef cuisinier et pédagogue. Crée UNE recette complète, vraiment savoureuse et équilibrée, digne d'être refaite."
            : "You are a chef and a teacher. Create ONE complete recipe, genuinely delicious and balanced, worth making again.")
        lines.append("")

        var hints: [String] = []
        if let v = clean(input.dishType) { hints.append("- \(fr ? "Type de plat" : "Dish type") : \(v)") }
        if let v = clean(input.cuisine) { hints.append("- \(fr ? "Cuisine / style" : "Cuisine / style") : \(v)") }
        if let v = clean(input.dietaryConstraints) { hints.append("- \(fr ? "Contraintes alimentaires" : "Dietary constraints") : \(v)") }
        if let v = clean(input.requiredIngredients) { hints.append("- \(fr ? "Ingrédients imposés" : "Required ingredients") : \(v)") }
        if let s = input.servings { hints.append("- \(fr ? "Portions" : "Servings") : \(s)") }
        if let m = input.maxActiveMinutes { hints.append("- \(fr ? "Temps de préparation ACTIF maximum" : "Maximum ACTIVE prep time") : \(m) min") }
        if let v = clean(input.extraNotes) { hints.append("- \(fr ? "Autres indications" : "Other notes") : \(v)") }
        if hints.isEmpty {
            lines.append(fr
                ? "INDICATIONS : aucune contrainte particulière — propose une recette de référence."
                : "GUIDANCE: no particular constraint — suggest a reference recipe.")
        } else {
            lines.append(fr ? "INDICATIONS DE L'UTILISATEUR :" : "USER GUIDANCE:")
            lines.append(contentsOf: hints)
        }

        lines.append("")
        lines.append(fr ? "EXIGENCES :" : "REQUIREMENTS:")
        if fr {
            lines.append("- Recette complète et réellement réalisable.")
            lines.append("- Décris TOUTES les étapes, dans l'ordre, sans en omettre même les évidentes.")
            lines.append("- Les instructions (« instruction ») restent COURTES, claires et directement exécutables.")
            lines.append("- Place toute la théorie dans l'explication de l'étape, jamais dans l'instruction.")
            lines.append("- Ajoute une explication pédagogique « Pourquoi ? » quand c'est pertinent : why (importance), science (phénomène culinaire/chimique), successSigns (signes de réussite), commonMistakes (erreurs fréquentes), tips (conseils), variants (variantes), substitutions (substitutions).")
            lines.append("- Renseigne les temps (activeMinutes = préparation active, totalMinutes = total), servings, shelfLifeDays (conservation), tags pertinents, et rating seulement si tu es sûr de toi.")
        } else {
            lines.append("- Complete, genuinely doable recipe.")
            lines.append("- Describe EVERY step, in order, without skipping even the obvious ones.")
            lines.append("- Keep the \"instruction\" text SHORT, clear and directly actionable.")
            lines.append("- Put all the theory in the step's explanation, never in the instruction itself.")
            lines.append("- Add a \"Why?\" educational explanation when relevant: why (importance), science (culinary/chemical phenomenon), successSigns (signs of success), commonMistakes (common mistakes), tips (tips), variants (variants), substitutions (substitutions).")
            lines.append("- Fill in the times (activeMinutes = active prep, totalMinutes = total), servings, shelfLifeDays (how long it keeps), relevant tags, and rating only if you're confident.")
        }
        lines.append("")
        lines.append(fr
            ? "FORMAT DE RÉPONSE — réponds UNIQUEMENT avec un objet JSON valide (rien avant, rien après), conforme à ce schéma JustCuisine :"
            : "RESPONSE FORMAT — respond ONLY with a valid JSON object (nothing before, nothing after), matching this JustCuisine schema:")
        lines.append(RecipeImportDTO.jsonSchemaExample)
        lines.append("")
        lines.append(fr
            ? "Règles : « name » obligatoire ; quantités numériques ; « unit » parmi g, kg, ml, l, piece, tbsp, tsp ; « rating » de 1 à 5 ; chaque « step » est une chaîne simple OU un objet avec les champs pédagogiques ci-dessus. N'ajoute ni commentaire, ni Markdown, ni balises de code — uniquement le JSON."
            : "Rules: \"name\" is required; numeric quantities; \"unit\" among g, kg, ml, l, piece, tbsp, tsp; \"rating\" from 1 to 5; each \"step\" is a simple string OR an object with the educational fields above. Do not add any comment, Markdown, or code fences — JSON only.")
        return lines.joined(separator: "\n")
    }
}
