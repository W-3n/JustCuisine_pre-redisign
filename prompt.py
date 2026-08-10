"""
JustCuisine — RestesPromptGenerator (module métier).

AUCUN LLM embarqué. Formate un prompt prêt à copier pour un LLM externe,
à partir des restes + équipement + limites de temps/charge mentale.
"""
from __future__ import annotations

from .domain import RestesPrompt, RestesPromptRequest


class RestesPromptGenerator:
    def __init__(self, catalog):
        self.catalog = catalog

    def build(self, request: RestesPromptRequest) -> RestesPrompt:
        inv = request.leftovers
        eq = request.equipment
        lines = [
            "Tu es un chef cuisinier. Propose UNE recette simple qui utilise "
            "au maximum les restes ci-dessous, en minimisant les achats.",
            "",
            "RESTES À ÉCOULER :",
        ]
        if inv.portions:
            for p in inv.portions:
                r = self.catalog.recipe(p.recipe_id)
                lines.append(
                    f"- {p.servings_remaining} portion(s) de « {r.name} » "
                    f"(à consommer avant le {p.expiry_date})")
        else:
            lines.append("- (aucun plat en reste)")

        if inv.ingredient_remainders:
            lines += ["", "INGRÉDIENTS DE BASE DISPONIBLES (pas impératif de les écouler) :"]
            for rem in inv.ingredient_remainders:
                ing = self.catalog.ingredient(rem.ingredient_id)
                lines.append(f"- {ing.name} : {rem.quantity}")

        lines += [
            "",
            "CONTRAINTES D'ÉQUIPEMENT :",
            f"- Cuisine (maison) : {', '.join(a.value for a in eq.home_cooking) or 'aucune'}",
            f"- Stockage sur le lieu de repas : {eq.away_storage.value}",
            f"- Réchauffage sur le lieu de repas : {eq.away_reheat.value}",
        ]
        if request.max_active_time is not None:
            lines.append(f"- Temps de préparation ACTIF maximum : {request.max_active_time}")
        if request.max_mental_load is not None:
            lines.append(f"- Charge mentale souhaitée : {request.max_mental_load}")

        lines += [
            "",
            "RÉPONDS avec : un titre, la liste des ingrédients complémentaires "
            "strictement nécessaires, puis des étapes courtes et numérotées.",
        ]
        return RestesPrompt("\n".join(lines))
