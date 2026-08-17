import type { AgentTool } from "@earendil-works/pi-agent-core";
import { Type } from "@earendil-works/pi-ai";
import { createFoodCatalog, searchFoods } from "../domain/food-catalog.js";
import type {
  AgentPlanDraft,
  AgentReviewDraft,
  ChatRequest,
  MemoryProposal,
  PlanRequest,
  ReviewRequest,
} from "../domain/types.js";

const nutrientsSchema = Type.Object({
  kcal: Type.Number({ minimum: 0 }),
  proteinG: Type.Number({ minimum: 0 }),
  carbsG: Type.Number({ minimum: 0 }),
  fatG: Type.Number({ minimum: 0 }),
  fiberG: Type.Number({ minimum: 0 }),
});

const slots = Type.Union([
  Type.Literal("breakfast"),
  Type.Literal("lunch"),
  Type.Literal("dinner"),
  Type.Literal("snack"),
]);

export function createPlanTools(request: PlanRequest): {
  tools: AgentTool<any>[];
  getDraft: () => AgentPlanDraft | undefined;
} {
  const catalog = createFoodCatalog(request.pantry);
  let draft: AgentPlanDraft | undefined;
  const tools: AgentTool<any>[] = [
    tool("get_planning_context", "Read the user's planning constraints and pantry.", Type.Object({}), async () => ({
      profile: request.profile,
      pantry: request.pantry,
      memory: request.memory ?? null,
      recentSummary: request.recentSummary ?? null,
      date: request.date,
    })),
    tool(
      "search_foods",
      "Search the verified food catalog. A submitted plan may only use returned food IDs.",
      Type.Object({ query: Type.String(), limit: Type.Optional(Type.Integer({ minimum: 1, maximum: 20 })) }),
      async (args: { query: string; limit?: number }) =>
        searchFoods(catalog, args.query, args.limit ?? 8).map((food) => ({
          id: food.id,
          name: food.name,
          category: food.category,
          nutrientsPer100g: food.nutrientsPer100g,
          pantryItemId: food.pantryItemId ?? null,
          gramsAvailable: food.gramsAvailable ?? null,
        })),
    ),
    {
      name: "submit_plan",
      label: "Submit verified plan draft",
      description: "Submit the final plan. This does not save anything; the application recalculates all nutrition values.",
      parameters: Type.Object({
        meals: Type.Array(Type.Object({
          slot: slots,
          title: Type.String({ minLength: 1, maxLength: 80 }),
          items: Type.Array(Type.Object({
            foodId: Type.String({ minLength: 1 }),
            amountGrams: Type.Number({ exclusiveMinimum: 0, maximum: 1000 }),
            reason: Type.Optional(Type.String({ maxLength: 200 })),
          }), { minItems: 1, maxItems: 8 }),
        }), { minItems: 1, maxItems: 4 }),
        rationale: Type.String({ minLength: 1, maxLength: 1000 }),
        warnings: Type.Optional(Type.Array(Type.String({ maxLength: 300 }), { maxItems: 10 })),
      }),
      execute: async (_id, args) => {
        draft = args as AgentPlanDraft;
        return success("Plan draft accepted for deterministic validation.", { accepted: true }, true);
      },
    },
  ];
  return { tools, getDraft: () => draft };
}

export function createReviewTools(request: ReviewRequest, metrics: unknown): {
  tools: AgentTool<any>[];
  getDraft: () => AgentReviewDraft | undefined;
} {
  let draft: AgentReviewDraft | undefined;
  const tools: AgentTool<any>[] = [
    tool("get_day_comparison", "Read deterministic plan-versus-actual metrics.", Type.Object({}), async () => ({
      metrics,
      plan: request.plan,
      actual: request.actual,
      memory: request.memory ?? null,
    })),
    {
      name: "submit_review",
      label: "Submit daily review narrative",
      description: "Submit a concise, non-judgmental review without changing records.",
      parameters: Type.Object({
        summary: Type.String({ minLength: 1, maxLength: 1000 }),
        wins: Type.Array(Type.String({ maxLength: 300 }), { maxItems: 5 }),
        adjustments: Type.Array(Type.String({ maxLength: 300 }), { maxItems: 5 }),
      }),
      execute: async (_id, args) => {
        draft = args as AgentReviewDraft;
        return success("Review accepted.", { accepted: true }, true);
      },
    },
  ];
  return { tools, getDraft: () => draft };
}

export function createChatTools(request: ChatRequest): {
  tools: AgentTool<any>[];
  proposals: MemoryProposal[];
} {
  const proposals: MemoryProposal[] = [];
  const tools: AgentTool<any>[] = [
    tool("get_user_context", "Read the context explicitly shared for this chat request.", Type.Object({}), async () => request.context),
    {
      name: "propose_memory_update",
      label: "Propose a memory update",
      description: "Propose a durable fact. It is not saved until the user confirms it in the app.",
      parameters: Type.Object({
        kind: Type.Union([
          Type.Literal("preference"),
          Type.Literal("avoidance"),
          Type.Literal("allergy"),
          Type.Literal("goal"),
          Type.Literal("note"),
        ]),
        value: Type.String({ minLength: 1, maxLength: 300 }),
        reason: Type.String({ minLength: 1, maxLength: 300 }),
      }),
      execute: async (_id, args) => {
        proposals.push(args as MemoryProposal);
        return success("Memory proposal queued for user confirmation.", { queued: true });
      },
    },
  ];
  return { tools, proposals };
}

export interface LabelDraft {
  productName?: string;
  basis: "per100g" | "perServing";
  servingSizeG?: number;
  energyKj?: number;
  energyKcal?: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  fiberG?: number;
  confidence: number;
  rawText?: string;
}

export function createLabelTools(): {
  tools: AgentTool<any>[];
  getDraft: () => LabelDraft | undefined;
} {
  let draft: LabelDraft | undefined;
  const tools: AgentTool<any>[] = [{
    name: "submit_nutrition_label",
    label: "Submit parsed nutrition label",
    description: "Submit only values visibly supported by the label image.",
    parameters: Type.Object({
      productName: Type.Optional(Type.String({ maxLength: 200 })),
      basis: Type.Union([Type.Literal("per100g"), Type.Literal("perServing")]),
      servingSizeG: Type.Optional(Type.Number({ exclusiveMinimum: 0, maximum: 5000 })),
      energyKj: Type.Optional(Type.Number({ minimum: 0 })),
      energyKcal: Type.Optional(Type.Number({ minimum: 0 })),
      proteinG: Type.Number({ minimum: 0 }),
      carbsG: Type.Number({ minimum: 0 }),
      fatG: Type.Number({ minimum: 0 }),
      fiberG: Type.Optional(Type.Number({ minimum: 0 })),
      confidence: Type.Number({ minimum: 0, maximum: 1 }),
      rawText: Type.Optional(Type.String({ maxLength: 4000 })),
    }),
    execute: async (_id, args) => {
      draft = args as LabelDraft;
      return success("Label values accepted for validation.", { accepted: true }, true);
    },
  }];
  return { tools, getDraft: () => draft };
}

function tool<T>(
  name: string,
  description: string,
  parameters: ReturnType<typeof Type.Object>,
  execute: (args: T) => Promise<unknown>,
): AgentTool<any> {
  return {
    name,
    label: name,
    description,
    parameters,
    execute: async (_id, args) => success(JSON.stringify(await execute(args as T)), {}),
  };
}

function success(text: string, details: unknown, terminate = false) {
  return { content: [{ type: "text" as const, text }], details, ...(terminate ? { terminate: true } : {}) };
}

