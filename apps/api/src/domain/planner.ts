import { createFoodCatalog } from "./food-catalog.js";
import { addNutrients, mapNutrients, nutrientsForGrams, round } from "./nutrition.js";
import type {
  AgentPlanDraft,
  DailyPlan,
  FoodDefinition,
  MealSlot,
  PlanRequest,
  PlannedFood,
  PlannedMeal,
} from "./types.js";

const BLUEPRINTS: Array<{
  slot: MealSlot;
  title: string;
  targetShare: number;
  categories: FoodDefinition["category"][];
}> = [
  { slot: "breakfast", title: "早餐", targetShare: 0.25, categories: ["carb", "protein", "dairy", "fruit"] },
  { slot: "lunch", title: "午餐", targetShare: 0.35, categories: ["carb", "protein", "vegetable"] },
  { slot: "dinner", title: "晚餐", targetShare: 0.3, categories: ["carb", "protein", "vegetable"] },
  { slot: "snack", title: "加餐", targetShare: 0.1, categories: ["fruit", "dairy"] },
];

export function createFallbackPlan(request: PlanRequest): DailyPlan {
  const catalog = allowedCatalog(request);
  const warnings: string[] = [];
  if (request.pantry.length === 0) warnings.push("没有提供家庭食材，计划使用了基础食品目录。");
  if (catalog.length === 0) throw new Error("没有满足过敏与忌口条件的可用食品");

  const remaining = new Map(catalog.map((food) => [food.id, food.gramsAvailable ?? Number.POSITIVE_INFINITY]));
  const meals = BLUEPRINTS.map((blueprint) =>
    buildMeal(request, catalog, remaining, blueprint.slot, blueprint.title, blueprint.targetShare, blueprint.categories),
  );
  const nutrients = mapNutrients(addNutrients(meals.map((meal) => meal.nutrients)));
  const distance = Math.abs(nutrients.kcal - request.profile.targetKcal) / Math.max(1, request.profile.targetKcal);
  if (distance > 0.15) warnings.push("当前食材无法很好贴合热量目标，请调整份量或补充食材。");

  return {
    id: `plan:${request.date}`,
    date: request.date,
    targetKcal: request.profile.targetKcal,
    meals,
    nutrients,
    rationale: "优先使用带营养数据的家庭食材，并按早餐 25%、午餐 35%、晚餐 30%、加餐 10% 分配。",
    warnings,
  };
}

export function materializeAgentPlan(request: PlanRequest, draft: AgentPlanDraft): DailyPlan {
  const catalog = allowedCatalog(request);
  const byId = new Map(catalog.map((food) => [food.id, food]));
  const warnings = [...(draft.warnings ?? [])];
  const seenSlots = new Set<MealSlot>();
  const meals: PlannedMeal[] = [];

  for (const [mealIndex, candidate] of draft.meals.entries()) {
    if (seenSlots.has(candidate.slot)) {
      warnings.push(`忽略了重复餐次：${candidate.slot}`);
      continue;
    }
    seenSlots.add(candidate.slot);
    const items: PlannedFood[] = [];
    for (const [itemIndex, item] of candidate.items.entries()) {
      const food = byId.get(item.foodId);
      if (!food) {
        warnings.push(`忽略了未知食品：${item.foodId}`);
        continue;
      }
      const requestedGrams = clamp(round(item.amountGrams, 0), 1, 1000);
      const grams = food.gramsAvailable === undefined ? requestedGrams : Math.min(requestedGrams, food.gramsAvailable);
      if (grams < requestedGrams) warnings.push(`${food.name} 已按库存从 ${requestedGrams}g 调整为 ${grams}g。`);
      items.push(toPlannedFood(request.date, candidate.slot, itemIndex, food, grams, item.reason));
    }
    if (items.length === 0) continue;
    meals.push({
      id: `meal:${request.date}:${candidate.slot}:${mealIndex}`,
      slot: candidate.slot,
      title: candidate.title,
      items,
      nutrients: mapNutrients(addNutrients(items.map((item) => item.nutrients))),
    });
  }

  if (meals.length === 0) throw new Error("Agent 没有提交任何可验证的食品");
  return {
    id: `plan:${request.date}`,
    date: request.date,
    targetKcal: request.profile.targetKcal,
    meals,
    nutrients: mapNutrients(addNutrients(meals.map((meal) => meal.nutrients))),
    rationale: draft.rationale,
    warnings,
  };
}

function buildMeal(
  request: PlanRequest,
  catalog: FoodDefinition[],
  remaining: Map<string, number>,
  slot: MealSlot,
  title: string,
  targetShare: number,
  categories: FoodDefinition["category"][],
): PlannedMeal {
  const target = request.profile.targetKcal * targetShare;
  const selected: FoodDefinition[] = [];
  for (const category of categories) {
    const options = catalog.filter((food) => food.category === category && (remaining.get(food.id) ?? 0) > 0);
    const pantryFirst = options.find((food) => food.pantryItemId !== undefined) ?? options[0];
    if (pantryFirst && !selected.some((food) => food.id === pantryFirst.id)) selected.push(pantryFirst);
  }
  if (selected.length === 0) selected.push(catalog[0]!);

  const items = selected.flatMap((food, index) => {
    const desiredKcal = target / selected.length;
    const desiredGrams = (desiredKcal / Math.max(1, food.nutrientsPer100g.kcal)) * 100;
    const remainingGrams = remaining.get(food.id) ?? Number.POSITIVE_INFINITY;
    const grams = Math.min(clamp(round(desiredGrams, 0), food.category === "fat" ? 5 : 20, 350), remainingGrams);
    remaining.set(food.id, remainingGrams - grams);
    return grams > 0 ? [toPlannedFood(request.date, slot, index, food, grams)] : [];
  });

  return {
    id: `meal:${request.date}:${slot}`,
    slot,
    title,
    items,
    nutrients: mapNutrients(addNutrients(items.map((item) => item.nutrients))),
  };
}

function toPlannedFood(
  date: string,
  slot: MealSlot,
  index: number,
  food: FoodDefinition,
  amountGrams: number,
  reason?: string,
): PlannedFood {
  return {
    id: `planned:${date}:${slot}:${index}`,
    foodId: food.id,
    name: food.name,
    amountGrams,
    nutrients: nutrientsForGrams(food.nutrientsPer100g, amountGrams),
    ...(food.pantryItemId === undefined ? {} : { pantryItemId: food.pantryItemId }),
    ...(reason === undefined ? {} : { reason }),
  };
}

function allowedCatalog(request: PlanRequest): FoodDefinition[] {
  const blocked = [
    ...request.profile.allergies,
    ...request.profile.dislikes,
    ...(request.memory?.avoidances ?? []),
  ].map((value) => value.trim().toLocaleLowerCase()).filter(Boolean);
  return createFoodCatalog(request.pantry).filter((food) => {
    const searchable = [food.name, ...food.aliases].join(" ").toLocaleLowerCase();
    return !blocked.some((term) => searchable.includes(term));
  });
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

