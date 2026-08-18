import { createHash, randomBytes, randomUUID, scrypt, timingSafeEqual } from "node:crypto";
import { mkdirSync } from "node:fs";
import type { IncomingMessage } from "node:http";
import { dirname, isAbsolute, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath } from "node:url";
import { RequestError } from "./service.js";

export interface AuthContext {
  userId: string;
  email: string;
  sessionTokenHash: string;
  expiresAt: string;
}

export interface AuthStatus {
  configured: true;
  required: true;
  backend: "sqlite";
  registrationEnabled: boolean;
}

export interface AuthSessionResponse {
  token: string;
  expiresAt: string;
  user: { id: string; email: string };
}

export interface AccountBackend {
  readonly status: AuthStatus;
  authorize(request: IncomingMessage): Promise<AuthContext>;
  register(input: unknown): Promise<AuthSessionResponse>;
  login(input: unknown): Promise<AuthSessionResponse>;
  logout(context: AuthContext): void;
  loadSnapshot(context: AuthContext): { snapshot: { payload: Record<string, unknown>; updatedAt: string } | null };
  saveSnapshot(context: AuthContext, input: unknown): { saved: true; updatedAt: string };
}

interface UserRow {
  id: string;
  email: string;
  password_hash: string;
  password_salt: string;
}

interface SessionRow {
  user_id: string;
  email: string;
  token_hash: string;
  expires_at: string;
}

interface SnapshotRow {
  payload: string;
  updated_at: string;
}

export class LocalAccountBackend implements AccountBackend {
  readonly status: AuthStatus;
  private readonly database: DatabaseSync;

  constructor(path = databasePath()) {
    this.status = {
      configured: true,
      required: true,
      backend: "sqlite",
      registrationEnabled: registrationEnabled(),
    };
    if (path !== ":memory:") mkdirSync(dirname(path), { recursive: true });
    this.database = new DatabaseSync(path);
    this.database.exec("PRAGMA foreign_keys = ON");
    this.database.exec("PRAGMA journal_mode = WAL");
    this.database.exec("PRAGMA busy_timeout = 5000");
    this.migrate();
  }

  async register(input: unknown): Promise<AuthSessionResponse> {
    if (!this.status.registrationEnabled) throw new RequestError(403, "服务器已关闭新账号注册");
    validateInviteCode(input);
    const { email, password } = credentials(input);
    const existing = this.database.prepare("SELECT id FROM users WHERE email = ? COLLATE NOCASE").get(email);
    if (existing) throw new RequestError(409, "该邮箱已经注册");

    const id = randomUUID();
    const salt = randomBytes(16).toString("base64url");
    const passwordHash = (await derivePassword(password, salt)).toString("base64url");
    try {
      this.database.prepare(`
        INSERT INTO users (id, email, password_hash, password_salt, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?)
      `).run(id, email, passwordHash, salt, now(), now());
    } catch {
      throw new RequestError(409, "该邮箱已经注册");
    }
    return this.createSession(id, email);
  }

  async login(input: unknown): Promise<AuthSessionResponse> {
    const { email, password } = credentials(input);
    const user = this.database.prepare(`
      SELECT id, email, password_hash, password_salt
      FROM users WHERE email = ? COLLATE NOCASE
    `).get(email) as unknown as UserRow | undefined;
    if (!user) throw new RequestError(401, "邮箱或密码错误");

    const actual = await derivePassword(password, user.password_salt);
    const expected = Buffer.from(user.password_hash, "base64url");
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) {
      throw new RequestError(401, "邮箱或密码错误");
    }
    return this.createSession(user.id, user.email);
  }

  async authorize(request: IncomingMessage): Promise<AuthContext> {
    const token = bearerToken(request);
    if (!token) throw new RequestError(401, "请先登录");
    const tokenHash = hashToken(token);
    const row = this.database.prepare(`
      SELECT sessions.user_id, users.email, sessions.token_hash, sessions.expires_at
      FROM sessions
      JOIN users ON users.id = sessions.user_id
      WHERE sessions.token_hash = ? AND sessions.expires_at > ?
    `).get(tokenHash, now()) as unknown as SessionRow | undefined;
    if (!row) throw new RequestError(401, "登录已失效，请重新登录");
    return {
      userId: row.user_id,
      email: row.email,
      sessionTokenHash: row.token_hash,
      expiresAt: row.expires_at,
    };
  }

  logout(context: AuthContext): void {
    this.database.prepare("DELETE FROM sessions WHERE token_hash = ?").run(context.sessionTokenHash);
  }

  loadSnapshot(context: AuthContext) {
    const row = this.database.prepare(`
      SELECT payload, updated_at FROM user_snapshots WHERE user_id = ?
    `).get(context.userId) as unknown as SnapshotRow | undefined;
    if (!row) return { snapshot: null };
    try {
      return { snapshot: { payload: JSON.parse(row.payload) as Record<string, unknown>, updatedAt: row.updated_at } };
    } catch {
      throw new RequestError(500, "用户数据损坏，请从备份恢复");
    }
  }

  saveSnapshot(context: AuthContext, input: unknown) {
    if (!input || typeof input !== "object") throw new RequestError(400, "请求数据无效");
    const body = input as { payload?: unknown; updatedAt?: unknown };
    if (!body.payload || typeof body.payload !== "object" || Array.isArray(body.payload)) {
      throw new RequestError(400, "payload 必须是对象");
    }
    if (typeof body.updatedAt !== "string" || Number.isNaN(Date.parse(body.updatedAt))) {
      throw new RequestError(400, "updatedAt 必须是有效时间");
    }
    const updatedAt = new Date(body.updatedAt).toISOString();
    const payload = JSON.stringify(body.payload);
    this.database.prepare(`
      INSERT INTO user_snapshots (user_id, payload, updated_at)
      VALUES (?, ?, ?)
      ON CONFLICT(user_id) DO UPDATE SET payload = excluded.payload, updated_at = excluded.updated_at
    `).run(context.userId, payload, updatedAt);
    return { saved: true as const, updatedAt };
  }

  close(): void {
    this.database.close();
  }

  private createSession(userId: string, email: string): AuthSessionResponse {
    this.database.prepare("DELETE FROM sessions WHERE expires_at <= ?").run(now());
    const token = randomBytes(32).toString("base64url");
    const tokenHash = hashToken(token);
    const expiresAt = new Date(Date.now() + sessionDays() * 86_400_000).toISOString();
    this.database.prepare(`
      INSERT INTO sessions (token_hash, user_id, expires_at, created_at)
      VALUES (?, ?, ?, ?)
    `).run(tokenHash, userId, expiresAt, now());
    return { token, expiresAt, user: { id: userId, email } };
  }

  private migrate(): void {
    this.database.exec(`
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL UNIQUE COLLATE NOCASE,
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS sessions (
        token_hash TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        expires_at TEXT NOT NULL,
        created_at TEXT NOT NULL
      );

      CREATE INDEX IF NOT EXISTS sessions_user_id_idx ON sessions(user_id);
      CREATE INDEX IF NOT EXISTS sessions_expires_at_idx ON sessions(expires_at);

      CREATE TABLE IF NOT EXISTS user_snapshots (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        payload TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
    `);
  }
}

function credentials(input: unknown): { email: string; password: string } {
  if (!input || typeof input !== "object") throw new RequestError(400, "请输入邮箱和密码");
  const body = input as { email?: unknown; password?: unknown };
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase() : "";
  const password = typeof body.password === "string" ? body.password : "";
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) {
    throw new RequestError(400, "请输入有效邮箱");
  }
  if (password.length < 8 || password.length > 128) {
    throw new RequestError(400, "密码长度必须为 8 到 128 位");
  }
  return { email, password };
}

function validateInviteCode(input: unknown): void {
  const expected = process.env.REGISTRATION_CODE?.trim();
  if (!expected) return;
  const body = input && typeof input === "object" ? input as { inviteCode?: unknown } : {};
  const actual = typeof body.inviteCode === "string" ? body.inviteCode.trim() : "";
  const expectedBuffer = Buffer.from(expected);
  const actualBuffer = Buffer.from(actual);
  if (expectedBuffer.length !== actualBuffer.length || !timingSafeEqual(expectedBuffer, actualBuffer)) {
    throw new RequestError(403, "注册邀请码错误");
  }
}

function derivePassword(password: string, salt: string): Promise<Buffer> {
  return new Promise((resolvePromise, rejectPromise) => {
    scrypt(password, salt, 64, (error, key) => error ? rejectPromise(error) : resolvePromise(key));
  });
}

function bearerToken(request: IncomingMessage): string | undefined {
  const match = request.headers.authorization?.match(/^Bearer\s+(.+)$/i);
  return match?.[1]?.trim() || undefined;
}

function hashToken(token: string): string {
  return createHash("sha256").update(token).digest("hex");
}

function databasePath(): string {
  const configured = process.env.DATABASE_PATH?.trim();
  if (configured) return isAbsolute(configured) ? configured : resolve(process.cwd(), configured);
  return fileURLToPath(new URL("../../../data/nutri-agent.sqlite", import.meta.url));
}

function sessionDays(): number {
  const value = Number(process.env.SESSION_DAYS ?? 30);
  return Number.isFinite(value) ? Math.min(365, Math.max(1, Math.round(value))) : 30;
}

function registrationEnabled(): boolean {
  return process.env.ALLOW_REGISTRATION?.trim().toLowerCase() !== "false";
}

function now(): string {
  return new Date().toISOString();
}
