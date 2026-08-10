"""
JustCuisine — QuantityCalculator (module métier).

Agrège les besoins d'ingrédients sur tout le plan : facteur d'échelle =
total_servings / servings_base (gère personnes ET batch cooking d'un coup).
Agrégation via UnitConverter uniquement (zéro duplication des conversions).
"""
from __future__ import annotations

from decimal import Decimal

from .domain import IngredientNeed


class QuantityCalculator:
    def __init__(self, catalog, converter):
        self.catalog = catalog
        self.converter = converter

    def compute_needs(self, plan):
        needs = {}       # ingredient_id -> Quantity (dans default_unit de l'ingrédient)
        contrib = {}     # ingredient_id -> set(batch_id)
        for b in plan.batches:
            v = self.catalog.variant(b.variant_id)
            scale = Decimal(b.total_servings) / Decimal(v.servings_base)
            for ri in v.ingredients:
                ing = self.catalog.ingredient(ri.ingredient_id)
                q = ri.quantity.scaled(scale)
                q = self.converter.convert(q, ing.default_unit, ing.density_g_per_ml)
                if ri.ingredient_id in needs:
                    needs[ri.ingredient_id] = self.converter.add(
                        needs[ri.ingredient_id], q, ing.density_g_per_ml)
                else:
                    needs[ri.ingredient_id] = q
                contrib.setdefault(ri.ingredient_id, set()).add(b.id)
        return [
            IngredientNeed(iid, qty, tuple(contrib[iid]))
            for iid, qty in needs.items()
        ]
