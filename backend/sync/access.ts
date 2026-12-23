/**
 * Who may read and write what — enforced on the server, per staff member.
 *
 * The studio key (inside the pairing code) only says "this device belongs to
 * the studio". On top of it each signed-in person gets a short signed token
 * from POST /auth/session (e-mail + password, checked here against the same
 * PBKDF2 record the apps use). With a token the server applies the role:
 *
 *   - master:    no money, no client records, no journal; writes only their
 *                own work (orders' progress, shifts, materials, Senis notes)
 *   - reception: everything at the desk; no journal, no cash closings, no
 *                settings, staff, prices, zones or offers
 *   - manager:   everything
 *
 * Every request re-checks the person against the synced staff list (cached
 * for a minute), so a deactivated or demoted person loses access at once.
 *
 * Rollout: devices without a token keep working while SYNC_REQUIRE_USER is not
 * "1" (older app builds). Once every device runs a build that signs in to the
 * server, set SYNC_REQUIRE_USER=1 and the studio key alone opens nothing.
 */
import { createHash, createHmac, pbkdf2Sync, timingSafeEqual } from "node:crypto";

import type { Pool } from "pg";

export type Role = "master" | "reception" | "manager";

export interface Person {
  staffId: string;
  email: string;
  role: Role;
}

const TOKEN_DAYS = 30;

/** Server-only secret: SYNC_TOKEN_SECRET, else derived from DATABASE_URL (never sent to devices). */
const secret = (): Buffer =>
  createHash("sha256")
    .update(`umw-user-token|${process.env.SYNC_TOKEN_SECRET || process.env.DATABASE_URL || ""}`)
    .digest();

const b64url = (buffer: Buffer): string => buffer.toString("base64url");

export const requireUser = (): boolean => process.env.SYNC_REQUIRE_USER === "1";

export function issueToken(studio: string, person: Person, now = Date.now()): { token: string; expiresAt: string } {
  const exp = now + TOKEN_DAYS * 86_400_000;
  const payload = b64url(Buffer.from(JSON.stringify({ s: studio, i: person.staffId, e: person.email, exp })));
  const signature = b64url(createHmac("sha256", secret()).update(payload).digest());
  return { token: `${payload}.${signature}`, expiresAt: new Date(exp).toISOString() };
}

/** The token's claims when the signature, studio and expiry are valid. */
export function readToken(token: string, studio: string, now = Date.now()): { staffId: string; email: string } | null {
  const [payload, signature] = token.split(".");
  if (!payload || !signature || token.length > 2000) return null;
  // Compare the exact text: base64url leaves spare bits in the last
  // character, so decoding first would accept several spellings of one
  // signature. Only the canonical one is valid.
  const expected = Buffer.from(b64url(createHmac("sha256", secret()).update(payload).digest()));
  const given = Buffer.from(signature);
  if (given.length !== expected.length || !timingSafeEqual(given, expected)) return null;
  try {
    const claims = JSON.parse(Buffer.from(payload, "base64url").toString("utf8")) as { s?: string; i?: string; e?: string; exp?: number };
    if (claims.s !== studio || typeof claims.i !== "string" || typeof claims.e !== "string") return null;
    if (typeof claims.exp !== "number" || claims.exp < now) return null;
    return { staffId: claims.i, email: claims.e };
  } catch {
    return null;
  }
}

/* -------------------------------------------------------------- staff list */

interface StaffRow {
  id: string;
  email: string;
  role: Role;
  active: boolean;
}

const staffCache = new Map<string, { at: number; rows: StaffRow[] }>();
const STAFF_TTL_MS = 60_000;

async function staffOf(pool: Pool, studio: string): Promise<StaffRow[]> {
  const cached = staffCache.get(studio);
  if (cached && Date.now() - cached.at < STAFF_TTL_MS) return cached.rows;
  const { rows } = await pool.query(
    `select id, data from sync_records where studio = $1 and collection = 'staff' and not deleted`,
    [studio],
  );
  const list: StaffRow[] = rows.map((row) => {
    const data = (row.data ?? {}) as { email?: unknown; role?: unknown; isActive?: unknown };
    const role = data.role === "manager" || data.role === "reception" ? data.role : "master";
    return { id: String(row.id), email: String(data.email ?? "").trim().toLowerCase(), role, active: data.isActive !== false };
  });
  staffCache.set(studio, { at: Date.now(), rows: list });
  if (staffCache.size > 1000) staffCache.clear();
  return list;
}

/** The person behind a token, with their current role; null when unknown or deactivated. */
export async function personOf(pool: Pool, studio: string, token: string): Promise<Person | null> {
  const claims = readToken(token, studio);
  if (!claims) return null;
  const member = (await staffOf(pool, studio)).find((row) => row.id === claims.staffId);
  if (!member || !member.active || member.email !== claims.email.toLowerCase()) return null;
  return { staffId: member.id, email: member.email, role: member.role };
}

/* ----------------------------------------------------------------- sign in */

const failures = new Map<string, number[]>();
const tooManyFailures = (key: string): boolean => {
  const now = Date.now();
  const recent = (failures.get(key) ?? []).filter((t) => now - t < 15 * 60_000);
  failures.set(key, recent);
  return recent.length >= 10;
};

const bytes = (value: string): Buffer =>
  /^[0-9a-f]+$/i.test(value) && value.length % 2 === 0 ? Buffer.from(value, "hex") : Buffer.from(value, "base64");

export function passwordMatches(password: string, record: { salt?: unknown; hash?: unknown; iterations?: unknown }): boolean {
  if (typeof record.salt !== "string" || typeof record.hash !== "string") return false;
  const expected = bytes(record.hash);
  const iterations = typeof record.iterations === "number" && record.iterations > 0 && record.iterations <= 2_000_000 ? record.iterations : 150_000;
  const derived = pbkdf2Sync(password, bytes(record.salt), iterations, expected.length || 32, "sha256");
  return derived.length === expected.length && timingSafeEqual(derived, expected);
}

/** POST /auth/session { email, password } → { token, expiresAt, role }. */
export async function signIn(
  request: Request,
  studio: string,
  pool: Pool,
  json: (status: number, body: unknown) => Response,
): Promise<Response> {
  let body: { email?: unknown; password?: unknown };
  try {
    body = (await request.json()) as typeof body;
  } catch {
    return json(400, { message: "invalid json" });
  }
  const email = typeof body.email === "string" ? body.email.trim().toLowerCase().slice(0, 200) : "";
  const password = typeof body.password === "string" ? body.password.slice(0, 500) : "";
  if (!email || !password) return json(400, { message: "email and password are required" });
  const throttle = `${studio}|${email}`;
  if (tooManyFailures(throttle)) return json(429, { message: "too many attempts, wait 15 minutes" });

  const { rows } = await pool.query(
    `select data from sync_records where studio = $1 and collection = 'credentials' and lower(id) = $2 and not deleted limit 1`,
    [studio, email],
  );
  staffCache.delete(studio);
  const member = (await staffOf(pool, studio)).find((row) => row.email === email && row.active);
  const ok = !!rows.length && !!member && passwordMatches(password, rows[0].data ?? {});
  if (!ok || !member) {
    failures.get(throttle)?.push(Date.now());
    // Same answer for an unknown address and a wrong password.
    return json(401, { message: "wrong e-mail or password" });
  }
  failures.delete(throttle);
  const { token, expiresAt } = issueToken(studio, { staffId: member.id, email: member.email, role: member.role });
  return json(200, { token, expiresAt, role: member.role, staffId: member.id });
}

/* ------------------------------------------------------------------- rules */

/** Collections a role never receives. */
const READ_DENY: Record<Role, ReadonlySet<string>> = {
  master: new Set(["payments", "cashClosings", "customers", "leads", "audit", "dataRequests", "consents"]),
  reception: new Set(["cashClosings", "audit"]),
  manager: new Set(),
};

/** Collections a role may change; "meta" and personal records are checked by id below. */
const WRITE_ALLOW: Record<Role, ReadonlySet<string> | "all"> = {
  master: new Set(["jobs", "shifts", "movements", "inventory", "senis", "audit", "consents", "credentials", "passkeys"]),
  reception: new Set([
    "jobs", "customers", "vehicles", "leads", "payments", "inventory", "movements", "shifts", "senis", "audit",
    "consents", "dataRequests", "credentials", "passkeys", "meta",
  ]),
  manager: "all",
};

export const deniedCollections = (role: Role): string[] => [...READ_DENY[role]];

/** Why this person may not write the row, or null when allowed. */
export function writeRefusal(
  person: Person,
  row: { collection: string; id: string; data: Record<string, unknown> | null },
): string | null {
  const allow = WRITE_ALLOW[person.role];
  if (allow !== "all") {
    if (!allow.has(row.collection)) return `${person.role} may not change ${row.collection}`;
    // Only the invoice counter of "meta" (issuing invoices), never the studio profile.
    if (row.collection === "meta" && row.id !== "invoiceCounter") return `${person.role} may not change studio settings`;
    // A person's own password and passkeys only.
    if (row.collection === "credentials" && row.id.trim().toLowerCase() !== person.email) return "only your own password";
    if (row.collection === "passkeys") {
      const owner = String((row.data as { email?: unknown } | null)?.email ?? "").trim().toLowerCase();
      if (row.data && owner !== person.email) return "only your own passkeys";
    }
  }
  return null;
}
