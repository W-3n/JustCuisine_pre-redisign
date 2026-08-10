"""
JustCuisine — Représentation de CONSTRUCTION du plan (mutable, interne).

Le plan final (WeeklyPlan) est immuable (Étape 3). Mais pendant la génération
et la passe de restes, on a besoin de muter (étendre un batch, ajouter des
portions). On isole cette mutabilité dans un DRAFT interne, converti en
WeeklyPlan immuable par le coordinateur (finalize).
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, datetime
from uuid import UUID

from .domain import CookedBatch, RecipeVariant, Timeline, WeeklyPlan, new_id


@dataclass
class DraftBatch:
    id: UUID
    prep_moment_id: UUID
    recipe_id: UUID
    variant: RecipeVariant
    total_servings: int
    cooked_date: date
    expiry_date: date
    slot_ids: list = field(default_factory=list)


@dataclass
class PlanDraft:
    timeline: Timeline
    seed: int
    batches: list = field(default_factory=list)
    assignments: list = field(default_factory=list)   # MealAssignment
    warnings: list = field(default_factory=list)

    def finalize(self) -> WeeklyPlan:
        frozen_batches = tuple(
            CookedBatch(
                id=b.id, prep_moment_id=b.prep_moment_id, recipe_id=b.recipe_id,
                variant_id=b.variant.id, total_servings=b.total_servings,
                cooked_date=b.cooked_date, expiry_date=b.expiry_date,
            )
            for b in self.batches
        )
        return WeeklyPlan(
            id=new_id(), timeline=self.timeline, batches=frozen_batches,
            assignments=tuple(self.assignments), generated_at=datetime(2026, 1, 1),
            seed=self.seed, warnings=tuple(self.warnings),
        )
