"""
JustCuisine — Jeu de données FICTIF pour valider le moteur.

20 ingrédients, 9 recettes (dont une avec variantes A/B), un calendrier
"cuisiner dimanche pour lundi+mardi / mardi pour mercredi+jeudi" avec un
jour des restes le vendredi midi. Deux déjeuners pris AWAY (au travail).
"""
from __future__ import annotations

from datetime import date
from decimal import Decimal
from types import SimpleNamespace

from .domain import (
    CookingAppliance, Duration, EquipmentProfile, GRAM, Granularity, Ingredient,
    IngredientCategory, KILOGRAM, Location, MILLILITER, MealType, Money, PIECE,
    PackagingUnit, Quantity, Recipe, RecipeConstraints, RecipeIngredient,
    RecipeVariant, ReheatOption, SlotKey, SlotTemplate, StorageOption, Unit,
    UserPreferences, Weekday, WeeklyTemplate, new_id,
)


def _ing(name, category, unit, staple=False, packaging=None, price=None):
    return Ingredient(id=new_id(), name=name, category=category, default_unit=unit,
                      is_staple=staple, packaging=packaging,
                      unit_price=Money(Decimal(str(price))) if price is not None else None)


def build_sample():
    C = IngredientCategory
    # ------------------------------------------------------------------ #
    # Ingrédients — prix indicatifs par unité par défaut (€/g, €/ml, €/pièce)
    butter = _ing("Beurre", C.DAIRY, GRAM, staple=True,
                  packaging=PackagingUnit(Quantity(Decimal(25), GRAM),
                                          Money(Decimal("0.40")), "plaquette 25 g"),
                  price="0.016")
    salt = _ing("Sel", C.SPICE_CONDIMENT, GRAM, staple=True, price="0.001")
    olive_oil = _ing("Huile d'olive", C.GROCERY, MILLILITER, staple=True, price="0.008")
    ing = {
        "pasta": _ing("Pâtes", C.GROCERY, GRAM,
                      packaging=PackagingUnit(Quantity(Decimal(500), GRAM), Money(Decimal("1.20")), "paquet 500 g"),
                      price="0.0024"),
        "rice": _ing("Riz", C.GROCERY, GRAM, price="0.002"),
        "chicken": _ing("Poulet", C.MEAT_FISH, GRAM, price="0.012"),
        "beef": _ing("Bœuf haché", C.MEAT_FISH, GRAM, price="0.011"),
        "tomato": _ing("Tomate", C.PRODUCE, GRAM, price="0.003"),
        "onion": _ing("Oignon", C.PRODUCE, PIECE, price="0.25"),
        "carrot": _ing("Carotte", C.PRODUCE, PIECE, price="0.20"),
        "potato": _ing("Pomme de terre", C.PRODUCE, GRAM, price="0.0015"),
        "egg": _ing("Œuf", C.PRODUCE, PIECE, price="0.30"),
        "lettuce": _ing("Salade", C.PRODUCE, GRAM, price="0.006"),
        "cucumber": _ing("Concombre", C.PRODUCE, PIECE, price="0.80"),
        "pepper": _ing("Poivron", C.PRODUCE, PIECE, price="0.90"),
        "lentils": _ing("Lentilles", C.GROCERY, GRAM, price="0.004"),
        "tuna": _ing("Thon (boîte)", C.GROCERY, PIECE, price="1.20"),
        "cheese": _ing("Fromage râpé", C.DAIRY, GRAM, price="0.012"),
        "cream": _ing("Crème", C.DAIRY, MILLILITER, price="0.004"),
        "bread": _ing("Pain", C.BAKERY, GRAM, price="0.004"),
        "butter": butter, "salt": salt, "olive_oil": olive_oil,
    }

    def qi(key, value, unit=None):
        i = ing[key]
        return RecipeIngredient(i.id, Quantity(Decimal(str(value)), unit or i.default_unit))

    def variant(label, items, active, total, shelf, base=2, rating=None, constraints=None):
        return RecipeVariant(
            id=new_id(), label=label, ingredients=tuple(items),
            active_prep_time=Duration(active), total_time=Duration(total),
            servings_base=base, shelf_life_days=shelf, rating=rating,
            constraints=constraints or RecipeConstraints())

    def recipe(name, v, favorite=False, tags=()):
        # Les recettes fournies avec l'app sont des « recettes de base ».
        return Recipe(id=new_id(), name=name, variants=(v,), default_variant_id=v.id,
                      is_favorite=favorite, tags=frozenset(tags), is_built_in=True)

    # ------------------------------------------------------------------ #
    # Recettes
    recipes = []

    recipes.append(recipe("Pâtes bolognaise", variant(
        "std", [qi("beef", 200), qi("pasta", 250), qi("tomato", 400),
                qi("onion", 1), qi("olive_oil", 15), qi("salt", 5)], 20, 40, 3)))

    recipes.append(recipe("Poulet rôti & pommes de terre", variant(
        "std", [qi("chicken", 300), qi("potato", 500), qi("butter", 20), qi("salt", 5)],
        20, 80, 3, constraints=RecipeConstraints(required_equipment=frozenset({CookingAppliance.OVEN})))))

    recipes.append(recipe("Salade de thon", variant(
        "std", [qi("tuna", 2), qi("lettuce", 150), qi("tomato", 200),
                qi("cucumber", 1), qi("olive_oil", 20), qi("salt", 3)], 15, 15, 2,
        constraints=RecipeConstraints(can_be_eaten_cold=True, is_transportable=True)),
        tags=("froid",)))

    recipes.append(recipe("Riz cantonais", variant(
        "std", [qi("rice", 200), qi("egg", 2), qi("carrot", 1), qi("onion", 1), qi("salt", 3)],
        20, 30, 3)))

    # Recette avec DEUX variantes (A/B) — B mieux notée (A6/A8)
    curry_a = variant("Doux", [qi("lentils", 200), qi("onion", 1), qi("tomato", 300),
                               qi("cream", 100), qi("salt", 4)], 15, 45, 4, rating=4)
    curry_b = variant("Épicé", [qi("lentils", 200), qi("onion", 1), qi("tomato", 300),
                                qi("cream", 100), qi("pepper", 1), qi("salt", 4)], 15, 45, 4, rating=5)
    recipes.append(Recipe(id=new_id(), name="Curry de lentilles",
                          variants=(curry_a, curry_b), default_variant_id=curry_b.id,
                          tags=frozenset(("végétarien",)), is_built_in=True))

    recipes.append(recipe("Omelette au fromage", variant(
        "std", [qi("egg", 3), qi("cheese", 80), qi("butter", 10), qi("salt", 2)],
        10, 15, 2, base=1)))

    recipes.append(recipe("Gratin de pâtes", variant(
        "std", [qi("pasta", 250), qi("cheese", 100), qi("cream", 150), qi("butter", 15), qi("salt", 4)],
        20, 50, 3, constraints=RecipeConstraints(required_equipment=frozenset({CookingAppliance.OVEN})))))

    recipes.append(recipe("Soupe de légumes", variant(
        "std", [qi("carrot", 2), qi("onion", 1), qi("potato", 300), qi("tomato", 200), qi("salt", 4)],
        20, 40, 4)))

    recipes.append(recipe("Sandwich poulet", variant(
        "std", [qi("bread", 150), qi("chicken", 100), qi("lettuce", 50), qi("tomato", 100)],
        10, 10, 1, base=1,
        constraints=RecipeConstraints(can_be_eaten_cold=True, is_transportable=True)),
        tags=("froid",)))

    # ------------------------------------------------------------------ #
    # Calendrier hebdomadaire
    def slot(off, meal, loc=Location.HOME):
        return SlotTemplate(SlotKey(off, meal), is_active=True, location=loc)

    from .domain import PrepTemplate
    L, D = MealType.LUNCH, MealType.DINNER
    slots = [
        slot(1, L), slot(1, D),
        slot(2, L, Location.AWAY), slot(2, D),      # déjeuner mardi AWAY
        slot(3, L), slot(3, D),
        slot(4, L, Location.AWAY), slot(4, D),      # déjeuner jeudi AWAY
        slot(5, L),                                  # vendredi midi = jour des restes
    ]
    preps = [
        PrepTemplate(0, covers=(SlotKey(1, L), SlotKey(1, D), SlotKey(2, L), SlotKey(2, D)), label="Dimanche soir"),
        PrepTemplate(2, covers=(SlotKey(3, L), SlotKey(3, D), SlotKey(4, L), SlotKey(4, D)), label="Mardi soir"),
    ]
    template = WeeklyTemplate(
        shopping_day=Weekday.SUN, granularity=Granularity.PER_MEAL,
        slots=tuple(slots), prep_moments=tuple(preps), leftover_slot=SlotKey(5, L))

    prefs = UserPreferences(default_persons=2, anti_redundancy=True)
    equipment = EquipmentProfile(
        home_cooking=frozenset({CookingAppliance.OVEN, CookingAppliance.STOVETOP, CookingAppliance.MICROWAVE}),
        away_storage=StorageOption.FRIDGE, away_reheat=ReheatOption.MICROWAVE)

    from .ports import InMemoryCatalog
    catalog = InMemoryCatalog(ingredients=list(ing.values()), recipes=recipes)

    return SimpleNamespace(
        catalog=catalog, ing=ing, recipes={r.name: r for r in recipes},
        template=template, prefs=prefs, equipment=equipment,
        week_anchor=date(2026, 7, 26))   # un dimanche
