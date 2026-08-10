import Foundation

// MARK: - RestesPromptGenerator (miroir de prompt.py)

/// AUCUN LLM embarqué. Formate un prompt prêt à copier pour un LLM externe.
public struct RestesPromptGenerator {
    private let catalog: CatalogProviding

    public init(catalog: CatalogProviding) { self.catalog = catalog }

    public func build(_ request: RestesPromptRequest) -> RestesPrompt {
        let inv = request.leftovers
        let eq = request.equipment
        var lines: [String] = []
        let fr = AppLanguage.isFrench
        // Le prompt porte UNIQUEMENT sur les restes d'INGRÉDIENTS (garde-manger /
        // inventaire du frigo) : les restes de REPAS (plats déjà cuisinés,
        // assignés au jour des restes) n'ont rien à faire ici — ils se mangent
        // tels quels, ils n'ont pas besoin d'une recette LLM.
        lines.append(fr
            ? "Tu es un chef cuisinier. Propose UNE recette simple qui utilise au maximum les ingrédients restants ci-dessous, en minimisant les achats."
            : "You are a chef. Suggest ONE simple recipe that uses as much as possible of the leftover ingredients below, while minimizing extra purchases.")
        lines.append("")
        lines.append(fr ? "INGRÉDIENTS RESTANTS À ÉCOULER :" : "LEFTOVER INGREDIENTS TO USE UP:")
        if inv.ingredientRemainders.isEmpty {
            lines.append(fr ? "- (aucun ingrédient en reste)" : "- (no leftover ingredients)")
        } else {
            for rem in inv.ingredientRemainders {
                let staple = rem.isStaple
                    ? (fr ? " (réserve, pas impératif de l'écouler)" : " (pantry staple, not essential to use up)")
                    : ""
                lines.append("- \(catalog.ingredient(rem.ingredientID).name) : \(rem.quantity.display)\(staple)")
            }
        }

        lines.append("")
        lines.append(fr ? "CONTRAINTES D'ÉQUIPEMENT :" : "EQUIPMENT CONSTRAINTS:")
        let home = eq.homeCooking.map { $0.displayName }.sorted().joined(separator: ", ")
        lines.append("- \(fr ? "Cuisine (maison)" : "Kitchen (home)") : \(home.isEmpty ? (fr ? "aucune" : "none") : home)")
        lines.append("- \(fr ? "Stockage sur le lieu de repas" : "Storage where the meal is eaten") : \(eq.awayStorage.promptDescription)")
        let reheat = eq.awayReheat.isEmpty
            ? (fr ? "aucun (froid)" : "none (cold)")
            : eq.awayReheat.map { $0.displayName }.sorted().joined(separator: ", ")
        lines.append("- \(fr ? "Réchauffage sur le lieu de repas" : "Reheating where the meal is eaten") : \(reheat)")
        if let t = request.maxActiveTime {
            lines.append("- \(fr ? "Temps de préparation ACTIF maximum" : "Maximum ACTIVE prep time") : \(t.display)")
        }
        if let m = request.maxMentalLoad {
            lines.append("- \(fr ? "Charge mentale souhaitée" : "Desired mental load") : \(m)")
        }

        lines.append("")
        lines.append(fr ? "IMPORTANT — FORMAT DE RÉPONSE :" : "IMPORTANT — RESPONSE FORMAT:")
        lines.append(fr
            ? "Réponds UNIQUEMENT avec un objet JSON valide (rien avant, rien après), conforme à ce schéma JustCuisine :"
            : "Respond ONLY with a valid JSON object (nothing before, nothing after), matching this JustCuisine schema:")
        lines.append(RecipeImportDTO.jsonSchemaExample)
        lines.append("")
        lines.append(fr
            ? "Règles : « name » obligatoire ; quantités numériques ; « unit » parmi g, kg, ml, l, piece, tbsp, tsp ; « rating » de 1 à 5 ; privilégie les restes ci-dessus et limite les ingrédients complémentaires. Chaque « step » peut être une simple chaîne OU un objet avec des explications pédagogiques facultatives (why, science, successSigns, commonMistakes, tips, variants, substitutions) — utile mais non obligatoire. N'ajoute ni commentaire, ni Markdown, ni balises de code — uniquement le JSON."
            : "Rules: \"name\" is required; numeric quantities; \"unit\" among g, kg, ml, l, piece, tbsp, tsp; \"rating\" from 1 to 5; prioritize the leftovers above and keep extra ingredients minimal. Each \"step\" can be a simple string OR an object with optional educational explanations (why, science, successSigns, commonMistakes, tips, variants, substitutions) — useful but not required. Do not add any comment, Markdown, or code fences — JSON only.")
        return RestesPrompt(text: lines.joined(separator: "\n"))
    }
}
