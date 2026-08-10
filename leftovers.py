"""
JustCuisine — LeftoverManager (module métier).

Objectif directeur (validé) : VIDER LE FRIGO en fin de semaine en COMBINANT
plusieurs plats. Casse la boucle restes<->jour des restes en une 2e passe :
remplit les créneaux de restes à partir des batches encore consommables,
priorise l'anti-gaspillage, et PROPOSE (sans forcer) d'avancer le jour des
restes si un plat périmerait avant.
"""
from __future__ import annotations

from .domain import (
    LeftoverDraw, LeftoverFulfillment, LeftoverInventory, LeftoverPortion,
    MealAssignment,
)


class LeftoverManager:
    def __init__(self, catalog, equipment_filter):
        self.catalog = catalog
        self.filter = equipment_filter

    # -- 2e passe : remplir les créneaux "jour des restes" ------------------
    def fill_leftover_days(self, draft, equipment):
        timeline = draft.timeline
        leftover_slots = sorted(
            [s for s in timeline.meal_slots if s.is_leftover_slot],
            key=lambda s: s.order,
        )

        for ls in leftover_slots:
            needed = ls.persons
            cands = [
                b for b in draft.batches
                if b.cooked_date <= ls.date <= b.expiry_date
                and self.filter.is_eligible(b.variant, ls, equipment)
            ]
            cands.sort(key=lambda b: b.expiry_date)   # écouler d'abord ce qui périme tôt

            draw_counts = {}
            i = guard = 0
            while needed > 0 and cands and guard < 10_000:
                b = cands[i % len(cands)]              # round-robin => COMBINE plusieurs plats
                b.total_servings += 1
                draw_counts[b.id] = draw_counts.get(b.id, 0) + 1
                needed -= 1
                i += 1
                guard += 1

            if draw_counts:
                draws = tuple(LeftoverDraw(bid, n) for bid, n in draw_counts.items())
                draft.assignments.append(MealAssignment(ls.id, LeftoverFulfillment(draws)))

            if needed > 0:
                draft.warnings.append(
                    f"Jour des restes {ls.date} partiellement couvert "
                    f"({needed} portion(s) manquante(s)).")
                expired = [b for b in draft.batches if b.expiry_date < ls.date]
                if expired:
                    d = min(b.expiry_date for b in expired)
                    draft.warnings.append(
                        f"Proposition : avancer une partie du jour des restes au {d} "
                        f"(des plats périment avant le {ls.date}).")
        return draft

    # -- inventaire des restes (pour l'affichage & le prompt LLM) -----------
    def build_inventory(self, plan, ingredient_remainders=()) -> LeftoverInventory:
        portions = []
        for a in plan.assignments:
            f = a.fulfillment
            if isinstance(f, LeftoverFulfillment):
                for draw in f.draws:
                    b = next(x for x in plan.batches if x.id == draw.batch_id)
                    portions.append(LeftoverPortion(
                        source_batch_id=b.id, recipe_id=b.recipe_id, variant_id=b.variant_id,
                        servings_remaining=draw.servings,
                        available_from=b.cooked_date, expiry_date=b.expiry_date))
        # les ingrédients de base (is_staple) n'apparaissent JAMAIS en portions,
        # uniquement en ingredient_remainders (invariant #5).
        return LeftoverInventory(portions=tuple(portions),
                                 ingredient_remainders=tuple(ingredient_remainders))
