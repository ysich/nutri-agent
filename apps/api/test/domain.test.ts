import test from "node:test";
import assert from "node:assert/strict";
import { createFallbackPlan, materializeAgentPlan } from "../src/domain/planner.js";
import { createReview } from "../src/domain/reviewer.js";
import type { ActualIntake, PlanRequest } from "../src/domain/types.js";
import { AgentService, RequestError } from "../src/service.js";
import { createHttpServer } from "../src/http-server.js";
import type { RequestAuthorizer } from "../src/auth.js";

const request: PlanRequest = {
  date: "2026-08-17",
  profile: {
    targetKcal: 1800,
    goal: "maintain",
    allergies: [],
    dislikes: [],
  },
  pantry: [
    {
      id: "eggs",
      name: "鸡蛋",
      amount: 8,
      unit: "个",
      gramsAvailable: 400,
      nutritionPer100g: { kcal: 143, proteinG: 12.6, carbsG: 0.7, fatG: 9.5, fiberG: 0 },
    },
    {
      id: "rice",
      name: "熟米饭",
      amount: 600,
      unit: "g",
      nutritionPer100g: { kcal: 130, proteinG: 2.4, carbsG: 28.2, fatG: 0.3, fiberG: 0.4 },
    },
    {
      id: "broccoli",
      name: "西兰花",
      amount: 500,
      unit: "g",
      nutritionPer100g: { kcal: 35, proteinG: 2.4, carbsG: 7.2, fatG: 0.4, fiberG: 3.3 },
    },
  ],
};

test("fallback planner returns four verified meal slots", () => {
  const plan = createFallbackPlan(request);
  assert.equal(plan.meals.length, 4);
  assert.deepEqual(plan.meals.map((meal) => meal.slot), ["breakfast", "lunch", "dinner", "snack"]);
  assert.ok(plan.nutrients.kcal > 0);
  assert.ok(plan.meals.flatMap((meal) => meal.items).every((item) => item.nutrients.kcal >= 0));
});

test("agent drafts are recalculated instead of trusting model calories", () => {
  const plan = materializeAgentPlan(request, {
    meals: [{
      slot: "breakfast",
      title: "早餐",
      items: [{ foodId: "pantry:eggs", amountGrams: 100 }],
    }],
    rationale: "Use pantry eggs.",
  });
  assert.equal(plan.meals[0]?.items[0]?.nutrients.kcal, 143);
  assert.equal(plan.nutrients.kcal, 143);
});

test("review classifies matched and extra intake", () => {
  const plan = createFallbackPlan(request);
  const first = plan.meals[0]!.items[0]!;
  const actual: ActualIntake[] = [
    {
      id: "actual-1",
      slot: "breakfast",
      name: first.name,
      plannedItemId: first.id,
      nutrients: first.nutrients,
      recordedAt: "2026-08-17T08:00:00+08:00",
    },
    {
      id: "actual-2",
      slot: "snack",
      name: "计划外饼干",
      nutrients: { kcal: 120, proteinG: 2, carbsG: 20, fatG: 4, fiberG: 1 },
      recordedAt: "2026-08-17T16:00:00+08:00",
    },
  ];
  const review = createReview({ plan, actual });
  assert.equal(review.completed.length, 1);
  assert.equal(review.extras.length, 1);
  assert.ok(review.missed.length > 0);
  assert.match(review.summary, /计划外记录 1 项/);
});

test("service works without a model through deterministic fallback", async () => {
  const previous = process.env.AGENT_DISABLED;
  process.env.AGENT_DISABLED = "true";
  try {
    const result = await new AgentService().plan(request);
    assert.equal(result.mode, "fallback");
    assert.equal(result.plan.date, request.date);
  } finally {
    if (previous === undefined) delete process.env.AGENT_DISABLED;
    else process.env.AGENT_DISABLED = previous;
  }
});

test("HTTP health and plan endpoints complete the fallback vertical slice", async () => {
  const previous = process.env.AGENT_DISABLED;
  process.env.AGENT_DISABLED = "true";
  const authorizer: RequestAuthorizer = {
    status: { configured: true, required: true },
    authorize: async (incoming) => {
      assert.equal(incoming.headers.authorization, "Bearer test-token");
      return { userId: "test-user", mode: "supabase" };
    },
  };
  const server = createHttpServer(new AgentService(), authorizer);
  try {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    assert.ok(address && typeof address === "object");
    const baseUrl = `http://127.0.0.1:${address.port}`;
    const health = await fetch(`${baseUrl}/health`).then((response) => response.json()) as { ok: boolean };
    assert.equal(health.ok, true);
    const response = await fetch(`${baseUrl}/v1/plan`, {
      method: "POST",
      headers: { authorization: "Bearer test-token", "content-type": "application/json" },
      body: JSON.stringify(request),
    });
    assert.equal(response.status, 200);
    const payload = await response.json() as { mode: string; plan: { meals: unknown[] } };
    assert.equal(payload.mode, "fallback");
    assert.equal(payload.plan.meals.length, 4);
  } finally {
    await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
    if (previous === undefined) delete process.env.AGENT_DISABLED;
    else process.env.AGENT_DISABLED = previous;
  }
});

test("HTTP agent routes reject missing sessions when cloud auth is enabled", async () => {
  const authorizer: RequestAuthorizer = {
    status: { configured: true, required: true },
    authorize: async () => { throw new RequestError(401, "A valid Bearer token is required"); },
  };
  const server = createHttpServer(new AgentService(), authorizer);
  try {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    assert.ok(address && typeof address === "object");
    const response = await fetch(`http://127.0.0.1:${address.port}/v1/plan`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(request),
    });
    assert.equal(response.status, 401);
  } finally {
    await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  }
});
