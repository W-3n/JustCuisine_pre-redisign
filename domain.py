"""
JustCuisine — Modèle de domaine (Étape 3).

Types valeur PURS : aucune dépendance à un framework, aucune I/O.
C'est le miroir Python de ce que sera `JustCuisineKit/Domain` en Swift.
"""
from __future__ import annotations

from dataclasses import dataclass, field, replace
from datetime import date, datetime
from decimal import Decimal
from enum import Enum
from typing import Optional
from uuid import UUID, uuid4


# =========================================================================
# 1. Unités & quantités
# =========================================================================
class Dimension(Enum):
    MASS = "mass"       # base : gramme
    VOLUME = "volume"   # base : millilitre
    COUNT = "count"     # base : pièce


@dataclass(frozen=True)
class Unit:
    symbol: str
    dimension: Dimension
    to_base_factor: Decimal  # facteur vers l'unité de base de la dimension


# Unités usuelles (extensibles : ajouter une ligne, pas du code)
GRAM = Unit("g", Dimension.MASS, Decimal(1))
KILOGRAM = Unit("kg", Dimension.MASS, Decimal(1000))
MILLILITER = Unit("ml", Dimension.VOLUME, Decimal(1))
LITER = Unit("l", Dimension.VOLUME, Decimal(1000))
PIECE = Unit("piece", Dimension.COUNT, Decimal(1))
TABLESPOON = Unit("tbsp", Dimension.VOLUME, Decimal(15))
TEASPOON = Unit("tsp", Dimension.VOLUME, Decimal(5))


@dataclass(frozen=True)
class Quantity:
    value: Decimal
    unit: Unit

    def scaled(self, factor: Decimal) -> "Quantity":
        return Quantity(self.value * Decimal(factor), self.unit)

    def __str__(self) -> str:
        v = format(self.value.normalize(), "f")   # jamais de notation scientifique
        return f"{v} {self._display_symbol()}"

    def _display_symbol(self) -> str:
        # Les pièces s'accordent en français : « 1 pièce » / « 2 pièces ».
        if self.unit.dimension == Dimension.COUNT and self.unit.symbol == "piece":
            return "pièce" if self.value < 2 else "pièces"
        return self.unit.symbol


@dataclass(frozen=True)
class Money:
    amount: Decimal
    currency: str = "EUR"

    def __add__(self, other: "Money") -> "Money":
        assert self.currency == other.currency
        return Money(self.amount + other.amount, self.currency)

    def times(self, n) -> "Money":
        return Money(self.amount * Decimal(n), self.currency)

    def __str__(self) -> str:
        return f"{self.amount.quantize(Decimal('0.01'))} {self.currency}"


@dataclass(frozen=True)
class Duration:
    minutes: int

    def __str__(self) -> str:
        h, m = divmod(self.minutes, 60)
        return f"{h}h{m:02d}" if h else f"{m} min"


# =========================================================================
# 2. Énumérations métier
# =========================================================================
class MealType(Enum):
    BREAKFAST = "breakfast"
    LUNCH = "lunch"
    DINNER = "dinner"


_MEAL_ORDER = {MealType.BREAKFAST: 0, MealType.LUNCH: 1, MealType.DINNER: 2}


class Weekday(Enum):
    MON = 0
    TUE = 1
    WED = 2
    THU = 3
    FRI = 4
    SAT = 5
    SUN = 6


class Location(Enum):
    HOME = "home"
    AWAY = "away"


class CookingAppliance(Enum):
    OVEN = "oven"
    STOVETOP = "stovetop"
    MICROWAVE = "microwave"
    AIRFRYER = "airfryer"
    NONE = "none"


class StorageOption(Enum):
    FRIDGE = "fridge"
    NO_FRIDGE = "no_fridge"


class ReheatOption(Enum):
    MICROWAVE = "microwave"
    OVEN = "oven"
    NONE = "none"


class IngredientCategory(Enum):
    PRODUCE = "produce"
    MEAT_FISH = "meat_fish"
    DAIRY = "dairy"
    GROCERY = "grocery"
    SPICE_CONDIMENT = "spice_condiment"
    FROZEN = "frozen"
    BAKERY = "bakery"
    OTHER = "other"


class Granularity(Enum):
    PER_MEAL = "per_meal"
    PER_DAY = "per_day"


# =========================================================================
# 3. Référentiel des ingrédients
# =========================================================================
@dataclass(frozen=True)
class PackagingUnit:                       # OPTIONNEL (opt-in A3)
    pack_size: Quantity
    price_per_pack: Optional[Money] = None
    label: Optional[str] = None


@dataclass(frozen=True)
class Ingredient:
    id: UUID
    name: str
    category: IngredientCategory
    default_unit: Unit
    is_staple: bool = False                # beurre, sel… : affiché restant, jamais "à manger"
    packaging: Optional[PackagingUnit] = None
    density_g_per_ml: Optional[Decimal] = None
    unit_price: Optional[Money] = None     # prix par unité par défaut (€/g, €/ml, €/pièce)
    notes: Optional[str] = None


# =========================================================================
# 4. Recettes, variantes & contraintes
# =========================================================================
@dataclass(frozen=True)
class MediaRef:
    id: UUID
    relative_path: str
    kind: str = "video"


@dataclass(frozen=True)
class RecipeConstraints:                   # tous optionnels ; None = inconnu = permissif (A7)
    required_equipment: frozenset = frozenset()
    requires_reheating: Optional[bool] = None
    requires_refrigeration: Optional[bool] = None
    can_be_eaten_cold: Optional[bool] = None
    is_transportable: Optional[bool] = None


@dataclass(frozen=True)
class RecipeIngredient:
    ingredient_id: UUID
    quantity: Quantity
    optional: bool = False
    note: Optional[str] = None


@dataclass(frozen=True)
class RecipeVariant:
    id: UUID
    label: str
    ingredients: tuple
    active_prep_time: Duration
    total_time: Duration
    servings_base: int = 1
    active_prep_time_override: Optional[Duration] = None
    shelf_life_days: Optional[int] = None
    rating: Optional[int] = None           # 1..5
    constraints: RecipeConstraints = RecipeConstraints()
    steps: tuple = ()
    video: Optional[MediaRef] = None
    notes: Optional[str] = None

    @property
    def effective_active_prep(self) -> Duration:
        return self.active_prep_time_override or self.active_prep_time


@dataclass(frozen=True)
class Recipe:
    id: UUID
    name: str
    variants: tuple
    default_variant_id: UUID
    is_favorite: bool = False
    is_archived: bool = False
    tags: frozenset = frozenset()
    is_built_in: bool = False              # recette fournie par l'app (« recette de base »)
    added_at: Optional[object] = None      # date d'ajout (création/import) ; tag système « Ajout récent »

    @property
    def active_variant(self) -> RecipeVariant:
        # variante par défaut ; à défaut, meilleure note (A6/A8)
        by_id = {v.id: v for v in self.variants}
        if self.default_variant_id in by_id:
            return by_id[self.default_variant_id]
        return max(self.variants, key=lambda v: (v.rating or 0))


# =========================================================================
# 5. Configuration & préférences
# =========================================================================
@dataclass(frozen=True)
class EquipmentProfile:
    home_cooking: frozenset               # frozenset[CookingAppliance]
    away_storage: StorageOption
    away_reheat: ReheatOption


@dataclass(frozen=True)
class SlotKey:
    day_offset: int
    meal: MealType


@dataclass(frozen=True)
class SlotTemplate:
    key: SlotKey
    is_active: bool = True
    location: Location = Location.HOME
    persons_override: Optional[int] = None


@dataclass(frozen=True)
class PrepTemplate:
    day_offset: int
    covers: tuple                          # tuple[SlotKey]
    label: Optional[str] = None


@dataclass(frozen=True)
class WeeklyTemplate:
    shopping_day: Weekday
    granularity: Granularity
    slots: tuple                           # tuple[SlotTemplate]
    prep_moments: tuple                    # tuple[PrepTemplate]
    leftover_slot: Optional[SlotKey] = None


@dataclass(frozen=True)
class GenerationWeights:                   # défauts fournis, configurables (A9)
    chaining: Decimal = Decimal("1.0")
    diversity: Decimal = Decimal("1.0")
    rating: Decimal = Decimal("0.5")       # borné (A8)
    waste: Decimal = Decimal("1.0")
    budget: Decimal = Decimal("0.0")


@dataclass(frozen=True)
class UserPreferences:
    default_persons: int = 1               # 1 personne/repas par défaut (A5)
    granularity: Granularity = Granularity.PER_MEAL
    anti_redundancy: bool = True
    weights: GenerationWeights = GenerationWeights()
    default_shelf_life_days: int = 3       # (A1)
    day_persons_override: dict = field(default_factory=dict)   # day_offset -> int
    budget_enabled: bool = False           # (A3)
    packaging_enabled: bool = False        # (A3)
    pantry_enabled: bool = False           # (A2)
    budget_limit: Optional[Money] = None
    currency: str = "EUR"
    variety: bool = True                   # True = tirage pondéré ; False = argmax déterministe


# =========================================================================
# 6. Timeline concrète
# =========================================================================
@dataclass(frozen=True)
class MealSlot:
    id: UUID
    date: date
    meal: MealType
    location: Location
    persons: int
    key: SlotKey
    is_leftover_slot: bool = False

    @property
    def order(self):
        return (self.date, _MEAL_ORDER[self.meal])


@dataclass(frozen=True)
class PrepMoment:
    id: UUID
    date: date
    covers_slot_ids: tuple


@dataclass(frozen=True)
class Timeline:
    week_start: date
    shopping_date: date
    meal_slots: tuple
    prep_moments: tuple

    def slot(self, slot_id: UUID) -> MealSlot:
        return next(s for s in self.meal_slots if s.id == slot_id)


# =========================================================================
# 7. Plan généré
# =========================================================================
@dataclass(frozen=True)
class CookedBatch:
    id: UUID
    prep_moment_id: UUID
    recipe_id: UUID
    variant_id: UUID
    total_servings: int
    cooked_date: date
    expiry_date: date


@dataclass(frozen=True)
class LeftoverDraw:
    batch_id: UUID
    servings: int


@dataclass(frozen=True)
class CookedFulfillment:
    batch_id: UUID
    servings: int


@dataclass(frozen=True)
class LeftoverFulfillment:
    draws: tuple                           # tuple[LeftoverDraw]


@dataclass(frozen=True)
class MealAssignment:
    meal_slot_id: UUID
    fulfillment: object                    # CookedFulfillment | LeftoverFulfillment


@dataclass(frozen=True)
class WeeklyPlan:
    id: UUID
    timeline: Timeline
    batches: tuple
    assignments: tuple
    generated_at: datetime
    seed: int
    warnings: tuple = ()

    def assignment_for(self, slot_id: UUID):
        return next((a for a in self.assignments if a.meal_slot_id == slot_id), None)


# =========================================================================
# 8. Restes & garde-manger
# =========================================================================
@dataclass(frozen=True)
class LeftoverPortion:
    source_batch_id: UUID
    recipe_id: UUID
    variant_id: UUID
    servings_remaining: int
    available_from: date
    expiry_date: date


@dataclass(frozen=True)
class IngredientRemainder:
    ingredient_id: UUID
    quantity: Quantity
    is_staple: bool


@dataclass(frozen=True)
class LeftoverInventory:
    portions: tuple
    ingredient_remainders: tuple


@dataclass(frozen=True)
class IngredientStock:
    ingredient_id: UUID
    quantity: Quantity
    expiry_date: Optional[date] = None     # None = non périssable (épices, conserves…)


@dataclass(frozen=True)
class Pantry:
    stock: tuple = ()

    def quantity_of(self, ingredient_id: UUID, on: Optional[date] = None):
        """Quantité disponible. Si `on` est fourni, une entrée périmée à cette
        date (expiry_date < on) est ignorée — elle ne doit plus être déduite
        des courses ni proposée pour cuisiner."""
        for s in self.stock:
            if s.ingredient_id != ingredient_id:
                continue
            if on is not None and s.expiry_date is not None and s.expiry_date < on:
                continue
            return s.quantity
        return None


# =========================================================================
# 9. Quantités, courses, budget
# =========================================================================
@dataclass(frozen=True)
class IngredientNeed:
    ingredient_id: UUID
    total_needed: Quantity
    contributing_batch_ids: tuple


@dataclass(frozen=True)
class ShoppingItem:
    ingredient_id: UUID
    name: str
    category: IngredientCategory
    needed: Quantity
    to_buy: Quantity
    packs_to_buy: Optional[int] = None
    surplus: Optional[Quantity] = None
    estimated_cost: Optional[Money] = None


@dataclass(frozen=True)
class ShoppingList:
    items: tuple
    generated_for_plan_id: UUID


@dataclass(frozen=True)
class Budget:
    total: Money
    by_category: dict
    limit: Optional[Money]
    is_within_limit: Optional[bool]


# =========================================================================
# 10. Prompt restes
# =========================================================================
@dataclass(frozen=True)
class RestesPromptRequest:
    leftovers: LeftoverInventory
    equipment: EquipmentProfile
    max_active_time: Optional[Duration] = None
    max_mental_load: Optional[str] = None


@dataclass(frozen=True)
class RestesPrompt:
    text: str


# =========================================================================
# 11. Racine d'export
# =========================================================================
@dataclass(frozen=True)
class ExportBundle:
    schema_version: int
    exported_at: datetime
    ingredients: tuple
    recipes: tuple
    template: WeeklyTemplate
    preferences: UserPreferences
    equipment: EquipmentProfile
    pantry: Optional[Pantry]
    plans: tuple


def new_id() -> UUID:
    return uuid4()
