"""
JustCuisine — Fonctions de score (chaînage, diversité, note, anti-gaspillage, budget).

Point UNIQUE où s'arbitre le multi-objectifs. Injecté dans le MenuGenerator.
Chaque composante est normalisée dans [0,1] ; l'équilibre est piloté par les poids.
"""
from __future__ import annotations

from decimal import Decimal

from .domain import IngredientCategory


PERISHABLE = {IngredientCategory.PRODUCE, IngredientCategory.MEAT_FISH, IngredientCategory.DAIRY}


class Scorer:
    def __init__(self, catalog, converter):
        self.catalog = catalog
        self.converter = converter

    # -- composantes -------------------------------------------------------
    def chaining_score(self, variant, used_ingredients: set) -> float:
        ing = {i.ingredient_id for i in variant.ingredients
               if not self.catalog.ingredient(i.ingredient_id).is_staple}
        if not ing:
            return 0.0
        shared = ing & used_ingredients
        return len(shared) / len(ing)

    def diversity_score(self, variant, recipe_id, recent_recipes) -> float:
        # 0 si la MÊME recette est réapparue récemment ; sinon 1
        return 0.0 if recipe_id in recent_recipes else 1.0

    def rating_score(self, variant) -> float:
        if variant.rating is None:
            return 0.5
        return variant.rating / 5.0

    def waste_score(self, variant, used_ingredients: set) -> float:
        # fraction d'ingrédients PÉRISSABLES déjà engagés ailleurs (moins de gaspillage)
        per = {i.ingredient_id for i in variant.ingredients
               if self.catalog.ingredient(i.ingredient_id).category in PERISHABLE}
        if not per:
            return 0.5
        return len(per & used_ingredients) / len(per)

    def budget_penalty(self, variant, used_ingredients: set, prefs) -> float:
        if not prefs.budget_enabled:
            return 0.0
        # coût marginal ~ proportion d'ingrédients NOUVEAUX (approché, sans prix précis)
        ing = {i.ingredient_id for i in variant.ingredients}
        if not ing:
            return 0.0
        new = ing - used_ingredients
        return len(new) / len(ing)

    def favorite_bonus(self, recipe) -> float:
        return 0.15 if recipe.is_favorite else 0.0

    # -- score composite ---------------------------------------------------
    def score(self, recipe, variant, context, weights, prefs) -> float:
        w = weights
        s = (
            float(w.chaining) * self.chaining_score(variant, context.used_ingredients)
            + float(w.diversity) * self.diversity_score(variant, recipe.id, context.recent_recipes)
            + float(w.rating) * self.rating_score(variant)
            + float(w.waste) * self.waste_score(variant, context.used_ingredients)
            - float(w.budget) * self.budget_penalty(variant, context.used_ingredients, prefs)
            + self.favorite_bonus(recipe)
        )
        return max(s, 0.0001)   # garde une probabilité strictement positive
