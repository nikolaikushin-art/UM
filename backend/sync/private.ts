/**
 * Studio data only the manager may read or change, kept OUT of sync_records:
 * every signed-in device can pull sync records, so pay rates there would be
 * visible to every master. Today: payroll rates.
 *
 *   GET  /private/payroll                 { rates: { <staffId>: { percent, base } }, updatedAt, updatedBy }
 *   POST /private/payroll  { rates }      (manager)
 *
 * percent: commission on the master's handed-over orders (0–100, one decimal).
 * base: fixed monthly pay in cents (0 when none).
 */
import type { Pool } from "pg";

import type { Person } from "./access.ts";

export const PRIVATE_SQL = `
create table if not exists studio_private (
  studio      text        not null,
  key         text        not null,
  data        jsonb       not null,
  updated_at  timestamptz not null default now(),
  primary key (studio, key)
);
`;

type Json = (status: number, body: unknown) => Response;

export interface Rate {
  percent: number;
  base: number;
}

/** Valid rates only; anything else is a 400 with the reason. */
export function parseRates(input: unknown): { rates: Record<string, Rate> } | { error: string } {
  if (!input || typeof input !== "object" || Array.isArray(input)) return { error: "rates must be an object" };
  const entries = Object.entries(input as Record<string, unknown>);
  if (entries.length > 200) return { error: "too many staff" };
  const rates: Record<string, Rate> = {};
  for (const [id, value] of entries) {
    if (!/^[A-Za-z0-9-]{1,64}$/.test(id)) return { error: `bad staff id ${id.slice(0, 20)}` };
    const row = value as Record<string, unknown> | null;
    const percent = Number(row?.percent ?? 0);
    const base = Number(row?.base ?? 0);
    if (!Number.isFinite(percent) || percent < 0 || percent > 100) return { error: `percent for ${id} must be 0–100` };
    if (!Number.isFinite(base) || base < 0 || base > 10_000_000) return { error: `base for ${id} must be 0–100000 €` };
    // iOS writes ids in capitals, web and Android in lower case: one spelling here.
    rates[id.toLowerCase()] = { percent: Math.round(percent * 10) / 10, base: Math.round(base) };
  }
  return { rates };
}

export async function privateRoute(request: Request, url: URL, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  const path = url.pathname.replace(/\/+$/, "");
  if (path !== "/private/payroll") return json(404, { message: "not found" });
  // Pay is the manager's business only.
  if (person.role !== "manager") return json(403, { message: "manager only" });

  if (request.method === "GET") {
    const { rows } = await pool.query(`select data, updated_at from studio_private where studio = $1 and key = 'payroll'`, [studio]);
    const data = (rows[0]?.data ?? {}) as Record<string, unknown>;
    return json(200, { rates: data.rates ?? {}, updatedBy: data.updatedBy ?? null, updatedAt: rows[0]?.updated_at ?? null });
  }

  if (request.method === "POST") {
    let body: Record<string, unknown>;
    try {
      const raw = await request.text();
      if (raw.length > 50_000) return json(413, { message: "too large" });
      body = JSON.parse(raw) as Record<string, unknown>;
    } catch {
      return json(400, { message: "invalid JSON" });
    }
    const parsed = parseRates(body.rates);
    if ("error" in parsed) return json(400, { message: parsed.error });
    const data = { rates: parsed.rates, updatedBy: person.email };
    const { rows } = await pool.query(
      `insert into studio_private (studio, key, data, updated_at) values ($1, 'payroll', $2::jsonb, now())
       on conflict (studio, key) do update set data = excluded.data, updated_at = now()
       returning updated_at`,
      [studio, JSON.stringify(data)],
    );
    return json(200, { rates: parsed.rates, updatedBy: person.email, updatedAt: rows[0]?.updated_at ?? null });
  }

  return json(405, { message: "method not allowed" });
}
