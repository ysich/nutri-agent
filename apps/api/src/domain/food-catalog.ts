import { normalizeNutrients } from "./nutrition.js";
import type { FoodDefinition, PantryItem } from "./types.js";

const BASE_FOODS: FoodDefinition[] = [
  food("egg", "鸡蛋", ["egg"], "protein", 143, 12.6, 0.7, 9.5, 0),
  food("chicken-breast", "鸡胸肉", ["chicken breast"], "protein", 165, 31, 0, 3.6, 0),
  food("tofu", "北豆腐", ["tofu"], "protein", 116, 12.2, 3.3, 7.1, 1.1),
  food("salmon", "三文鱼", ["salmon"], "protein", 208, 20, 0, 13, 0),
  food("rice-cooked", "熟米饭", ["rice", "米饭"], "carb", 130, 2.4, 28.2, 0.3, 0.4),
  food("oats", "燕麦片", ["oats", "燕麦"], "carb", 379, 13.2, 67.7, 6.5, 10.1),
  food("sweet-potato", "红薯", ["sweet potato"], "carb", 86, 1.6, 20.1, 0.1, 3),
  food("broccoli", "西兰花", ["broccoli"], "vegetable", 35, 2.4, 7.2, 0.4, 3.3),
  food("spinach", "菠菜", ["spinach"], "vegetable", 23, 2.9, 3.6, 0.4, 2.2),
  food("tomato", "番茄", ["tomato", "西红柿"], "vegetable", 18, 0.9, 3.9, 0.2, 1.2),
  food("banana", "香蕉", ["banana"], "fruit", 89, 1.1, 22.8, 0.3, 2.6),
  food("apple", "苹果", ["apple"], "fruit", 52, 0.3, 13.8, 0.2, 2.4),
  food("milk", "牛奶", ["milk"], "dairy", 61, 3.2, 4.8, 3.3, 0),
  food("yogurt", "原味酸奶", ["yogurt", "酸奶"], "dairy", 63, 5.3, 7, 1.6, 0),
  food("olive-oil", "橄榄油", ["olive oil"], "fat", 884, 0, 0, 100, 0),
];

export function createFoodCatalog(pantry: PantryItem[]): FoodDefinition[] {
  const custom = pantry
    .filter((item) => (item.nutritionPer100g?.kcal ?? 0) > 0)
    .map<FoodDefinition>((item) => {
      const gramsAvailable = availableGrams(item);
      return {
        id: `pantry:${item.id}`,
        name: item.name,
        aliases: [],
        category: inferCategory(item.name),
        nutrientsPer100g: normalizeNutrients(item.nutritionPer100g),
        pantryItemId: item.id,
        ...(gramsAvailable === undefined ? {} : { gramsAvailable }),
      };
    });

  const customNames = new Set(custom.map((item) => item.name.toLocaleLowerCase()));
  return [...custom, ...BASE_FOODS.filter((item) => !customNames.has(item.name.toLocaleLowerCase()))];
}

export function searchFoods(catalog: FoodDefinition[], query: string, limit = 8): FoodDefinition[] {
  const normalized = query.trim().toLocaleLowerCase();
  if (!normalized) return catalog.slice(0, limit);
  return catalog
    .filter((item) => [item.name, ...item.aliases].some((name) => name.toLocaleLowerCase().includes(normalized)))
    .slice(0, limit);
}

function food(
  id: string,
  name: string,
  aliases: string[],
  category: FoodDefinition["category"],
  kcal: number,
  proteinG: number,
  carbsG: number,
  fatG: number,
  fiberG: number,
): FoodDefinition {
  return { id, name, aliases, category, nutrientsPer100g: { kcal, proteinG, carbsG, fatG, fiberG } };
}

function availableGrams(item: PantryItem): number | undefined {
  if (item.gramsAvailable !== undefined) return Math.max(0, item.gramsAvailable);
  if (item.unit.toLocaleLowerCase() === "g") return Math.max(0, item.amount);
  if (item.unit.toLocaleLowerCase() === "kg") return Math.max(0, item.amount * 1000);
  return undefined;
}

function inferCategory(name: string): FoodDefinition["category"] {
  const value = name.toLocaleLowerCase();
  if (/肉|鱼|虾|蛋|豆腐|chicken|beef|pork|fish|egg|tofu/.test(value)) return "protein";
  if (/饭|米|面|麦|薯|rice|noodle|oat|potato/.test(value)) return "carb";
  if (/奶|乳|milk|yogurt|cheese/.test(value)) return "dairy";
  if (/果|蕉|梨|apple|banana|orange|fruit/.test(value)) return "fruit";
  if (/油|坚果|oil|nut/.test(value)) return "fat";
  if (/菜|瓜|茄|豆角|broccoli|spinach|tomato|vegetable/.test(value)) return "vegetable";
  return "other";
}
