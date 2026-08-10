import Foundation

// MARK: - Format d'import externe d'UNE recette (schéma partagé)
//
// Pensé pour être produit par un LLM / une app tierce à partir d'un lien ou de
// restes. Les ingrédients sont désignés par NOM (pas par id interne), l'app les
// résout ou les crée. C'est le schéma décrit dans le prompt « idée recette ».

public struct RecipeImportDTO: Codable, Sendable, Equatable {
    public struct DTOIngredient: Codable, Sendable, Equatable {
        public var name: String
        public var amount: Double?
        public var unit: String?

        public init(name: String, amount: Double? = nil, unit: String? = nil) {
            self.name = name
            self.amount = amount
            self.unit = unit
        }
    }

    /// Étape importée : soit une simple chaîne, soit un objet avec durée et
    /// explication pédagogique facultative (« Pourquoi ? »). Rétro-compatible.
    public struct DTOStep: Codable, Sendable, Equatable {
        public var instruction: String
        public var minutes: Int?
        public var why: String?              // importance / résumé
        public var science: String?
        public var successSigns: [String]?
        public var commonMistakes: [String]?
        public var tips: [String]?
        public var variants: [String]?
        public var substitutions: [String]?

        public init(instruction: String) { self.instruction = instruction }

        private enum CodingKeys: String, CodingKey {
            case instruction, minutes, why, science, successSigns, commonMistakes, tips, variants, substitutions
        }

        public init(from decoder: Decoder) throws {
            if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
                instruction = text
                return
            }
            let c = try decoder.container(keyedBy: CodingKeys.self)
            instruction = try c.decodeIfPresent(String.self, forKey: .instruction) ?? ""
            minutes = try c.decodeIfPresent(Int.self, forKey: .minutes)
            why = try c.decodeIfPresent(String.self, forKey: .why)
            science = try c.decodeIfPresent(String.self, forKey: .science)
            successSigns = try c.decodeIfPresent([String].self, forKey: .successSigns)
            commonMistakes = try c.decodeIfPresent([String].self, forKey: .commonMistakes)
            tips = try c.decodeIfPresent([String].self, forKey: .tips)
            variants = try c.decodeIfPresent([String].self, forKey: .variants)
            substitutions = try c.decodeIfPresent([String].self, forKey: .substitutions)
        }

        /// Convertit en étape du domaine (avec explication si des champs sont fournis).
        public var domainStep: RecipeStep {
            var explanation: StepExplanation? = nil
            let e = StepExplanation(
                importance: why, science: science,
                successSigns: successSigns ?? [], commonMistakes: commonMistakes ?? [],
                tips: tips ?? [], variants: variants ?? [], substitutions: substitutions ?? [])
            if !e.isEmpty { explanation = e }
            return RecipeStep(instruction: instruction,
                              duration: minutes.map { TimeSpan($0) }, explanation: explanation)
        }
    }

    public var name: String
    public var tags: [String]?
    public var videoURL: String?
    public var servings: Int?
    public var activeMinutes: Int?
    public var totalMinutes: Int?
    public var shelfLifeDays: Int?
    public var rating: Int?
    public var steps: [DTOStep]?
    public var notes: String?
    public var ingredients: [DTOIngredient]?

    public init(
        name: String,
        tags: [String]? = nil,
        videoURL: String? = nil,
        servings: Int? = nil,
        activeMinutes: Int? = nil,
        totalMinutes: Int? = nil,
        shelfLifeDays: Int? = nil,
        rating: Int? = nil,
        steps: [DTOStep]? = nil,
        notes: String? = nil,
        ingredients: [DTOIngredient]? = nil
    ) {
        self.name = name
        self.tags = tags
        self.videoURL = videoURL
        self.servings = servings
        self.activeMinutes = activeMinutes
        self.totalMinutes = totalMinutes
        self.shelfLifeDays = shelfLifeDays
        self.rating = rating
        self.steps = steps
        self.notes = notes
        self.ingredients = ingredients
    }

    /// Exemple de schéma (texte), utilisé notamment dans le prompt LLM.
    /// Français si la langue préférée est le français, anglais sinon (voir `AppLanguage`).
    public static var jsonSchemaExample: String {
        AppLanguage.isFrench ? jsonSchemaExampleFR : jsonSchemaExampleEN
    }

    private static let jsonSchemaExampleFR = """
    {
      "name": "Nom de la recette",
      "servings": 2,
      "activeMinutes": 15,
      "totalMinutes": 30,
      "shelfLifeDays": 3,
      "rating": 4,
      "tags": ["rapide"],
      "steps": [
        "Étape simple (texte)",
        {
          "instruction": "Étape détaillée",
          "minutes": 5,
          "why": "Pourquoi cette étape est importante",
          "science": "Phénomène culinaire/chimique",
          "successSigns": ["Signe de réussite"],
          "commonMistakes": ["Erreur fréquente"],
          "tips": ["Conseil"],
          "variants": ["Variante possible"],
          "substitutions": ["Substitution d'ingrédient"]
        }
      ],
      "notes": "Remarque libre",
      "videoURL": "https://…",
      "ingredients": [
        { "name": "Oignon", "amount": 1, "unit": "piece" },
        { "name": "Riz", "amount": 200, "unit": "g" }
      ]
    }
    """

    private static let jsonSchemaExampleEN = """
    {
      "name": "Recipe name",
      "servings": 2,
      "activeMinutes": 15,
      "totalMinutes": 30,
      "shelfLifeDays": 3,
      "rating": 4,
      "tags": ["quick"],
      "steps": [
        "Simple step (text)",
        {
          "instruction": "Detailed step",
          "minutes": 5,
          "why": "Why this step matters",
          "science": "Culinary/chemical phenomenon",
          "successSigns": ["Sign of success"],
          "commonMistakes": ["Common mistake"],
          "tips": ["Tip"],
          "variants": ["Possible variant"],
          "substitutions": ["Ingredient substitution"]
        }
      ],
      "notes": "Free-form note",
      "videoURL": "https://…",
      "ingredients": [
        { "name": "Onion", "amount": 1, "unit": "piece" },
        { "name": "Rice", "amount": 200, "unit": "g" }
      ]
    }
    """
}
