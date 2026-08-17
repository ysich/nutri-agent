import { createChatTools, createLabelTools, createPlanTools, createReviewTools, type LabelDraft } from "./agent/tools.js";
import { isAgentEnabled, runAgent } from "./agent/runtime.js";
import { mapNutrients, round } from "./domain/nutrition.js";
import { createFallbackPlan, materializeAgentPlan } from "./domain/planner.js";
import { createReview } from "./domain/reviewer.js";
import type {
  ChatRequest,
  LabelRequest,
  NutritionLabel,
  PlanRequest,
  ReviewRequest,
} from "./domain/types.js";

const BASE_SYSTEM_PROMPT = `你是一名谨慎、友善的饮食记录助手。你不是医生，不诊断疾病，不建议极端节食，也不使用羞耻或惩罚性语言。
只使用本次请求提供的上下文和工具。热量、宏量营养和计划完成率由程序计算，你不得编造或覆盖这些数值。
涉及过敏、孕期、疾病或进食障碍风险时，明确建议咨询合格专业人士。`;

export class AgentService {
  health() {
    return { ok: true, service: "nutri-agent-api", agentEnabled: isAgentEnabled(), timestamp: new Date().toISOString() };
  }

  async plan(request: PlanRequest) {
    validatePlanRequest(request);
    if (!isAgentEnabled()) return { mode: "fallback" as const, plan: createFallbackPlan(request) };

    try {
      const { tools, getDraft } = createPlanTools(request);
      const result = await runAgent({
        systemPrompt: `${BASE_SYSTEM_PROMPT}\n你的任务是根据家庭现有食材制定一天计划。必须查询工具中的可验证食品，并最终调用 submit_plan。`,
        prompt: "请为今天生成一份现实、容易执行的饮食计划。优先消耗临期和已有食材，严格避开过敏与忌口。",
        tools,
      });
      const draft = getDraft();
      if (!draft) throw new Error("Agent did not submit a plan");
      return { mode: "agent" as const, model: result.model, plan: materializeAgentPlan(request, draft) };
    } catch (error) {
      const plan = createFallbackPlan(request);
      plan.warnings.push(`Agent 暂不可用，已使用确定性计划：${safeError(error)}`);
      return { mode: "fallback" as const, plan };
    }
  }

  async review(request: ReviewRequest) {
    validateReviewRequest(request);
    const metrics = createReview(request);
    if (!isAgentEnabled()) return { mode: "fallback" as const, review: metrics };

    try {
      const { tools, getDraft } = createReviewTools(request, metrics);
      const result = await runAgent({
        systemPrompt: `${BASE_SYSTEM_PROMPT}\n你的任务是解释程序已经算好的计划与实际差异。必须调用 submit_review，语言简洁、具体且不评判。`,
        prompt: "请总结今天哪些按计划完成、哪些未完成、哪些是计划外，并给出最多三条明天可执行的调整。",
        tools,
      });
      const draft = getDraft();
      if (!draft) throw new Error("Agent did not submit a review");
      return { mode: "agent" as const, model: result.model, review: createReview(request, draft) };
    } catch (error) {
      const review = createReview(request);
      review.adjustments.push(`Agent 暂不可用，本次仅展示确定性统计：${safeError(error)}`);
      return { mode: "fallback" as const, review };
    }
  }

  async chat(request: ChatRequest) {
    if (!request.message?.trim()) throw new RequestError(400, "message is required");
    if (!request.context?.profile) throw new RequestError(400, "context.profile is required");
    if (!isAgentEnabled()) {
      return {
        mode: "fallback" as const,
        message: "Agent 当前已关闭。你仍可以生成确定性计划和晚间复盘；配置模型密钥后即可使用对话分析。",
        memoryProposals: [],
      };
    }

    const { tools, proposals } = createChatTools(request);
    const history = (request.history ?? []).slice(-12);
    const result = await runAgent({
      systemPrompt: `${BASE_SYSTEM_PROMPT}\n回答当前问题。需要读取数据时调用 get_user_context。发现稳定的长期偏好时，可以调用 propose_memory_update；不要把一天的临时事件当成长期记忆。`,
      prompt: `最近对话：${JSON.stringify(history)}\n\n用户消息：${request.message}`,
      tools,
    });
    return {
      mode: "agent" as const,
      model: result.model,
      message: result.text || "我已经完成分析。",
      memoryProposals: proposals,
    };
  }

  async parseLabel(request: LabelRequest) {
    if (!request.imageBase64?.trim()) throw new RequestError(400, "imageBase64 is required");
    if (!isAgentEnabled()) throw new RequestError(503, "Label parsing requires a configured vision model");
    const { tools, getDraft } = createLabelTools();
    const result = await runAgent({
      systemPrompt: `${BASE_SYSTEM_PROMPT}\n你负责抄录营养成分表。只读取图片中可见的数值，注意每100克与每份的区别，最终必须调用 submit_nutrition_label。`,
      prompt: "读取这张营养成分表。无法确认的字段填 0 并降低 confidence，不要猜测。",
      tools,
      images: [{ type: "image", data: request.imageBase64, mimeType: request.mimeType }],
    });
    const draft = getDraft();
    if (!draft) throw new RequestError(422, "Model did not submit a nutrition label");
    return { mode: "agent" as const, model: result.model, label: normalizeLabel(draft) };
  }
}

export class RequestError extends Error {
  constructor(public readonly status: number, message: string) {
    super(message);
  }
}

function normalizeLabel(draft: LabelDraft): NutritionLabel {
  const warnings: string[] = [];
  const kcalFromKj = draft.energyKj === undefined ? undefined : draft.energyKj / 4.184;
  let kcal = draft.energyKcal ?? kcalFromKj ?? 0;
  if (draft.energyKcal !== undefined && kcalFromKj !== undefined) {
    const difference = Math.abs(draft.energyKcal - kcalFromKj) / Math.max(1, draft.energyKcal);
    if (difference > 0.1) warnings.push("图片中的 kJ 与 kcal 换算差异超过 10%，请人工核对。");
  }
  if (draft.basis === "perServing" && draft.servingSizeG === undefined) {
    warnings.push("标签按每份标示，但没有可靠识别出每份克数。");
  }
  kcal = round(kcal);
  return {
    ...(draft.productName === undefined ? {} : { productName: draft.productName }),
    basis: draft.basis,
    ...(draft.servingSizeG === undefined ? {} : { servingSizeG: round(draft.servingSizeG) }),
    ...(draft.energyKj === undefined ? {} : { energyKj: round(draft.energyKj) }),
    nutrients: mapNutrients({
      kcal,
      proteinG: draft.proteinG,
      carbsG: draft.carbsG,
      fatG: draft.fatG,
      fiberG: draft.fiberG ?? 0,
    }),
    confidence: Math.min(1, Math.max(0, round(draft.confidence, 2))),
    ...(draft.rawText === undefined ? {} : { rawText: draft.rawText }),
    warnings,
  };
}

function validatePlanRequest(request: PlanRequest): void {
  if (!request?.date) throw new RequestError(400, "date is required");
  const target = request.profile?.targetKcal;
  if (!Number.isFinite(target) || target < 800 || target > 6000) {
    throw new RequestError(400, "profile.targetKcal must be between 800 and 6000");
  }
  if (!Array.isArray(request.pantry)) throw new RequestError(400, "pantry must be an array");
}

function validateReviewRequest(request: ReviewRequest): void {
  if (!request?.plan?.meals) throw new RequestError(400, "plan is required");
  if (!Array.isArray(request.actual)) throw new RequestError(400, "actual must be an array");
}

function safeError(error: unknown): string {
  const value = error instanceof Error ? error.message : "unknown error";
  return value.replace(/[\r\n]+/g, " ").slice(0, 160);
}

