import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { SupabaseRequestAuthorizer, type RequestAuthorizer } from "./auth.js";
import { AgentService, RequestError } from "./service.js";
import type { ChatRequest, LabelRequest, PlanRequest, ReviewRequest } from "./domain/types.js";

const MAX_BODY_BYTES = 10 * 1024 * 1024;

export function createHttpServer(
  service = new AgentService(),
  authorizer: RequestAuthorizer = new SupabaseRequestAuthorizer(),
) {
  return createServer(async (request, response) => {
    setCors(response);
    if (request.method === "OPTIONS") return send(response, 204, undefined);
    try {
      const path = new URL(request.url ?? "/", "http://localhost").pathname;
      if (request.method === "GET" && path === "/health") {
        return send(response, 200, { ...service.health(), auth: authorizer.status });
      }
      if (request.method !== "POST") throw new RequestError(404, "Route not found");
      const routes = new Set(["/v1/plan", "/v1/review", "/v1/chat", "/v1/label/parse"]);
      if (!routes.has(path)) throw new RequestError(404, "Route not found");
      await authorizer.authorize(request);
      const body = await readJson(request);
      if (path === "/v1/plan") return send(response, 200, await service.plan(body as PlanRequest));
      if (path === "/v1/review") return send(response, 200, await service.review(body as ReviewRequest));
      if (path === "/v1/chat") return send(response, 200, await service.chat(body as ChatRequest));
      if (path === "/v1/label/parse") return send(response, 200, await service.parseLabel(body as LabelRequest));
      throw new RequestError(404, "Route not found");
    } catch (error) {
      const status = error instanceof RequestError ? error.status : 500;
      const message = error instanceof Error ? error.message : "Unexpected error";
      send(response, status, { error: message });
    }
  });
}

async function readJson(request: IncomingMessage): Promise<unknown> {
  const chunks: Buffer[] = [];
  let length = 0;
  for await (const chunk of request) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    length += buffer.length;
    if (length > MAX_BODY_BYTES) throw new RequestError(413, "Request body is too large");
    chunks.push(buffer);
  }
  if (chunks.length === 0) return {};
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    throw new RequestError(400, "Request body must be valid JSON");
  }
}

function send(response: ServerResponse, status: number, body: unknown): void {
  response.statusCode = status;
  if (body === undefined) {
    response.end();
    return;
  }
  response.setHeader("content-type", "application/json; charset=utf-8");
  response.end(JSON.stringify(body));
}

function setCors(response: ServerResponse): void {
  response.setHeader("access-control-allow-origin", "*");
  response.setHeader("access-control-allow-methods", "GET,POST,OPTIONS");
  response.setHeader("access-control-allow-headers", "authorization,content-type");
}
