import { addNutrients, mapNutrients, subtractNutrients } from "./nutrition.js";
import type { AgentReviewDraft, DailyReview, ReviewRequest } from "./types.js";

export function createReview(request: ReviewRequest, narrative?: AgentReviewDraft): DailyReview {
  const plannedItems = request.plan.meals.flatMap((meal) => meal.items);
  const plannedIds = new Set(plannedItems.map((item) => item.id));
  const completedIds = new Set(
    request.actual
      .map((item) => item.plannedItemId)
      .filter((id): id is string => id !== undefined && plannedIds.has(id)),
  );
  const completed = plannedItems.filter((item) => completedIds.has(item.id));
  const missed = plannedItems.filter((item) => !completedIds.has(item.id));
  const extras = request.actual.filter((item) => item.plannedItemId === undefined || !plannedIds.has(item.plannedItemId));
  const actual = mapNutrients(addNutrients(request.actual.map((item) => item.nutrients)));
  const adherenceRate = plannedItems.length === 0 ? 0 : Math.round((completed.length / plannedItems.length) * 100);
  const delta = subtractNutrients(actual, request.plan.nutrients);
  const fallback = fallbackNarrative(adherenceRate, delta.kcal, extras.length, missed.length);

  return {
    adherenceRate,
    planned: request.plan.nutrients,
    actual,
    delta,
    completed,
    missed,
    extras,
    summary: narrative?.summary ?? fallback.summary,
    wins: narrative?.wins ?? fallback.wins,
    adjustments: narrative?.adjustments ?? fallback.adjustments,
  };
}

function fallbackNarrative(adherenceRate: number, kcalDelta: number, extraCount: number, missedCount: number): AgentReviewDraft {
  const direction = kcalDelta > 0 ? `高出计划 ${Math.abs(kcalDelta)} kcal` : `低于计划 ${Math.abs(kcalDelta)} kcal`;
  const summary = `今天完成了 ${adherenceRate}% 的计划，实际摄入${direction}；计划外记录 ${extraCount} 项。`;
  const wins = adherenceRate >= 70 ? ["大部分计划项目已经完成。"] : ["完成了记录，这为明天调整计划提供了可靠依据。"];
  const adjustments: string[] = [];
  if (extraCount > 0) adjustments.push("明天可以为容易出现的计划外食物预留热量空间。");
  if (missedCount > 0) adjustments.push("检查未完成项目是否份量过大、准备不便或不符合口味。");
  if (Math.abs(kcalDelta) > 250) adjustments.push("热量偏差较大，优先核对份量和营养标签，不做惩罚性补偿。");
  if (adjustments.length === 0) adjustments.push("保持当前节奏，并继续按实际份量记录。");
  return { summary, wins, adjustments };
}

