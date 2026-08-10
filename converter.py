"""
JustCuisine — UnitConverter (module métier).

SEUL endroit où vivent les conversions d'unités (zéro duplication).
Convertit à l'intérieur d'une même Dimension ; masse<->volume via densité ;
refuse (signale) toute conversion incompatible.
"""
from __future__ import annotations

from decimal import Decimal

from .domain import Dimension, Quantity, Unit


class IncompatibleUnitsError(Exception):
    pass


class UnitConverter:
    def convert(self, q: Quantity, to_unit: Unit, density_g_per_ml: Decimal = None) -> Quantity:
        if q.unit == to_unit:
            return q
        if q.unit.dimension == to_unit.dimension:
            base = q.value * q.unit.to_base_factor          # -> unité de base
            return Quantity(base / to_unit.to_base_factor, to_unit)

        # Conversion croisée masse <-> volume via densité (g/ml)
        dims = {q.unit.dimension, to_unit.dimension}
        if density_g_per_ml is not None and dims == {Dimension.MASS, Dimension.VOLUME}:
            base = q.value * q.unit.to_base_factor
            if q.unit.dimension == Dimension.MASS:           # g -> ml
                base_ml = base / Decimal(density_g_per_ml)
                return Quantity(base_ml / to_unit.to_base_factor, to_unit)
            else:                                            # ml -> g
                base_g = base * Decimal(density_g_per_ml)
                return Quantity(base_g / to_unit.to_base_factor, to_unit)

        raise IncompatibleUnitsError(
            f"Conversion impossible {q.unit.symbol} -> {to_unit.symbol} "
            f"(dimensions {q.unit.dimension.value}/{to_unit.dimension.value})"
        )

    def add(self, a: Quantity, b: Quantity, density_g_per_ml: Decimal = None) -> Quantity:
        b2 = self.convert(b, a.unit, density_g_per_ml)
        return Quantity(a.value + b2.value, a.unit)

    def subtract_floor0(self, a: Quantity, b: Quantity, density_g_per_ml: Decimal = None) -> Quantity:
        """a - b, borné à 0 (besoin net après stock)."""
        if b is None:
            return a
        b2 = self.convert(b, a.unit, density_g_per_ml)
        return Quantity(max(Decimal(0), a.value - b2.value), a.unit)
