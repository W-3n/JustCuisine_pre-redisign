"""
JustCuisine — Moteur métier (prototype Python).

Package PUR (aucune dépendance externe, aucune I/O, aucun framework UI).
Miroir de ce que sera le Swift Package `JustCuisineKit`.

Point d'entrée principal : PlanningCoordinator (couche application).
"""
from .coordinator import PlanningCoordinator, WeeklyPlanResult
from .converter import UnitConverter, IncompatibleUnitsError
from .equipment import EquipmentFilter
from .generator import MenuGenerator
from .leftovers import LeftoverManager
from .pantry_roller import PantryRoller, PantryRollResult
from .ports import InMemoryCatalog, SeededRandom, FixedClock
from .quantities import QuantityCalculator
from .sample_data import build_sample
from .scoring import Scorer
from .shopping import ShoppingListBuilder
from .timeline_builder import TimelineBuilder

__all__ = [
    "PlanningCoordinator", "WeeklyPlanResult", "UnitConverter", "IncompatibleUnitsError",
    "EquipmentFilter", "MenuGenerator", "LeftoverManager", "PantryRoller", "PantryRollResult",
    "InMemoryCatalog",
    "SeededRandom", "FixedClock", "QuantityCalculator", "Scorer",
    "ShoppingListBuilder", "TimelineBuilder", "build_sample",
]
