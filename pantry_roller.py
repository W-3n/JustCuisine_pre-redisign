"""
JustCuisine — PantryRoller (module métier).

Comble un manque du cahier des charges (Module Restes / Jour des Restes) :
les ingrédients restants en fin de semaine (surplus de conditionnement, cf.
shopping.py) ne réapparaissaient nulle part au début de la semaine suivante —
l'inventaire de départ n'existait que si l'utilisateur le ressaisissait à la
main. Ce module fusionne ces restes dans le Pantry persistant, avec une
péremption dérivée de la catégorie de l'ingrédient (un périssable ne reste pas
indéfiniment "disponible"), et purge ce qui est déjà périmé au moment du report.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, timedelta

from .domain import IngredientCategory, IngredientStock, Pantry

# Catégories dont un reste physique se périme réellement (contrairement à
# l'épicerie sèche, aux épices/condiments ou au surgelé).
PERISHABLE_CATEGORIES = frozenset({
    IngredientCategory.PRODUCE, IngredientCategory.DAIRY,
    IngredientCategory.MEAT_FISH, IngredientCategory.BAKERY,
})


@dataclass(frozen=True)
class PantryRollResult:
    pantry: Pantry
    added_items: tuple            # tuple[IngredientRemainder] effectivement reportés
    discarded_expired: tuple      # tuple[IngredientStock] retirés car périmés


class PantryRoller:
    def __init__(self, catalog, converter, default_perishable_shelf_life_days: int = 5):
        self.catalog = catalog
        self.converter = converter
        self.default_shelf_life = default_perishable_shelf_life_days

    def roll_forward(self, pantry: Pantry | None, remainders, now: date) -> PantryRollResult:
        stock = {s.ingredient_id: s for s in (pantry.stock if pantry else ())}

        discarded = []
        for iid in list(stock):
            s = stock[iid]
            if s.expiry_date is not None and s.expiry_date < now:
                discarded.append(s)
                del stock[iid]

        added = []
        for remainder in remainders:
            if remainder.quantity.value <= 0:
                continue
            ing = self.catalog.ingredient(remainder.ingredient_id)
            expiry = self._expiry_for(ing, now)

            existing = stock.get(remainder.ingredient_id)
            if existing is not None:
                combined_qty = self.converter.add(existing.quantity, remainder.quantity, ing.density_g_per_ml)
                combined_expiry = self._soonest(existing.expiry_date, expiry)
                stock[remainder.ingredient_id] = IngredientStock(
                    remainder.ingredient_id, combined_qty, combined_expiry)
            else:
                stock[remainder.ingredient_id] = IngredientStock(
                    remainder.ingredient_id, remainder.quantity, expiry)
            added.append(remainder)

        return PantryRollResult(
            pantry=Pantry(stock=tuple(stock.values())),
            added_items=tuple(added),
            discarded_expired=tuple(discarded))

    def _expiry_for(self, ingredient, now: date):
        """None = non périssable (staples, épicerie, épices, surgelé…)."""
        if ingredient.is_staple or ingredient.category not in PERISHABLE_CATEGORIES:
            return None
        return now + timedelta(days=self.default_shelf_life)

    @staticmethod
    def _soonest(a, b):
        if a is None:
            return b
        if b is None:
            return a
        return min(a, b)
