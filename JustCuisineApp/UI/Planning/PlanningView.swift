import SwiftUI
import JustCuisineKit

/// Écran « Semaine » : planning glissant. Un tap sur un repas ouvre sa page
/// recette ; un glissement révèle un bouton « crayon » pour modifier le repas.
struct PlanningView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var editingSlot: MealSlot?
    @State private var showGenerator = false
    /// Planning pour lequel la proposition « générer la semaine suivante » a été
    /// écartée. Mémorisé par identifiant de planning : masquer la proposition ne
    /// la fait taire que pour CETTE semaine — dès qu'une nouvelle est générée,
    /// la proposition redeviendra pertinente en temps voulu.
    @State private var dismissedNextWeekPlanID: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if let result = env.currentResult {
                    content(result)
                } else {
                    emptyState
                }
            }
            .navigationTitle("Ma semaine")
            .navigationDestination(for: UUID.self) { recipeID in
                RecipeDetailView(recipeID: recipeID)
            }
            .navigationDestination(for: LeftoverSlotRoute.self) { route in
                LeftoverSlotDetailView(slotID: route.slotID)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showGenerator = true } label: { Image(systemName: "wand.and.stars") }
                        .accessibilityLabel("Générer le planning")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { env.regenerate() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Régénérer")
                }
            }
            .sheet(item: $editingSlot) { slot in EditMealSheet(slot: slot) }
            .sheet(isPresented: $showGenerator) { GeneratePlanningSheet() }
        }
    }

    // MARK: - Contenu

    private func content(_ result: WeeklyPlanResult) -> some View {
        List {
            Section {
                subtitle(result)
                if showNextWeekPrompt { nextWeekBanner }
                if !result.warnings.isEmpty { WarningsBanner(warnings: result.warnings) }
            }
            .listRowBackground(Color.clear)

            ForEach(env.daysOfWeek(in: result.plan), id: \.date) { day in
                Section(DateText.longWeekday(day.date)) {
                    ForEach(visibleSlots(day.slots)) { slot in
                        mealRow(slot, result)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Proposition « semaine suivante »

    /// Affichée quand la semaine planifiée arrive à son terme, et tant que
    /// l'utilisateur ne l'a pas écartée pour cette semaine-là.
    private var showNextWeekPrompt: Bool {
        env.isPlannedWeekEnding && dismissedNextWeekPlanID != env.currentPlanID
    }

    /// Encart non bloquant : c'est le moment où l'on vient de faire ses courses
    /// et de mettre son inventaire à jour. Plutôt que de laisser deviner qu'il
    /// faut aller chercher « Régénérer » dans la barre d'outils, on propose
    /// explicitement l'action — en précisant ce qu'elle préserve, puisque la
    /// crainte légitime est de perdre son stock ou son menu en cours.
    private var nextWeekBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Votre semaine se termine", systemImage: "calendar.badge.clock")
                .font(.subheadline).bold()
                .foregroundStyle(Theme.accent)
            Text("Vos ingrédients restants seront reportés dans votre inventaire, puis un nouveau menu sera généré à partir de ce que vous avez déjà.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Générer la semaine suivante") { env.startNextWeek() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Plus tard") {
                    withAnimation { dismissedNextWeekPlanID = env.currentPlanID }
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Ligne d'un repas : lien vers la recette + action de glissement « Modifier ».
    /// Un jour des restes composé d'UN SEUL plat ouvre directement sa page recette,
    /// comme n'importe quel autre repas ; composé de PLUSIEURS plats, il ouvre un
    /// écran listant les plats du jour (chacun menant à sa page recette).
    @ViewBuilder private func mealRow(_ slot: MealSlot, _ result: WeeklyPlanResult) -> some View {
        if let recipeID = recipeID(for: slot, in: result.plan) {
            NavigationLink(value: recipeID) {
                MealCard(slot: slot, result: result)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button { editingSlot = slot } label: { Label("Modifier", systemImage: "pencil") }
                    .tint(Theme.accent)
            }
        } else if hasMultipleLeftoverDishes(slot, in: result.plan) {
            NavigationLink(value: LeftoverSlotRoute(slotID: slot.id)) {
                MealCard(slot: slot, result: result)
            }
        } else {
            // Créneau non couvert (ni plat, ni reste assigné).
            MealCard(slot: slot, result: result)
        }
    }

    /// Recette liée à un créneau : plat cuisiné directement, OU jour des restes
    /// réduit à un seul plat (dans les deux cas, une unique page recette a du sens).
    private func recipeID(for slot: MealSlot, in plan: WeeklyPlan) -> UUID? {
        guard let assignment = plan.assignment(for: slot.id) else { return nil }
        switch assignment.fulfillment {
        case .cooked(let f):
            return plan.batch(f.batchID)?.recipeID
        case .leftovers(let f):
            guard f.draws.count == 1, let batch = plan.batch(f.draws[0].batchID) else { return nil }
            return batch.recipeID
        }
    }

    private func hasMultipleLeftoverDishes(_ slot: MealSlot, in plan: WeeklyPlan) -> Bool {
        guard let assignment = plan.assignment(for: slot.id),
              case .leftovers(let f) = assignment.fulfillment else { return false }
        return f.draws.count > 1
    }

    private func subtitle(_ result: WeeklyPlanResult) -> some View {
        let day = env.template.shoppingDay.displayName.lowercased()
        return Text(String(format: String(localized: "Semaine glissante · courses le %@ · %ld convive(s)"), day, env.preferences.defaultPersons))
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    /// Masque les créneaux du matin si le petit-déjeuner est désactivé.
    private func visibleSlots(_ slots: [MealSlot]) -> [MealSlot] {
        slots.filter { !($0.meal == .breakfast && env.preferences.breakfast.mode == .none) }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Aucun planning", systemImage: "calendar.badge.plus")
        } description: {
            Text("Génère ta semaine à partir de tes recettes.")
        } actions: {
            Button("Générer le planning") { env.generate() }
                .buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Carte repas (contenu de ligne)

private struct MealCard: View {
    @Environment(AppEnvironment.self) private var env
    let slot: MealSlot
    let result: WeeklyPlanResult

    var body: some View {
        let desc = env.slotDescription(for: slot, in: result.plan)
        return HStack(alignment: .top, spacing: 12) {
            leadingIcon

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(slot.isLeftoverSlot ? String(localized: "Jour des restes") : slot.meal.displayName.uppercased())
                        .font(.caption2).bold().foregroundStyle(.secondary)
                    LocationTag(location: slot.location)
                }
                Text(desc.title.isEmpty ? String(localized: "Non planifié") : desc.title)
                    .font(.subheadline).bold()
                subline
            }
        }
        .padding(.vertical, 4)
    }

    /// Vignette : icône/photo de la recette pour un repas cuisiné ; symbole restes sinon.
    @ViewBuilder private var leadingIcon: some View {
        if !slot.isLeftoverSlot,
           let a = result.plan.assignment(for: slot.id), case .cooked(let f) = a.fulfillment,
           let batch = result.plan.batch(f.batchID), let recipe = env.recipe(withID: batch.recipeID) {
            RecipeThumbnail(recipe: recipe, variant: env.variant(withID: batch.variantID), size: 40)
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(slot.isLeftoverSlot ? Theme.warning.opacity(0.15) : Theme.accentSoft)
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: slot.isLeftoverSlot ? "arrow.3.trianglepath" : slot.meal.systemImage)
                    .foregroundStyle(slot.isLeftoverSlot ? Theme.warning : Theme.accent))
        }
    }

    @ViewBuilder private var subline: some View {
        if slot.isLeftoverSlot {
            Text("Écouler les restes — l'app peut proposer d'avancer d'un jour.")
                .font(.caption).foregroundStyle(.secondary)
        } else if let a = result.plan.assignment(for: slot.id), case .cooked(let f) = a.fulfillment,
                  let batch = result.plan.batch(f.batchID) {
            let prep = env.variant(withID: batch.variantID)?.effectiveActivePrep.display ?? ""
            let base = String(format: String(localized: "%ld part(s)"), f.servings)
            let suffix = prep.isEmpty ? "" : " · " + String(format: String(localized: "prépa %@"), prep)
            Text(base + suffix)
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct LocationTag: View {
    let location: Location
    var body: some View {
        Label(location.displayName, systemImage: location.systemImage)
            .font(.caption2)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Theme.accentSoft)
            .foregroundStyle(Theme.accent)
            .clipShape(Capsule())
    }
}

// MARK: - Jour des restes composé de plusieurs plats

/// Route de navigation vers le détail d'un jour des restes multi-plats.
struct LeftoverSlotRoute: Hashable {
    let slotID: UUID
}

/// Liste les plats qui composent un jour des restes (plusieurs recettes
/// combinées) ; chaque plat mène à sa page recette, comme les autres repas.
struct LeftoverSlotDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let slotID: UUID

    var body: some View {
        Group {
            if let result = env.currentResult,
               let slot = result.plan.timeline.slot(slotID),
               let assignment = result.plan.assignment(for: slotID),
               case .leftovers(let fulfillment) = assignment.fulfillment {
                List {
                    Section(DateText.longWeekday(slot.date)) {
                        ForEach(Array(fulfillment.draws.enumerated()), id: \.offset) { _, draw in
                            if let batch = result.plan.batch(draw.batchID) {
                                NavigationLink(value: batch.recipeID) {
                                    HStack {
                                        if let recipe = env.recipe(withID: batch.recipeID) {
                                            RecipeThumbnail(recipe: recipe, variant: env.variant(withID: batch.variantID), size: 40)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(env.recipeName(batch.recipeID)).font(.subheadline).bold()
                                            Text(String(format: String(localized: "%ld part(s)"), draw.servings)).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("Repas introuvable", systemImage: "questionmark")
            }
        }
        .navigationTitle("Jour des restes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Bandeau d'avertissements

struct WarningsBanner: View {
    let warnings: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(warnings.enumerated()), id: \.offset) { _, w in
                Label(PlanWarnings.displayText(w), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.warning.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
