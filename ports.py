"""
JustCuisine — Ports (interfaces) & adapters de test.

Le cœur métier dépend de ces INTERFACES, jamais d'une implémentation concrète.
En iOS, les adapters seront SwiftData / EventKit / etc.
Ici (prototype), on fournit des implémentations in-memory + déterministes.
"""
from __future__ import annotations

import random
from typing import Protocol, Optional
from uuid import UUID

from .domain import Ingredient, Recipe, RecipeVariant


# ---------------------------------------------------------------------------
# Ports (contrats)
# ---------------------------------------------------------------------------
class RandomSource(Protocol):
    def random(self) -> float: ...
    def weighted_choice(self, items, weights): ...


class Clock(Protocol):
    def today(self): ...


# ---------------------------------------------------------------------------
# Adapters déterministes (prototype / tests)
# ---------------------------------------------------------------------------
class SeededRandom:
    """Source aléatoire reproductible : même graine ⇒ même séquence."""

    def __init__(self, seed: int):
        self.seed = seed
        self._rng = random.Random(seed)

    def random(self) -> float:
        return self._rng.random()

    def weighted_choice(self, items, weights):
        items = list(items)
        weights = [max(float(w), 0.0) for w in weights]
        total = sum(weights)
        if total <= 0:
            return self._rng.choice(items)
        r = self._rng.random() * total
        upto = 0.0
        for it, w in zip(items, weights):
            upto += w
            if upto >= r:
                return it
        return items[-1]

    def argmax(self, items, weights):
        return max(zip(items, weights), key=lambda t: t[1])[0]


class FixedClock:
    def __init__(self, day):
        self._day = day

    def today(self):
        return self._day


# ---------------------------------------------------------------------------
# Repositories in-memory (miroir des futurs repositories SwiftData)
# ---------------------------------------------------------------------------
class InMemoryCatalog:
    """Référentiel recettes + ingrédients, avec résolution rapide par id."""

    def __init__(self, ingredients=(), recipes=()):
        self.ingredients = {i.id: i for i in ingredients}
        self.recipes = {r.id: r for r in recipes}
        self._variants = {}
        self._recipe_of_variant = {}
        for r in recipes:
            for v in r.variants:
                self._variants[v.id] = v
                self._recipe_of_variant[v.id] = r.id

    # --- ingrédients ---
    def ingredient(self, ingredient_id: UUID) -> Ingredient:
        return self.ingredients[ingredient_id]

    # --- recettes ---
    def recipe(self, recipe_id: UUID) -> Recipe:
        return self.recipes[recipe_id]

    def variant(self, variant_id: UUID) -> RecipeVariant:
        return self._variants[variant_id]

    def recipe_id_of_variant(self, variant_id: UUID) -> UUID:
        return self._recipe_of_variant[variant_id]

    def active_recipes(self):
        """Recettes non archivées, éligibles à la génération."""
        return [r for r in self.recipes.values() if not r.is_archived]
