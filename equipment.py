"""
JustCuisine — EquipmentFilter (module métier).

Détermine l'éligibilité d'une variante pour un créneau donné.
Logique PERMISSIVE / opt-out (A7) : on n'exclut que sur incompatibilité EXPLICITE.
Gère d'un seul endroit : matériel de cuisine, repas froids, repas transportables.
"""
from __future__ import annotations

from .domain import (
    EquipmentProfile, Location, MealSlot, RecipeVariant, ReheatOption, StorageOption,
)


class EquipmentFilter:
    def is_eligible(self, variant: RecipeVariant, slot: MealSlot, equipment: EquipmentProfile) -> bool:
        c = variant.constraints

        # (a) Équipement de cuisine requis (maison)
        if c.required_equipment and not c.required_equipment.issubset(equipment.home_cooking):
            return False

        # (b) Contraintes du lieu de repas : seulement si AWAY
        if slot.location == Location.AWAY:
            # stockage
            if c.requires_refrigeration is True and equipment.away_storage == StorageOption.NO_FRIDGE:
                return False
            # réchauffage -> repas froids
            if equipment.away_reheat == ReheatOption.NONE:
                if c.requires_reheating is True:
                    return False
                if c.can_be_eaten_cold is False:
                    return False
                # None (inconnu) => permissif (A7)
            # transportabilité
            if c.is_transportable is False:
                return False

        return True

    def eligible_by_slot(self, catalog, timeline, equipment):
        """dict[slot_id -> list[(recipe, active_variant)]]."""
        result = {}
        recipes = catalog.active_recipes()
        for slot in timeline.meal_slots:
            if slot.is_leftover_slot:
                continue  # les créneaux de restes ne cuisinent pas de plat frais
            pool = []
            for r in recipes:
                v = r.active_variant
                if self.is_eligible(v, slot, equipment):
                    pool.append((r, v))
            result[slot.id] = pool
        return result
