"""
JustCuisine — TimelineBuilder (module métier).

Instancie un WeeklyTemplate (récurrent) en une Timeline concrète datée.
Gère la SEMAINE GLISSANTE (ancre = jour de courses) et la résolution du
nombre de personnes (override créneau > override jour > défaut global, A5).
"""
from __future__ import annotations

from datetime import date, timedelta

from .domain import (
    MealSlot, PrepMoment, SlotTemplate, Timeline, UserPreferences, WeeklyTemplate,
    new_id,
)


class TimelineBuilder:
    def build(self, template: WeeklyTemplate, week_anchor: date, prefs: UserPreferences) -> Timeline:
        shopping_date = self._first_on_or_after(week_anchor, template.shopping_day.value)

        # Créneaux repas
        slots = []
        key_to_slot = {}
        for st in template.slots:
            if not st.is_active:
                continue
            d = shopping_date + timedelta(days=st.key.day_offset)
            persons = self._resolve_persons(st, prefs)
            is_leftover = (template.leftover_slot is not None and st.key == template.leftover_slot)
            slot = MealSlot(
                id=new_id(), date=d, meal=st.key.meal, location=st.location,
                persons=persons, key=st.key, is_leftover_slot=is_leftover,
            )
            slots.append(slot)
            key_to_slot[st.key] = slot

        # Moments de préparation (n'alimentent PAS les créneaux de restes)
        preps = []
        for pt in template.prep_moments:
            d = shopping_date + timedelta(days=pt.day_offset)
            covered = tuple(
                key_to_slot[k].id for k in pt.covers
                if k in key_to_slot and not key_to_slot[k].is_leftover_slot
            )
            preps.append(PrepMoment(id=new_id(), date=d, covers_slot_ids=covered))

        return Timeline(
            week_start=week_anchor, shopping_date=shopping_date,
            meal_slots=tuple(slots), prep_moments=tuple(preps),
        )

    # ------------------------------------------------------------------ #
    @staticmethod
    def _first_on_or_after(anchor: date, weekday_value: int) -> date:
        delta = (weekday_value - anchor.weekday()) % 7
        return anchor + timedelta(days=delta)

    @staticmethod
    def _resolve_persons(st: SlotTemplate, prefs: UserPreferences) -> int:
        if st.persons_override is not None:
            return st.persons_override
        if st.key.day_offset in prefs.day_persons_override:
            return prefs.day_persons_override[st.key.day_offset]
        return prefs.default_persons
