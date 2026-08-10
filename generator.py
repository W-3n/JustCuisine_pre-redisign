"""
JustCuisine — MenuGenerator (module métier CENTRAL).

Glouton à score pondéré (Étape 4 §5). Remplit les créneaux réguliers prépa
par prépa. `anti_redundancy` commute entre affectation ALTERNÉE (A,B,A,B) et
en BLOCS (A,A,B,B). Péremption intégrée. Sélection par tirage pondéré (variété).
"""
from __future__ import annotations

from collections import deque
from datetime import timedelta

from .domain import (
    CookedFulfillment, Granularity, MealAssignment, _MEAL_ORDER, new_id,
)
from .draft import DraftBatch, PlanDraft


class _Context:
    def __init__(self, window=3):
        self.used_ingredients = set()
        self.recent_recipes = deque(maxlen=window)
        self.last_recipe = None

    def register(self, recipe, variant):
        self.last_recipe = recipe.id
        self.recent_recipes.append(recipe.id)
        for ri in variant.ingredients:
            self.used_ingredients.add(ri.ingredient_id)


class MenuGenerator:
    def __init__(self, catalog, scorer, rng):
        self.catalog = catalog
        self.scorer = scorer
        self.rng = rng

    # ------------------------------------------------------------------ #
    def generate(self, timeline, eligible_by_slot, prefs, weights) -> PlanDraft:
        draft = PlanDraft(timeline=timeline, seed=getattr(self.rng, "seed", 0))
        ctx = _Context()

        # index rapide : slot_id -> {variant_id: (recipe, variant)}
        elig = {sid: {v.id: (r, v) for (r, v) in pool}
                for sid, pool in eligible_by_slot.items()}
        slot_by_id = {s.id: s for s in timeline.meal_slots}

        for prep in sorted(timeline.prep_moments, key=lambda p: p.date):
            covered = [slot_by_id[sid] for sid in prep.covers_slot_ids]
            units = self._units(covered, prefs.granularity)
            active = []   # DraftBatch cuisinés à CETTE prépa, réutilisables

            for unit in units:
                self._assign_unit(unit, prep, active, elig, ctx, prefs, weights, draft)

        return draft

    # ------------------------------------------------------------------ #
    def _assign_unit(self, unit, prep, active, elig, ctx, prefs, weights, draft):
        # ids de variantes éligibles pour TOUS les créneaux du unit
        common_ids = None
        for slot in unit:
            ids = set(elig.get(slot.id, {}).keys())
            common_ids = ids if common_ids is None else (common_ids & ids)
        common_ids = common_ids or set()

        unit_persons = sum(s.persons for s in unit)
        unit_last_date = max(s.date for s in unit)

        moves = self._candidate_moves(unit, common_ids, active, elig, ctx, prefs, allow_repeat=False)
        if not moves:  # dégradation 1 : autoriser la répétition (A10)
            moves = self._candidate_moves(unit, common_ids, active, elig, ctx, prefs, allow_repeat=True)
            if moves:
                draft.warnings.append(
                    f"Pool insuffisant le {unit_last_date} : répétition d'une recette autorisée.")
        if not moves:  # rien d'éligible -> signal (l'UI proposera d'assouplir les filtres)
            draft.warnings.append(
                f"Aucune recette éligible pour le créneau du {unit_last_date} — assouplir les filtres.")
            return

        weights_list = [m["weight"] for m in moves]
        chosen = (self.rng.weighted_choice(moves, weights_list) if prefs.variety
                  else self.rng.argmax(moves, weights_list))

        if chosen["kind"] == "reuse":
            b = chosen["batch"]
            b.total_servings += unit_persons
            b.slot_ids += [s.id for s in unit]
            recipe, variant = self.catalog.recipe(b.recipe_id), b.variant
        else:
            recipe, variant = chosen["recipe"], chosen["variant"]
            shelf = variant.shelf_life_days or prefs.default_shelf_life_days
            b = DraftBatch(
                id=new_id(), prep_moment_id=prep.id, recipe_id=recipe.id, variant=variant,
                total_servings=unit_persons, cooked_date=prep.date,
                expiry_date=prep.date + timedelta(days=shelf),
                slot_ids=[s.id for s in unit],
            )
            active.append(b)
            draft.batches.append(b)

        for slot in unit:
            draft.assignments.append(MealAssignment(
                meal_slot_id=slot.id,
                fulfillment=CookedFulfillment(batch_id=b.id, servings=slot.persons)))

        ctx.register(recipe, variant)

    # ------------------------------------------------------------------ #
    def _candidate_moves(self, unit, common_ids, active, elig, ctx, prefs, allow_repeat):
        unit_last_date = max(s.date for s in unit)
        first_slot = unit[0]
        moves = []

        # réutiliser un batch actif (pas de cuisson neuve, péremption OK)
        for b in active:
            if b.variant.id not in common_ids:
                continue
            if unit_last_date > b.expiry_date:
                continue
            recipe = self.catalog.recipe(b.recipe_id)
            if prefs.anti_redundancy and not allow_repeat and recipe.id == ctx.last_recipe:
                continue
            w = self.scorer.score(recipe, b.variant, ctx, prefs.weights, prefs)
            moves.append({"kind": "reuse", "batch": b, "weight": w})

        # cuisiner un nouveau plat — ordre STABLE (indépendant du hash des UUID)
        # pour garantir la reproductibilité entre exécutions à graine égale.
        ordered_ids = sorted(
            common_ids,
            key=lambda v: (elig[first_slot.id][v][0].name, elig[first_slot.id][v][1].label))
        for vid in ordered_ids:
            recipe, variant = elig[first_slot.id][vid]
            if prefs.anti_redundancy and not allow_repeat and recipe.id == ctx.last_recipe:
                continue
            w = self.scorer.score(recipe, variant, ctx, prefs.weights, prefs)
            moves.append({"kind": "fresh", "recipe": recipe, "variant": variant, "weight": w})

        return moves

    # ------------------------------------------------------------------ #
    @staticmethod
    def _units(slots, granularity):
        slots = sorted(slots, key=lambda s: (s.date, _MEAL_ORDER[s.meal]))
        if granularity == Granularity.PER_MEAL:
            return [[s] for s in slots]
        # PER_DAY : les repas d'un même jour partagent un plat unique
        by_day = {}
        for s in slots:
            by_day.setdefault(s.date, []).append(s)
        return [by_day[d] for d in sorted(by_day)]
