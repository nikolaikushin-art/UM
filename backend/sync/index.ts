/**
 * Unique Motorworks sync API — a Neon Function next to the studio's Postgres.
 *
 * Speaks the small PostgREST subset that the iOS, Android and web/desktop apps
 * already use, so all three platforms talk to it unchanged:
 *
 *   GET  /rest/v1/sync_records?select=…&studio=eq.<hash>&rev=gt.<n>&order=rev.asc&limit=<n>
 *   POST /rest/v1/sync_records?on_conflict=studio,collection,id   (JSON array of rows)
 *   GET  /health
 *
 * Who may read or write a studio: whoever holds its studio key (`x-studio-key`,
 * ≥ 32 chars, ~238 bits). The server derives the studio id as sha256(key) and
 * scopes every query to it — rows naming another studio are refused. The
 * `apikey` header must match the app key from the pairing code (SYNC_APP_KEY),
 * which keeps random traffic away from the database.
 *
 * Last write wins by the device clock (client_ts), capped at the server's clock
 * so a phone set in the future cannot win every conflict; an older edit is
 * ignored but still bumps the revision so every device re-pulls the winner
 * (trigger in migrations/001_sync.sql). Orders are merged field by field
 * (merge.ts) so concurrent edits to one order are combined, not lost.
 */
import { createHash, timingSafeEqual } from "node:crypto";

import { attachDatabasePool } from "@neon/functions";
import { Pool } from "pg";

import { BOOTSTRAP_ROWS, STUDIO_ID } from "./bootstrap.ts";
import { MIGRATION_SQL } from "./migration.ts";
import { assistant } from "./assistant.ts";
import { checkIntegrity, touch } from "./integrity.ts";
import { mergeJob } from "./merge.ts";
import { PRIVATE_SQL, privateRoute } from "./private.ts";
import { PUBLIC_SQL, publicRoute } from "./public.ts";
import { deniedCollections, issueToken, personOf, requireUser, signIn, writeRefusal, type Person } from "./access.ts";

const databaseUrl = process.env.DATABASE_URL;
if (!databaseUrl) throw new Error("DATABASE_URL is required");
const appKey = process.env.SYNC_APP_KEY;
if (!appKey || appKey.length < 24) throw new Error("SYNC_APP_KEY (24+ chars) is required");
const expectedAppKey = Buffer.from(appKey);

const pool = new Pool({ connectionString: databaseUrl, max: 5 });
attachDatabasePool(pool);

const MAX_BODY_BYTES = 6 * 1024 * 1024;
const MAX_ROWS_PER_PUSH = 2000;
const MAX_PAGE = 1000;
const COLLECTION = /^[A-Za-z][A-Za-z0-9_]{0,39}$/;

/**
 * Per-studio rate limit (per isolate): a runaway device or a leaked key cannot
 * flood the database. Generous for real use — devices sync every few seconds.
 */
const RATE_WINDOW_MS = 60_000;
const RATE_MAX = Number(process.env.SYNC_RATE_PER_MINUTE ?? 600);
const rateHits = new Map<string, { start: number; count: number }>();
const rateLimited = (studio: string): boolean => {
  const now = Date.now();
  const entry = rateHits.get(studio);
  if (!entry || now - entry.start > RATE_WINDOW_MS) {
    rateHits.set(studio, { start: now, count: 1 });
    if (rateHits.size > 10_000) rateHits.clear();
    return false;
  }
  entry.count += 1;
  return entry.count > RATE_MAX;
};

const CORS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "apikey, authorization, content-type, prefer, x-studio-key, x-user-token",
  "Access-Control-Expose-Headers": "x-sync-rejected, x-user-session",
  "Access-Control-Max-Age": "86400",
};

const json = (status: number, body: unknown): Response =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const fail = (status: number, message: string): Response => json(status, { message });

/** Schema is code (migrations/001_sync.sql); applied once per isolate, idempotent. */
let schemaReady: Promise<void> | null = null;
const ensureSchema = (): Promise<void> => {
  schemaReady ??= (async () => {
    const client = await pool.connect();
    try {
      await client.query("select pg_advisory_lock(84212001)");
      await client.query(MIGRATION_SQL);
      await client.query(PUBLIC_SQL);
      await client.query(PRIVATE_SQL);
      // Fill the studio once (admin login + price list); never overwrites.
      await client.query(
        `insert into sync_records (studio, collection, id, data, deleted, client_ts, device)
         select $1, c, i, d::jsonb, false, 1, 'bootstrap'
           from unnest($2::text[], $3::text[], $4::text[]) as u(c, i, d)
         on conflict (studio, collection, id) do nothing`,
        [
          STUDIO_ID,
          BOOTSTRAP_ROWS.map((row) => row.collection),
          BOOTSTRAP_ROWS.map((row) => row.id),
          BOOTSTRAP_ROWS.map((row) => JSON.stringify(row.data)),
        ],
      );
    } finally {
      await client.query("select pg_advisory_unlock(84212001)").catch(() => undefined);
      client.release();
    }
  })().catch((error) => {
    schemaReady = null;
    throw error;
  });
  return schemaReady;
};

const appKeyMatches = (request: Request): boolean => {
  const provided = Buffer.from(request.headers.get("apikey") ?? "");
  return provided.byteLength === expectedAppKey.byteLength && timingSafeEqual(provided, expectedAppKey);
};

const studioOf = (request: Request): string | null => {
  const key = (request.headers.get("x-studio-key") ?? "").trim();
  if (key.length < 32 || key.length > 256) return null;
  return createHash("sha256").update(key, "utf8").digest("hex");
};

const intParam = (value: string | null, prefix: string, fallback: number): number => {
  if (value === null) return fallback;
  const raw = value.startsWith(prefix) ? value.slice(prefix.length) : value;
  const number = Number(raw);
  return Number.isSafeInteger(number) && number >= 0 ? number : fallback;
};

interface PushRow {
  studio?: unknown;
  collection?: unknown;
  id?: unknown;
  data?: unknown;
  deleted?: unknown;
  client_ts?: unknown;
  device?: unknown;
}

async function pull(url: URL, studio: string, person: Person | null): Promise<Response> {
  const asked = (url.searchParams.get("studio") ?? "").replace(/^eq\./, "");
  if (asked && asked !== studio) return fail(403, "studio mismatch");
  const after = intParam(url.searchParams.get("rev"), "gt.", 0);
  const limit = Math.min(Math.max(intParam(url.searchParams.get("limit"), "", 500), 1), MAX_PAGE);
  // Collections this person's role never receives (money for a master, the journal for the desk…).
  const hidden = person ? deniedCollections(person.role) : [];
  const { rows } = await pool.query(
    `select collection, id, data, deleted, client_ts, rev
       from sync_records
      where studio = $1 and rev > $2 and collection <> all($4::text[])
      order by rev asc
      limit $3`,
    [studio, after, limit, hidden],
  );
  return json(
    200,
    rows.map((row) => ({ ...row, client_ts: Number(row.client_ts), rev: Number(row.rev) })),
  );
}

async function push(request: Request, studio: string, person: Person | null): Promise<Response> {
  const length = Number(request.headers.get("content-length") ?? 0);
  if (length > MAX_BODY_BYTES) return fail(413, "payload too large");
  const text = await request.text();
  if (Buffer.byteLength(text) > MAX_BODY_BYTES) return fail(413, "payload too large");

  let rows: PushRow[];
  try {
    const parsed = JSON.parse(text) as unknown;
    rows = Array.isArray(parsed) ? (parsed as PushRow[]) : [parsed as PushRow];
  } catch {
    return fail(400, "invalid JSON");
  }
  if (rows.length > MAX_ROWS_PER_PUSH) return fail(413, "too many rows");

  const studios: string[] = [], collections: string[] = [], ids: string[] = [];
  const datas: (string | null)[] = [], deleteds: boolean[] = [], stamps: string[] = [], devices: string[] = [];
  for (const row of rows) {
    if (row.studio !== undefined && row.studio !== studio) return fail(403, "studio mismatch");
    if (typeof row.collection !== "string" || !COLLECTION.test(row.collection)) return fail(400, "bad collection");
    if (typeof row.id !== "string" || row.id.length === 0 || row.id.length > 200) return fail(400, "bad id");
    const deleted = row.deleted === true;
    const stamp = Number(row.client_ts ?? 0);
    if (!Number.isSafeInteger(stamp) || stamp < 0) return fail(400, "bad client_ts");
    studios.push(studio);
    collections.push(row.collection);
    ids.push(row.id);
    datas.push(deleted || row.data === null || row.data === undefined ? null : JSON.stringify(row.data));
    deleteds.push(deleted);
    stamps.push(String(stamp));
    devices.push(typeof row.device === "string" ? row.device.slice(0, 120) : "");
  }
  if (!rows.length) return new Response(null, { status: 201, headers: CORS });

  // Bookkeeping rules (payments and journal append-only, paid orders kept).
  const verdict = await checkIntegrity(
    pool,
    studio,
    rows.map((row, index) => ({
      collection: collections[index],
      id: ids[index],
      deleted: deleteds[index],
      data: datas[index] === null ? null : (row.data as Record<string, unknown>),
    })),
  );
  // Role rules: what this person may change. Refused rows are not written and
  // the stored copy is re-sent, so the device goes back to the truth.
  if (person) {
    const ownersOfRemovedPasskeys = new Map<string, string>();
    const removedPasskeys = ids.filter((id, index) => collections[index] === "passkeys" && deleteds[index]);
    if (removedPasskeys.length && person.role !== "manager") {
      const { rows: stored } = await pool.query(
        `select id, data->>'email' as email from sync_records where studio = $1 and collection = 'passkeys' and id = any($2::text[])`,
        [studio, removedPasskeys],
      );
      for (const row of stored) ownersOfRemovedPasskeys.set(String(row.id), String(row.email ?? "").trim().toLowerCase());
    }
    const accepted: number[] = [];
    for (const index of verdict.accepted) {
      const data = datas[index] === null ? null : (rows[index].data as Record<string, unknown>);
      let reason = writeRefusal(person, { collection: collections[index], id: ids[index], data });
      if (!reason && collections[index] === "passkeys" && deleteds[index] && person.role !== "manager"
        && (ownersOfRemovedPasskeys.get(ids[index]) ?? "") !== person.email) reason = "only your own passkeys";
      if (reason) verdict.rejected.push({ index, collection: collections[index], id: ids[index], reason, touch: true });
      else accepted.push(index);
    }
    verdict.accepted = accepted;
  }
  if (verdict.rejected.length) {
    console.warn("sync rejected rows", JSON.stringify(verdict.rejected.map(({ collection, id, reason }) => ({ collection, id, reason }))));
    await touch(pool, studio, verdict.rejected.filter((row) => row.touch));
  }
  // Two people on one order at once: combine the stored order with the
  // incoming one instead of letting the newer save overwrite the other (merge.ts).
  const jobIndexes = verdict.accepted.filter((index) => collections[index] === "jobs" && !deleteds[index] && datas[index] !== null);
  if (jobIndexes.length) {
    const { rows: storedJobs } = await pool.query(
      `select id, data, client_ts from sync_records where studio = $1 and collection = 'jobs' and deleted = false and id = any($2::text[])`,
      [studio, jobIndexes.map((index) => ids[index])],
    );
    const storedById = new Map(storedJobs.map((row) => [String(row.id), { data: row.data as Record<string, unknown>, ts: Number(row.client_ts) }]));
    const serverClock = Date.now();
    for (const index of jobIndexes) {
      const stored = storedById.get(ids[index]);
      if (!stored) continue;
      const incoming = rows[index].data as Record<string, unknown>;
      const incomingTs = Math.min(Number(stamps[index]), serverClock);
      if (incomingTs >= stored.ts) {
        datas[index] = JSON.stringify(mergeJob(stored.data, incoming));
      } else {
        // An older (offline) edit: the newer stored order keeps its values, but
        // the steps, photos and history the offline phone added are kept too.
        datas[index] = JSON.stringify(mergeJob(incoming, stored.data));
        stamps[index] = String(stored.ts);
      }
    }
  }
  // A phone whose clock runs ahead would win every conflict for as long as it
  // is wrong. Edit times are capped at the server's clock; an edit made earlier
  // offline still loses to a newer one, as before.
  const serverNow = Date.now();
  for (const index of verdict.accepted) stamps[index] = String(Math.min(Number(stamps[index]), serverNow));

  const keep = (list: unknown[]) => verdict.accepted.map((index) => list[index]);
  const headers = { ...CORS, "x-sync-rejected": String(verdict.rejected.length) };
  if (!verdict.accepted.length) return new Response(null, { status: 201, headers });

  // One statement for the whole batch; a batch with the same key twice keeps the last.
  await pool.query(
    `insert into sync_records (studio, collection, id, data, deleted, client_ts, device)
     select distinct on (s, c, i) s, c, i, d::jsonb, x, t, v
       from unnest($1::text[], $2::text[], $3::text[], $4::text[], $5::boolean[], $6::bigint[], $7::text[])
            with ordinality as u(s, c, i, d, x, t, v, n)
      order by s, c, i, n desc
     on conflict (studio, collection, id) do update
        set data = excluded.data, deleted = excluded.deleted,
            client_ts = excluded.client_ts, device = excluded.device`,
    [keep(studios), keep(collections), keep(ids), keep(datas), keep(deleteds), keep(stamps), keep(devices)],
  );
  return new Response(null, { status: 201, headers });
}

/**
 * The signed-in person, null for a device without a (valid) token, or
 * "refused" when SYNC_REQUIRE_USER=1 and there is no valid token.
 */
async function sessionOf(request: Request, studio: string): Promise<Person | null | "refused"> {
  const token = (request.headers.get("x-user-token") ?? "").trim();
  const person = token ? await personOf(pool, studio, token) : null;
  if (!person && requireUser()) return "refused";
  return person;
}

export default {
  async fetch(request: Request): Promise<Response> {
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    const url = new URL(request.url);

    if (url.pathname === "/health" || url.pathname === "/") {
      try {
        await ensureSchema();
        await pool.query("select 1");
        return json(200, { ok: true, service: "unique-motorworks-sync", signInRequired: requireUser() });
      } catch {
        return fail(503, "database unavailable");
      }
    }

    if (url.pathname.replace(/\/+$/, "") === "/auth/session") {
      if (request.method !== "POST") return fail(405, "method not allowed");
      if (!appKeyMatches(request)) return fail(401, "invalid apikey");
      const studio = studioOf(request);
      if (!studio) return fail(401, "missing or short x-studio-key");
      try {
        await ensureSchema();
        return await signIn(request, studio, pool, json);
      } catch (error) {
        console.error("auth error", error);
        return fail(500, "sign-in failed");
      }
    }

    // A signed-in device renews its token before it runs out (30 days), so
    // nobody is thrown out of sync while they are using the app.
    if (url.pathname.replace(/\/+$/, "") === "/auth/refresh") {
      if (request.method !== "POST") return fail(405, "method not allowed");
      if (!appKeyMatches(request)) return fail(401, "invalid apikey");
      const studio = studioOf(request);
      if (!studio) return fail(401, "missing or short x-studio-key");
      try {
        await ensureSchema();
        const token = (request.headers.get("x-user-token") ?? "").trim();
        const person = token ? await personOf(pool, studio, token) : null;
        if (!person) return fail(401, "sign in again");
        const fresh = issueToken(studio, person);
        return json(200, { ...fresh, role: person.role, staffId: person.staffId });
      } catch (error) {
        console.error("refresh error", error);
        return fail(500, "refresh failed");
      }
    }

    // Manager-only studio data kept out of sync (pay rates) — see private.ts.
    if (url.pathname.startsWith("/private/")) {
      if (!appKeyMatches(request)) return fail(401, "invalid apikey");
      const studio = studioOf(request);
      if (!studio) return fail(401, "missing or short x-studio-key");
      try {
        await ensureSchema();
        const token = (request.headers.get("x-user-token") ?? "").trim();
        const person = token ? await personOf(pool, studio, token) : null;
        if (!person) return fail(401, "sign in again");
        return await privateRoute(request, url, pool, studio, person, json);
      } catch (error) {
        console.error("private route error", error);
        return fail(500, "request failed");
      }
    }

    // The studio's public pages (booking, client reports, certificates, gift
    // cards) and the staff calls that publish them — see public.ts.
    if (url.pathname.startsWith("/public/")) {
      try {
        await ensureSchema();
        return await publicRoute(request, url, {
          pool,
          json,
          publicStudio: process.env.PUBLIC_STUDIO_ID || STUDIO_ID,
          staff: async (incoming) => {
            if (!appKeyMatches(incoming)) return fail(401, "invalid apikey");
            const studio = studioOf(incoming);
            if (!studio) return fail(401, "missing or short x-studio-key");
            const token = (incoming.headers.get("x-user-token") ?? "").trim();
            const person = token ? await personOf(pool, studio, token) : null;
            if (!person) return fail(401, "sign in again");
            return { studio, person };
          },
        });
      } catch (error) {
        console.error("public route error", error);
        return fail(500, "request failed");
      }
    }

    if (url.pathname.replace(/\/+$/, "") === "/assistant") {
      if (request.method !== "POST") return fail(405, "method not allowed");
      if (!appKeyMatches(request)) return fail(401, "invalid apikey");
      const studio = studioOf(request);
      if (!studio) return fail(401, "missing or short x-studio-key");
      try {
        await ensureSchema();
        const session = await sessionOf(request, studio);
        if (session === "refused") return fail(401, "sign in again");
        return await assistant(request, studio, pool, json, session?.role);
      } catch (error) {
        console.error("assistant route error", error);
        return fail(500, "assistant failed");
      }
    }

    if (url.pathname.replace(/\/+$/, "") !== "/rest/v1/sync_records") return fail(404, "not found");
    if (!appKeyMatches(request)) return fail(401, "invalid apikey");
    const studio = studioOf(request);
    if (!studio) return fail(401, "missing or short x-studio-key");
    if (rateLimited(studio)) return new Response(JSON.stringify({ message: "too many requests" }), {
      status: 429,
      headers: { ...CORS, "Content-Type": "application/json", "Retry-After": "30" },
    });

    try {
      await ensureSchema();
      const session = await sessionOf(request, studio);
      if (session === "refused") return fail(401, "sign in again");
      const respond = (response: Response): Response => {
        // Tell a device that its token no longer works, so it signs in again.
        if (request.headers.get("x-user-token") && !session) response.headers.set("x-user-session", "invalid");
        return response;
      };
      if (request.method === "GET") return respond(await pull(url, studio, session));
      if (request.method === "POST") return respond(await push(request, studio, session));
      return fail(405, "method not allowed");
    } catch (error) {
      console.error("sync error", error);
      return fail(500, "sync failed");
    }
  },
};
