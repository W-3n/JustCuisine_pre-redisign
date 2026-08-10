"""
JustCuisine — BudgetCalculator (module métier, OPT-IN A3).

Inerte si budget désactivé. Sinon valorise la liste de courses (prix × packs)
et indique si l'on tient la limite. Le rôle "contrainte amont" est porté par
scoring.budget_penalty (aucun couplage circulaire).
"""
from __future__ import annotations

from decimal import Decimal

from .domain import Budget, Money


class BudgetCalculator:
    def compute(self, shopping_list, prefs):
        if not prefs.budget_enabled:
            return None
        priced = [it for it in shopping_list.items if it.estimated_cost is not None]
        total = Money(Decimal(0), prefs.currency)
        by_cat = {}
        for it in priced:
            total = total + it.estimated_cost
            by_cat[it.category] = by_cat.get(it.category, Money(Decimal(0), prefs.currency)) + it.estimated_cost
        within = None
        if prefs.budget_limit is not None:
            within = total.amount <= prefs.budget_limit.amount
        return Budget(total, by_cat, prefs.budget_limit, within)
