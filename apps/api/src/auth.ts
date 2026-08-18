import type { IncomingMessage } from "node:http";
import { RequestError } from "./service.js";

export interface AuthContext {
  userId: string;
  email?: string;
  mode: "supabase" | "local";
}

export interface AuthStatus {
  configured: boolean;
  required: boolean;
}

export interface RequestAuthorizer {
  readonly status: AuthStatus;
  authorize(request: IncomingMessage): Promise<AuthContext>;
}

export class SupabaseRequestAuthorizer implements RequestAuthorizer {
  readonly status: AuthStatus;
  private readonly url: string | undefined;
  private readonly apiKey: string | undefined;

  constructor() {
    this.url = clean(process.env.SUPABASE_URL);
    this.apiKey = clean(process.env.SUPABASE_PUBLISHABLE_KEY) ?? clean(process.env.SUPABASE_ANON_KEY);
    const required = process.env.AUTH_REQUIRED?.toLowerCase() === "true";
    this.status = { configured: Boolean(this.url && this.apiKey), required };
  }

  async authorize(request: IncomingMessage): Promise<AuthContext> {
    if (!this.url && !this.apiKey) {
      if (this.status.required) {
        throw new RequestError(503, "Authentication is required but Supabase is not configured");
      }
      return { userId: "local", mode: "local" };
    }
    if (!this.url || !this.apiKey) {
      throw new RequestError(503, "SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be configured together");
    }

    const token = bearerToken(request);
    if (!token) throw new RequestError(401, "A valid Bearer token is required");

    let response: Response;
    try {
      response = await fetch(`${this.url.replace(/\/$/, "")}/auth/v1/user`, {
        headers: { apikey: this.apiKey, authorization: `Bearer ${token}` },
        signal: AbortSignal.timeout(8_000),
      });
    } catch {
      throw new RequestError(503, "Authentication service is temporarily unavailable");
    }
    if (!response.ok) throw new RequestError(401, "The login session is invalid or expired");

    const user = await response.json() as { id?: unknown; email?: unknown };
    if (typeof user.id !== "string" || !user.id) throw new RequestError(401, "The login session is invalid");
    return {
      userId: user.id,
      mode: "supabase",
      ...(typeof user.email === "string" ? { email: user.email } : {}),
    };
  }
}

function bearerToken(request: IncomingMessage): string | undefined {
  const value = request.headers.authorization;
  const match = value?.match(/^Bearer\s+(.+)$/i);
  return match?.[1]?.trim() || undefined;
}

function clean(value: string | undefined): string | undefined {
  const result = value?.trim();
  return result || undefined;
}
