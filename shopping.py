"""
JustCuisine — ShoppingListBuilder (module métier).

Besoin net = besoin agrégé − stock garde-manger (opt-in A2).
Conditionnement (opt-in A3) : sans info -> dose brute ; avec info -> arrondi au
pack supérieur, le surplus devient un IngredientRemainder (affiché comme restant).
"""
from __future__ import annotations

import math
from decimal import Decimal

from .domain import IngredientRemainder, Money, Quantity, ShoppingItem, ShoppingList


class ShoppingListBuilder:
    def __init__(self, catalog, converter):
        self.catalog = catalog
        self.converter = converter

    def build(self, needs, plan_id, prefs, pantry=None, now=None):
        items = []
        remainders = []
        for need in needs:
            ing = self.catalog.ingredient(need.ingredient_id)
            # L'inventaire (garde-manger) est TOUJOURS déduit : ce qu'on possède
            # déjà n'a pas à être racheté, indépendamment de l'option « budget ».
            # Une entrée périmée à `now` (péremption du garde-manger, cf.
            # PantryRoller) n'est plus déduite : il faut la racheter.
            available = pantry.quantity_of(ing.id, on=now) if pantry else None
            remaining = self.converter.subtract_floor0(
                need.total_needed, available, ing.density_g_per_ml)

            if prefs.packaging_enabled and ing.packaging is not None:
                pack = ing.packaging.pack_size
                rem_in_pack = self.converter.convert(remaining, pack.unit, ing.density_g_per_ml)
                packs = int(math.ceil(rem_in_pack.value / pack.value)) if rem_in_pack.value > 0 else 0
                to_buy = Quantity(pack.value * packs, pack.unit)
                surplus_val = to_buy.value - rem_in_pack.value
                surplus = Quantity(surplus_val, pack.unit)
                cost = self._cost(ing, to_buy, packs, ing.packaging.price_per_pack) if prefs.budget_enabled else None
                items.append(ShoppingItem(
                    ing.id, ing.name, ing.category, remaining, to_buy, packs, surplus, cost))
                if surplus_val > 0:
                    remainders.append(IngredientRemainder(ing.id, surplus, ing.is_staple))
            else:
                # défaut A3 : dose brute, l'utilisateur se débrouille au magasin
                cost = self._cost(ing, remaining, 0, None) if prefs.budget_enabled else None
                items.append(ShoppingItem(
                    ing.id, ing.name, ing.category, remaining, remaining, None, None, cost))

        return ShoppingList(tuple(items), plan_id), tuple(remainders)

    def _cost(self, ing, to_buy, packs, pack_price):
        """Coût estimé : prix au conditionnement prioritaire, sinon prix à l'unité
        par défaut avec conversion d'unité."""
        if pack_price is not None and packs > 0:
            return pack_price.times(packs)
        if ing.unit_price is None:
            return None
        converted = self.converter.convert(to_buy, ing.default_unit, ing.density_g_per_ml)
        if converted.value <= 0:
            return None
        return Money(ing.unit_price.amount * converted.value, ing.unit_price.currency)
