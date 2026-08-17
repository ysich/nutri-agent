import type { Nutrients } from "./types.js";

export const ZERO_NUTRIENTS: Nutrients = Object.freeze({
  kcal: 0,
  proteinG: 0,
  carbsG: 0,
  fatG: 0,
  fiberG: 0,
});

export function round(value: number, digits = 1): number {
  const factor = 10 ** digits;
  return Math.round((value + Number.EPSILON) * factor) / factor;
}

export function normalizeNutrients(value: Partial<Nutrients> | undefined): Nutrients {
  return {
    kcal: finite(value?.kcal),
    proteinG: finite(value?.proteinG),
    carbsG: finite(value?.carbsG),
    fatG: finite(value?.fatG),
    fiberG: finite(value?.fiberG),
  };
}

export function addNutrients(values: readonly Nutrients[]): Nutrients {
  return values.reduce<Nutrients>(
    (sum, item) => ({
      kcal: sum.kcal + item.kcal,
      proteinG: sum.proteinG + item.proteinG,
      carbsG: sum.carbsG + item.carbsG,
      fatG: sum.fatG + item.fatG,
      fiberG: sum.fiberG + item.fiberG,
    }),
    { ...ZERO_NUTRIENTS },
  );
}

export function subtractNutrients(actual: Nutrients, planned: Nutrients): Nutrients {
  return mapNutrients({
    kcal: actual.kcal - planned.kcal,
    proteinG: actual.proteinG - planned.proteinG,
    carbsG: actual.carbsG - planned.carbsG,
    fatG: actual.fatG - planned.fatG,
    fiberG: actual.fiberG - planned.fiberG,
  });
}

export function nutrientsForGrams(per100g: Nutrients, grams: number): Nutrients {
  const ratio = Math.max(0, finite(grams)) / 100;
  return mapNutrients({
    kcal: per100g.kcal * ratio,
    proteinG: per100g.proteinG * ratio,
    carbsG: per100g.carbsG * ratio,
    fatG: per100g.fatG * ratio,
    fiberG: per100g.fiberG * ratio,
  });
}

export function mapNutrients(value: Nutrients): Nutrients {
  return {
    kcal: round(value.kcal),
    proteinG: round(value.proteinG),
    carbsG: round(value.carbsG),
    fatG: round(value.fatG),
    fiberG: round(value.fiberG),
  };
}

function finite(value: number | undefined): number {
  return Number.isFinite(value) ? Math.max(0, value ?? 0) : 0;
}

