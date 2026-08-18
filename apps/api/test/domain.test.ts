import test from "node:test";
import assert from "node:assert/strict";
import { createFallbackPlan, materializeAgentPlan } from "../src/domain/planner.js";
import { createReview } from "../src/domain/reviewer.js";
import type { ActualIntake, PlanRequest } from "../src/domain/types.js";
import { AgentService } from "../src/service.js";
import { createHttpServer } from "../src/http-server.js";
import { LocalAccountBackend } from "../src/auth.js";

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
  const accounts = new LocalAccountBackend(":memory:");
  const server = createHttpServer(new AgentService(), accounts);
  try {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    assert.ok(address && typeof address === "object");
    const baseUrl = `http://127.0.0.1:${address.port}`;
    const health = await fetch(`${baseUrl}/health`).then((response) => response.json()) as { ok: boolean };
    assert.equal(health.ok, true);
    const registration = await fetch(`${baseUrl}/v1/auth/register`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email: "test@example.com", password: "test-password" }),
    });
    assert.equal(registration.status, 201);
    const { token } = await registration.json() as { token: string };
    const response = await fetch(`${baseUrl}/v1/plan`, {
      method: "POST",
      headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
      body: JSON.stringify(request),
    });
    assert.equal(response.status, 200);
    const payload = await response.json() as { mode: string; plan: { meals: unknown[] } };
    assert.equal(payload.mode, "fallback");
    assert.equal(payload.plan.meals.length, 4);
  } finally {
    await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
    accounts.close();
    if (previous === undefined) delete process.env.AGENT_DISABLED;
    else process.env.AGENT_DISABLED = previous;
  }
});

test("local accounts isolate snapshots and revoke sessions on logout", async () => {
  const accounts = new LocalAccountBackend(":memory:");
  const server = createHttpServer(new AgentService(), accounts);
  try {
    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address();
    assert.ok(address && typeof address === "object");
    const baseUrl = `http://127.0.0.1:${address.port}`;
    const unauthorized = await fetch(`${baseUrl}/v1/snapshot`);
    assert.equal(unauthorized.status, 401);

    const registration = await fetch(`${baseUrl}/v1/auth/register`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email: "owner@example.com", password: "local-password" }),
    });
    assert.equal(registration.status, 201);
    const { token } = await registration.json() as { token: string };
    const headers = { authorization: `Bearer ${token}`, "content-type": "application/json" };

    const saved = await fetch(`${baseUrl}/v1/snapshot`, {
      method: "PUT",
      headers,
      body: JSON.stringify({ payload: { pantry: [{ id: "egg" }] }, updatedAt: "2026-08-18T12:00:00.000Z" }),
    });
    assert.equal(saved.status, 200);
    const loaded = await fetch(`${baseUrl}/v1/snapshot`, { headers });
    const loadedBody = await loaded.json() as { snapshot: { payload: { pantry: Array<{ id: string }> } } };
    assert.equal(loadedBody.snapshot.payload.pantry[0]?.id, "egg");

    const secondRegistration = await fetch(`${baseUrl}/v1/auth/register`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ email: "second@example.com", password: "second-password" }),
    });
    const secondSession = await secondRegistration.json() as { token: string };
    const secondSnapshot = await fetch(`${baseUrl}/v1/snapshot`, {
      headers: { authorization: `Bearer ${secondSession.token}` },
    }).then((response) => response.json()) as { snapshot: unknown };
    assert.equal(secondSnapshot.snapshot, null);

    const logout = await fetch(`${baseUrl}/v1/auth/logout`, { method: "POST", headers });
    assert.equal(logout.status, 200);
    const revoked = await fetch(`${baseUrl}/v1/auth/me`, { headers });
    assert.equal(revoked.status, 401);
  } finally {
    await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
    accounts.close();
  }
});

test("local registration supports an invite code and can be disabled", async () => {
  const previousCode = process.env.REGISTRATION_CODE;
  const previousEnabled = process.env.ALLOW_REGISTRATION;
  process.env.REGISTRATION_CODE = "private-invite";
  process.env.ALLOW_REGISTRATION = "true";
  const accounts = new LocalAccountBackend(":memory:");
  try {
    await assert.rejects(
      accounts.register({ email: "invite@example.com", password: "invite-password", inviteCode: "wrong" }),
      /注册邀请码错误/,
    );
    const session = await accounts.register({
      email: "invite@example.com",
      password: "invite-password",
      inviteCode: "private-invite",
    });
    assert.ok(session.token.length >= 32);
  } finally {
    accounts.close();
  }

  process.env.ALLOW_REGISTRATION = "false";
  const closedAccounts = new LocalAccountBackend(":memory:");
  try {
    await assert.rejects(
      closedAccounts.register({ email: "closed@example.com", password: "closed-password" }),
      /关闭新账号注册/,
    );
  } finally {
    closedAccounts.close();
    if (previousCode === undefined) delete process.env.REGISTRATION_CODE;
    else process.env.REGISTRATION_CODE = previousCode;
    if (previousEnabled === undefined) delete process.env.ALLOW_REGISTRATION;
    else process.env.ALLOW_REGISTRATION = previousEnabled;
  }
});
