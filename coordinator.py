"""
JustCuisine — PlanningCoordinator (couche APPLICATION / cas d'usage).

Orchestre les modules métier. NE contient aucune règle métier propre : il
compose. Expose les cas d'usage appelés par l'UI et les App Intents :
generate_week, edit_meal (recalcul en cascade), make_restes_prompt.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
from datetime import date, timedelta
from uuid import UUID

from .budget import BudgetCalculator
from .converter import UnitConverter
from .domain import (
    CookedBatch, CookedFulfillment, MealAssignment, RestesPromptRequest, WeeklyPlan,
    new_id,
)
from .equipment import EquipmentFilter
from .generator import MenuGenerator
from .leftovers import LeftoverManager
from .pantry_roller import PantryRoller
from .prompt import RestesPromptGenerator
from .ports import SeededRandom
from .quantities import QuantityCalculator
from .scoring import Scorer
from .shopping import ShoppingListBuilder
from .timeline_builder import TimelineBuilder


@dataclass(frozen=True)
class WeeklyPlanResult:
    plan: WeeklyPlan
    needs: tuple
    shopping_list: object
    budget: object
    leftovers: object

    @property
    def warnings(self):
        return self.plan.warnings


class PlanningCoordinator:
    def __init__(self, catalog):
        self.catalog = catalog
        self.converter = UnitConverter()
        self.filter = EquipmentFilter()
        self.timeline_builder = TimelineBuilder()
        self.scorer = Scorer(catalog, self.converter)
        self.quant = QuantityCalculator(catalog, self.converter)
        self.shopping = ShoppingListBuilder(catalog, self.converter)
        self.budget = BudgetCalculator()
        self.leftover = LeftoverManager(catalog, self.filter)
        self.prompt = RestesPromptGenerator(catalog)
        self.pantry_roller = PantryRoller(catalog, self.converter)

    # -- Cas d'usage : générer une semaine --------------------------------
    def generate_week(self, template, week_anchor, prefs, equipment, seed, pantry=None, now=None) -> WeeklyPlanResult:
        rng = SeededRandom(seed)
        timeline = self.timeline_builder.build(template, week_anchor, prefs)
        eligible = self.filter.eligible_by_slot(self.catalog, timeline, equipment)
        gen = MenuGenerator(self.catalog, self.scorer, rng)
        draft = gen.generate(timeline, eligible, prefs, prefs.weights)
        self.leftover.fill_leftover_days(draft, equipment)
        plan = draft.finalize()
        return self._assemble(plan, prefs, pantry, equipment, now)

    # -- Cas d'usage : reporter l'inventaire d'une semaine à l'autre ------
    def roll_pantry_forward(self, previous_result, pantry, now):
        """À appeler UNE FOIS au passage à une nouvelle semaine (jour de
        courses suivant atteint). Fusionne les `ingredient_remainders` de la
        semaine écoulée dans le Pantry persistant, avec péremption, et purge
        ce qui est déjà périmé. Ne modifie rien d'autre : c'est à l'appelant
        de persister le Pantry retourné et de régénérer la semaine."""
        return self.pantry_roller.roll_forward(
            pantry, previous_result.leftovers.ingredient_remainders, now)

    # -- Cas d'usage : modifier un repas + RECALCUL EN CASCADE ------------
    def edit_meal(self, plan, slot_id, new_variant_id, prefs, equipment, pantry=None, now=None) -> WeeklyPlanResult:
        slot = plan.timeline.slot(slot_id)
        variant = self.catalog.variant(new_variant_id)
        recipe_id = self.catalog.recipe_id_of_variant(new_variant_id)

        # servings restants par batch (on retire le créneau édité de son ancien batch)
        servings = {b.id: b.total_servings for b in plan.batches}
        old = plan.assignment_for(slot_id)
        if old is not None and isinstance(old.fulfillment, CookedFulfillment):
            servings[old.fulfillment.batch_id] -= slot.persons

        # nouveau batch dédié au créneau édité
        prep = next((p for p in plan.timeline.prep_moments if slot_id in p.covers_slot_ids), None)
        cooked_date = prep.date if prep else slot.date
        prep_id = prep.id if prep else new_id()
        shelf = variant.shelf_life_days or prefs.default_shelf_life_days
        nb = CookedBatch(
            id=new_id(), prep_moment_id=prep_id, recipe_id=recipe_id, variant_id=variant.id,
            total_servings=slot.persons, cooked_date=cooked_date,
            expiry_date=cooked_date + timedelta(days=shelf))

        batches = [replace(b, total_servings=servings[b.id]) for b in plan.batches
                   if servings[b.id] > 0] + [nb]
        assignments = [a for a in plan.assignments if a.meal_slot_id != slot_id]
        assignments.append(MealAssignment(slot_id, CookedFulfillment(nb.id, slot.persons)))

        new_plan = WeeklyPlan(
            id=new_id(), timeline=plan.timeline, batches=tuple(batches),
            assignments=tuple(assignments), generated_at=plan.generated_at,
            seed=plan.seed, warnings=plan.warnings + ("Repas modifié manuellement : restes et courses recalculés.",))
        return self._assemble(new_plan, prefs, pantry, equipment, now)

    # -- Cas d'usage : prompt restes --------------------------------------
    def make_restes_prompt(self, result, equipment, max_active_time=None, max_mental_load=None):
        req = RestesPromptRequest(
            leftovers=result.leftovers, equipment=equipment,
            max_active_time=max_active_time, max_mental_load=max_mental_load)
        return self.prompt.build(req)

    # -- assemblage aval (quantités -> courses -> budget -> restes) -------
    def _assemble(self, plan, prefs, pantry, equipment, now=None) -> WeeklyPlanResult:
        needs = self.quant.compute_needs(plan)
        shopping_list, remainders = self.shopping.build(needs, plan.id, prefs, pantry, now)
        budget = self.budget.compute(shopping_list, prefs)
        inventory = self.leftover.build_inventory(plan, remainders)
        return WeeklyPlanResult(plan, tuple(needs), shopping_list, budget, inventory)
