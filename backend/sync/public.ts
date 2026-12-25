/**
 * The studio's public face: pages a client opens without an account.
 *
 *   GET  /public/studio                         name, contacts, bookable services
 *   GET  /public/availability?service=&date=    free start times on one day (Europe/Vilnius)
 *   POST /public/booking                        a client books: order in the calendar + lead
 *   GET  /public/link/<token>                   a published report, certificate or gift card
 *
 * Staff only (app key + studio key + signed-in token):
 *
 *   POST /public/publish   { kind: "report" | "certificate", jobId, product?, years? }
 *   POST /public/gift      { amount, buyer?, recipient?, message?, months? }
 *   POST /public/redeem    { token, amount, jobId? }
 *   POST /public/package   { title, visits, amount?, client?, months?, note? }
 *   POST /public/visit     { code | token, jobId? }   one visit off a package
 *   POST /public/revoke    { token }            (manager)
 *   GET  /public/settings                       online booking settings
 *   POST /public/settings  { enabled, hours, reviewUrl, bookingNote }   (manager)
 *   GET  /public/links?kind=                    what the studio has published
 *
 * What a public page can see is a snapshot the server builds itself from the
 * stored order, never data a device sends: a client link shows one order, by a
 * random 128-bit token, and nothing else. Availability answers "free / busy"
 * only — no names, cars or prices of other clients.
 */
import { randomBytes, randomUUID } from "node:crypto";

import type { Pool, PoolClient } from "pg";

import { serviceZoneID, type Zone } from "../../web-unique-detailing-ops/src/lib/zones.ts";

import type { Person } from "./access.ts";

export const PUBLIC_SQL = `
create table if not exists public_links (
  token       text        primary key,
  studio      text        not null,
  kind        text        not null,
  ref         text        not null,
  data        jsonb       not null,
  revoked     boolean     not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists public_links_ref on public_links (studio, kind, ref);
`;

type Json = (status: number, body: unknown) => Response;

const TIME_ZONE = "Europe/Vilnius";
const SLOT_MINUTES = 30;
/** Earliest booking: this many hours from now, so the desk can prepare. */
const LEAD_HOURS = 2;
const MAX_DAYS_AHEAD = 45;
/** Longer services (wraps, full ceramic) are agreed by phone: a request, not a slot. */
const MAX_BOOKABLE_HOURS = 9;
const MAX_ONLINE_BOOKINGS_PER_DAY = 40;
const MAX_FUTURE_BOOKINGS_PER_PHONE = 3;

/** Opening hours by weekday (0 = Sunday), local time. The studio can override them. */
const DEFAULT_HOURS: Record<number, [string, string] | null> = {
  0: null,
  1: ["09:00", "18:00"],
  2: ["09:00", "18:00"],
  3: ["09:00", "18:00"],
  4: ["09:00", "18:00"],
  5: ["09:00", "18:00"],
  6: ["10:00", "16:00"],
};

const DEFAULT_REVIEW_URL = "https://www.google.com/maps/search/?api=1&query=Unique+Motorworks+Klaip%C4%97da";

/* -------------------------------------------------------------------------- */
/* Small helpers                                                              */
/* -------------------------------------------------------------------------- */

const token = (): string => randomBytes(16).toString("base64url");

const text = (value: unknown, max: number): string =>
  typeof value === "string" ? value.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, max) : "";

const digits = (phone: string): string => phone.replace(/\D/g, "");

/** First name only: a link may be forwarded, the surname stays private. */
const firstName = (full: unknown): string => text(full, 80).split(/\s+/)[0] ?? "";

/** Minutes east of UTC in Vilnius at a moment (EET/EEST). */
export function zoneOffsetMinutes(at: Date): number {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: TIME_ZONE,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  }).formatToParts(at);
  const get = (type: string) => Number(parts.find((part) => part.type === type)?.value);
  const local = Date.UTC(get("year"), get("month") - 1, get("day"), get("hour"), get("minute"));
  return Math.round((local - at.getTime()) / 60_000);
}

/** A local wall-clock time in Vilnius as a real instant. */
export function localToUtc(date: string, time: string): Date {
  const [y, m, d] = date.split("-").map(Number);
  const [hh, mm] = time.split(":").map(Number);
  const guess = Date.UTC(y, m - 1, d, hh, mm);
  const first = guess - zoneOffsetMinutes(new Date(guess)) * 60_000;
  return new Date(guess - zoneOffsetMinutes(new Date(first)) * 60_000);
}

const localDate = (at: Date): string =>
  new Intl.DateTimeFormat("en-CA", { timeZone: TIME_ZONE, year: "numeric", month: "2-digit", day: "2-digit" }).format(at);

const weekday = (date: string): number => new Date(`${date}T12:00:00Z`).getUTCDay();

/** Easter Sunday (Gregorian), as YYYY-MM-DD. */
function easter(year: number): string {
  const a = year % 19, b = Math.floor(year / 100), c = year % 100;
  const d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25), g = Math.floor((b - f + 1) / 3);
  const h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4;
  const l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451);
  const month = Math.floor((h + l - 7 * m + 114) / 31), day = ((h + l - 7 * m + 114) % 31) + 1;
  return `${year}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
}

/** Lithuanian public holidays: the studio is closed, no online bookings. */
export function isHoliday(date: string): boolean {
  const year = Number(date.slice(0, 4));
  const fixed = ["01-01", "02-16", "03-11", "05-01", "06-24", "07-06", "08-15", "11-01", "11-02", "12-24", "12-25", "12-26"];
  if (fixed.includes(date.slice(5))) return true;
  const sunday = easter(year);
  const monday = new Date(Date.parse(`${sunday}T12:00:00Z`) + 86_400_000).toISOString().slice(0, 10);
  return date === sunday || date === monday;
}

/* -------------------------------------------------------------------------- */
/* Rate limits (per isolate; generous for people, tight for scripts)          */
/* -------------------------------------------------------------------------- */

const hits = new Map<string, number[]>();
export function limited(key: string, max: number, windowMs: number, now = Date.now()): boolean {
  const recent = (hits.get(key) ?? []).filter((at) => now - at < windowMs);
  recent.push(now);
  hits.set(key, recent);
  if (hits.size > 20_000) hits.clear();
  return recent.length > max;
}

const clientIp = (request: Request): string =>
  (request.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || request.headers.get("x-real-ip") || "unknown";

/* -------------------------------------------------------------------------- */
/* Reading the studio                                                         */
/* -------------------------------------------------------------------------- */

type Row = Record<string, unknown>;

async function collection(db: Pool | PoolClient, studio: string, name: string): Promise<Row[]> {
  const { rows } = await db.query(
    `select data from sync_records where studio = $1 and collection = $2 and deleted = false and data is not null`,
    [studio, name],
  );
  return rows.map((row) => row.data as Row);
}

async function record(db: Pool | PoolClient, studio: string, name: string, id: string): Promise<Row | null> {
  const { rows } = await db.query(
    `select data from sync_records where studio = $1 and collection = $2 and id = $3 and deleted = false`,
    [studio, name, id],
  );
  return (rows[0]?.data as Row | undefined) ?? null;
}

interface PublicSettings {
  enabled: boolean;
  hours: Record<number, [string, string] | null>;
  reviewUrl: string;
  bookingNote: string;
}

/** Optional record publicBooking/settings; every field falls back to the defaults. */
async function settings(db: Pool, studio: string): Promise<PublicSettings> {
  const stored = (await record(db, studio, "publicBooking", "settings")) ?? {};
  const hours = { ...DEFAULT_HOURS };
  const custom = stored.hours as Record<string, unknown> | undefined;
  if (custom && typeof custom === "object") {
    for (const [day, value] of Object.entries(custom)) {
      const index = Number(day);
      if (!(index >= 0 && index <= 6)) continue;
      if (value === null) hours[index] = null;
      else if (Array.isArray(value) && value.length === 2 && value.every((v) => typeof v === "string" && /^\d\d:\d\d$/.test(v))) {
        hours[index] = [value[0] as string, value[1] as string];
      }
    }
  }
  return {
    enabled: stored.enabled !== false,
    hours,
    reviewUrl: text(stored.reviewUrl, 400) || DEFAULT_REVIEW_URL,
    bookingNote: text(stored.bookingNote, 400),
  };
}

interface StudioCard {
  name: string;
  phone: string;
  email: string;
  address: string;
  website: string;
}

async function studioCard(db: Pool, studio: string): Promise<StudioCard> {
  // The studio's details live in meta/studioProfile (all platforms write it there).
  const profile = (await record(db, studio, "meta", "studioProfile")) ?? {};
  return {
    name: text(profile.name, 80) || "Unique Motorworks",
    phone: text(profile.phone, 40) || "+370 616 72999",
    email: text(profile.email, 120) || "labas@uniquemotorworks.lt",
    address: text(profile.address, 160) || "Priestočio g. 9, LT-92228 Klaipėda",
    website: text(profile.website, 120) || "uniquemotorworks.lt",
  };
}

interface Service {
  id: string;
  name: string;
  price: number;
  hours: number;
  zoneId: string | null;
  steps: string[];
}

const asService = (row: Row): Service | null => {
  const id = text(row.id, 80);
  const name = text(row.name, 120);
  const hours = Number(row.hours);
  if (!id || !name || !(hours > 0)) return null;
  return {
    id,
    name,
    price: Math.max(0, Math.round(Number(row.price) || 0)),
    hours,
    zoneId: typeof row.zoneId === "string" ? row.zoneId : null,
    steps: Array.isArray(row.steps) ? row.steps.filter((s): s is string => typeof s === "string").slice(0, 30) : [],
  };
};

interface Bay {
  id: string;
  zoneId: string;
  name: string;
  order: number;
}

interface Layout {
  zones: Zone[];
  bays: Bay[];
}

async function activeBays(db: Pool | PoolClient, studio: string): Promise<Layout> {
  const zoneRows = await collection(db, studio, "zones");
  const zones = new Map(zoneRows.map((zone) => [String(zone.id), zone]));
  const bays = (await collection(db, studio, "bays"))
    .filter((bay) => bay.active !== false && bay.archived !== true)
    .filter((bay) => {
      const zone = zones.get(String(bay.zoneId));
      return zone && zone.active !== false && zone.archived !== true;
    })
    .map((bay) => ({ id: String(bay.id), zoneId: String(bay.zoneId), name: text(bay.name, 60), order: Number(bay.order) || 0 }))
    .sort((a, b) => a.order - b.order);
  return { zones: zoneRows as unknown as Zone[], bays };
}

/** Busy intervals per bay (any order not deleted, whatever its status). */
async function busyByBay(db: Pool | PoolClient, studio: string, from: Date, to: Date): Promise<Map<string, Array<[number, number]>>> {
  const { rows } = await db.query(
    `select data->>'bayId' as bay_id, data->>'bay' as bay_number, data->>'start' as start, data->>'end' as finish
       from sync_records
      where studio = $1 and collection = 'jobs' and deleted = false
        and data->>'start' < $3 and data->>'end' > $2`,
    [studio, from.toISOString(), to.toISOString()],
  );
  const busy = new Map<string, Array<[number, number]>>();
  for (const row of rows) {
    const bay = row.bay_id || `bay-${row.bay_number}`;
    const start = Date.parse(row.start);
    const end = Date.parse(row.finish);
    if (!Number.isFinite(start) || !Number.isFinite(end)) continue;
    const list = busy.get(bay) ?? [];
    list.push([start, end]);
    busy.set(bay, list);
  }
  return busy;
}

const bookable = (service: Service): boolean => service.hours <= MAX_BOOKABLE_HOURS;

/** The bays a service can be done in: its zone, set in the price list or inferred from the name like the apps do. */
const baysFor = (service: Service, layout: Layout): Bay[] => {
  const zone = serviceZoneID({ name: service.name, zoneId: service.zoneId }, layout.zones);
  return zone ? layout.bays.filter((bay) => bay.zoneId === zone) : layout.bays;
};

const freeBay = (bays: Bay[], busy: Map<string, Array<[number, number]>>, start: number, end: number): Bay | null =>
  bays.find((bay) => !(busy.get(bay.id) ?? []).some(([s, e]) => s < end && e > start)) ?? null;

/** Free start times on a local date for a service. */
export function slotsFor(
  date: string,
  service: Service,
  hours: Record<number, [string, string] | null>,
  layout: Layout,
  busy: Map<string, Array<[number, number]>>,
  now = Date.now(),
): string[] {
  const open = isHoliday(date) ? null : hours[weekday(date)];
  if (!open || !bookable(service)) return [];
  const candidates = baysFor(service, layout);
  if (!candidates.length) return [];
  const opens = localToUtc(date, open[0]).getTime();
  const closes = localToUtc(date, open[1]).getTime();
  const duration = Math.round(service.hours * 60) * 60_000;
  const earliest = now + LEAD_HOURS * 3_600_000;
  const slots: string[] = [];
  for (let start = opens; start + duration <= closes; start += SLOT_MINUTES * 60_000) {
    if (start < earliest) continue;
    if (freeBay(candidates, busy, start, start + duration)) slots.push(new Date(start).toISOString());
  }
  return slots;
}

/* -------------------------------------------------------------------------- */
/* Public endpoints                                                           */
/* -------------------------------------------------------------------------- */

async function studioInfo(pool: Pool, studio: string, json: Json): Promise<Response> {
  const [card, config, services] = await Promise.all([
    studioCard(pool, studio),
    settings(pool, studio),
    collection(pool, studio, "services"),
  ]);
  const list = services
    .map(asService)
    .filter((s): s is Service => s !== null)
    .sort((a, b) => a.name.localeCompare(b.name, "lt"))
    .map((s) => ({ id: s.id, name: s.name, price: s.price, hours: s.hours, bookable: bookable(s), steps: s.steps }));
  return json(200, {
    studio: card,
    booking: {
      enabled: config.enabled,
      hours: config.hours,
      note: config.bookingNote,
      maxDaysAhead: MAX_DAYS_AHEAD,
      holidays: Array.from({ length: MAX_DAYS_AHEAD + 1 }, (_, i) => localDate(new Date(Date.now() + i * 86_400_000))).filter(isHoliday),
    },
    reviewUrl: config.reviewUrl,
    services: list,
  });
}

async function availability(url: URL, pool: Pool, studio: string, json: Json): Promise<Response> {
  const date = url.searchParams.get("date") ?? "";
  if (!/^\d{4}-\d\d-\d\d$/.test(date)) return json(400, { message: "date must be YYYY-MM-DD" });
  const today = localDate(new Date());
  const last = localDate(new Date(Date.now() + MAX_DAYS_AHEAD * 86_400_000));
  if (date < today || date > last) return json(200, { date, slots: [] });
  const service = asService((await record(pool, studio, "services", url.searchParams.get("service") ?? "")) ?? {});
  if (!service) return json(404, { message: "service not found" });
  const config = await settings(pool, studio);
  if (!config.enabled) return json(200, { date, slots: [] });
  const layout = await activeBays(pool, studio);
  const dayStart = localToUtc(date, "00:00");
  const dayEnd = new Date(dayStart.getTime() + 36 * 3_600_000);
  const busy = await busyByBay(pool, studio, dayStart, dayEnd);
  return json(200, { date, slots: slotsFor(date, service, config.hours, layout, busy) });
}

async function booking(request: Request, pool: Pool, studio: string, json: Json): Promise<Response> {
  let body: Row;
  try {
    const raw = await request.text();
    if (raw.length > 8_000) return json(413, { message: "too large" });
    body = JSON.parse(raw) as Row;
  } catch {
    return json(400, { message: "invalid JSON" });
  }
  // A hidden field people never fill in; scripts do.
  if (text(body.website, 200)) return json(200, { ok: true, kind: "request" });
  const name = text(body.name, 80);
  const phone = text(body.phone, 40);
  const vehicle = text(body.vehicle, 80);
  const plate = text(body.plate, 16).toUpperCase();
  const note = text(body.note, 600);
  if (name.length < 2) return json(400, { message: "name" });
  if (digits(phone).length < 7 || digits(phone).length > 15) return json(400, { message: "phone" });
  if (body.consent !== true) return json(400, { message: "consent" });

  const service = asService((await record(pool, studio, "services", text(body.serviceId, 80))) ?? {});
  if (!service) return json(404, { message: "service not found" });
  const config = await settings(pool, studio);
  if (!config.enabled) return json(403, { message: "online booking is off" });

  const now = new Date();
  const nowIso = now.toISOString();
  const startAt = typeof body.start === "string" ? new Date(body.start) : null;
  const wantsSlot = startAt !== null && Number.isFinite(startAt.getTime());

  const client = await pool.connect();
  try {
    await client.query("begin");
    // One booking at a time per studio: two clients never get the same bay.
    await client.query("select pg_advisory_xact_lock(84212002, hashtext($1))", [studio]);

    const { rows: counted } = await client.query(
      `select count(*)::int as n from sync_records
        where studio = $1 and collection = 'leads' and device = 'public-booking' and updated_at > now() - interval '1 day'`,
      [studio],
    );
    if ((counted[0]?.n ?? 0) >= MAX_ONLINE_BOOKINGS_PER_DAY) {
      await client.query("rollback");
      return json(429, { message: "too many bookings today" });
    }

    // One phone number cannot hold more than a few future online bookings.
    const { rows: samePhone } = await client.query(
      `select count(*)::int as n from sync_records
        where studio = $1 and collection = 'jobs' and device = 'public-booking' and deleted = false
          and data->>'end' > $2 and right(regexp_replace(coalesce(data->>'customerPhone', ''), '[^0-9]', '', 'g'), 8) = $3`,
      [studio, nowIso, digits(phone).slice(-8)],
    );
    if ((samePhone[0]?.n ?? 0) >= MAX_FUTURE_BOOKINGS_PER_PHONE) {
      await client.query("rollback");
      return json(429, { message: "too many bookings for this phone" });
    }

    // The client: found by phone number, or created.
    const customers = await collection(client, studio, "customers");
    let customer = customers.find((row) => digits(String(row.phone ?? "")).slice(-8) === digits(phone).slice(-8));
    const rows: Array<{ collection: string; id: string; data: Row }> = [];
    if (!customer) {
      customer = { id: randomUUID(), fullName: name, phone, email: "", note: "", createdAt: nowIso };
      rows.push({ collection: "customers", id: String(customer.id), data: customer });
    }

    let job: Row | null = null;
    let bayName = "";
    if (wantsSlot && bookable(service)) {
      const start = startAt!.getTime();
      const end = start + Math.round(service.hours * 60) * 60_000;
      const date = localDate(startAt!);
      const layout = await activeBays(client, studio);
      const busy = await busyByBay(client, studio, new Date(start - 86_400_000), new Date(end + 86_400_000));
      const slots = slotsFor(date, service, config.hours, layout, busy);
      if (!slots.includes(startAt!.toISOString())) {
        await client.query("rollback");
        return json(409, { message: "slot taken" });
      }
      const bay = freeBay(baysFor(service, layout), busy, start, end)!;
      bayName = bay.name;
      const legacy = /^bay-(\d+)$/.exec(bay.id);
      job = {
        id: randomUUID(),
        vehicle: vehicle || "—",
        plate,
        customerName: String(customer.fullName ?? name),
        customerPhone: String(customer.phone ?? phone),
        service: service.name,
        bay: legacy ? Number(legacy[1]) : bay.order,
        bayId: bay.id,
        start: new Date(start).toISOString(),
        end: new Date(end).toISOString(),
        price: service.price,
        status: "scheduled",
        assetName: "",
        assignedTo: "",
        steps: service.steps.map((title) => ({ id: randomUUID(), title, isDone: false, elapsedSeconds: 0, startedAt: null })),
        materials: [],
        photos: [],
        // The name typed in the form, when the phone belongs to a client on file
        // under another name: the desk sees it and calls to check.
        notes: [
          `🌐 Online rezervacija`,
          String(customer.fullName ?? "").trim().toLocaleLowerCase("lt") !== name.toLocaleLowerCase("lt") ? `Formoje įvesta: ${name}` : "",
          note,
        ].filter(Boolean).join(" · "),
        completedAt: null,
        clientID: String(customer.id),
        vehicleID: null,
        discount: 0,
        offerId: null,
        offerName: null,
        discountReason: null,
        checkIn: null,
        handover: null,
        invoice: null,
        history: [
          {
            id: randomUUID(),
            date: nowIso,
            title: "Užsakymas sukurtas internetu",
            detail: `${service.name}, ${bay.name}${note ? ` · ${note}` : ""}`,
            actor: "Online",
          },
        ],
      };
      rows.push({ collection: "jobs", id: String(job.id), data: job });
    }

    const lead: Row = {
      id: randomUUID(),
      fullName: name,
      phone,
      vehicleModel: [vehicle, plate].filter(Boolean).join(" · "),
      serviceName: service.name,
      source: "site",
      // A request without a time: the desk calls back within the hour.
      callbackAt: job ? null : new Date(Date.now() + 3_600_000).toISOString(),
      note: job ? `Užsakyta internetu: ${localDate(startAt!)} ${new Intl.DateTimeFormat("lt-LT", { timeZone: TIME_ZONE, hour: "2-digit", minute: "2-digit" }).format(startAt!)}${note ? ` · ${note}` : ""}` : note || "Prašo perskambinti",
      createdAt: nowIso,
      isConverted: job !== null,
      convertedJobID: job ? job.id : null,
    };
    rows.push({ collection: "leads", id: String(lead.id), data: lead });

    const stamp = Date.now();
    for (const row of rows) {
      await client.query(
        `insert into sync_records (studio, collection, id, data, deleted, client_ts, device)
         values ($1, $2, $3, $4::jsonb, false, $5, 'public-booking')`,
        [studio, row.collection, row.id, JSON.stringify(row.data), stamp],
      );
    }
    await client.query("commit");
    return json(201, {
      ok: true,
      kind: job ? "booking" : "request",
      start: job?.start ?? null,
      end: job?.end ?? null,
      service: service.name,
      bay: bayName,
    });
  } catch (error) {
    await client.query("rollback").catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

async function readLink(tokenValue: string, pool: Pool, json: Json): Promise<Response> {
  if (!/^[A-Za-z0-9_-]{16,40}$/.test(tokenValue)) return json(404, { message: "not found" });
  const { rows } = await pool.query(`select kind, data, revoked, created_at, updated_at from public_links where token = $1`, [tokenValue]);
  const row = rows[0];
  if (!row) return json(404, { message: "not found" });
  if (row.revoked) return json(410, { message: "revoked", kind: row.kind });
  return json(200, { kind: row.kind, ...row.data, publishedAt: row.updated_at });
}

/* -------------------------------------------------------------------------- */
/* Staff endpoints                                                            */
/* -------------------------------------------------------------------------- */

const PRODUCTS: Record<string, { lt: string; en: string; ru: string }> = {
  ceramic: { lt: "Keraminė danga", en: "Ceramic coating", ru: "Керамическое покрытие" },
  ppf: { lt: "Apsauginė plėvelė (PPF)", en: "Paint protection film (PPF)", ru: "Защитная плёнка (PPF)" },
  wrap: { lt: "Spalvos keitimo plėvelė", en: "Colour change wrap", ru: "Плёнка для смены цвета" },
  tint: { lt: "Langų tamsinimas", en: "Window tint", ru: "Тонировка стёкол" },
  polish: { lt: "Kėbulo poliravimas", en: "Paint correction", ru: "Полировка кузова" },
  interior: { lt: "Salono apsauga", en: "Interior protection", ru: "Защита салона" },
};

async function body(request: Request): Promise<Row | null> {
  try {
    const raw = await request.text();
    if (raw.length > 20_000) return null;
    const parsed = JSON.parse(raw) as unknown;
    return parsed && typeof parsed === "object" ? (parsed as Row) : null;
  } catch {
    return null;
  }
}

async function upsertLink(pool: Pool, studio: string, kind: string, ref: string, data: Row, reuse: boolean): Promise<string> {
  if (reuse) {
    const { rows } = await pool.query(
      `update public_links set data = $4::jsonb, updated_at = now(), revoked = false
        where studio = $1 and kind = $2 and ref = $3 returning token`,
      [studio, kind, ref, JSON.stringify(data)],
    );
    if (rows[0]) return String(rows[0].token);
  }
  const value = token();
  await pool.query(`insert into public_links (token, studio, kind, ref, data) values ($1, $2, $3, $4, $5::jsonb)`, [
    value,
    studio,
    kind,
    ref,
    JSON.stringify(data),
  ]);
  return value;
}

/** Report and certificate snapshots, built from the stored order. */
async function publish(request: Request, pool: Pool, studio: string, json: Json): Promise<Response> {
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const kind = input.kind === "certificate" ? "certificate" : input.kind === "report" ? "report" : "";
  if (!kind) return json(400, { message: "kind" });
  const jobId = text(input.jobId, 80);
  const job = await record(pool, studio, "jobs", jobId);
  if (!job) return json(404, { message: "order not found" });
  const [card, config] = await Promise.all([studioCard(pool, studio), settings(pool, studio)]);
  const base = {
    studio: card,
    reviewUrl: config.reviewUrl,
    vehicle: text(job.vehicle, 80),
    plate: text(job.plate, 16),
    client: firstName(job.customerName),
    service: text(job.service, 120),
    date: text(job.completedAt, 40) || text((job.handover as Row | null)?.handedAt, 40) || text(job.end, 40),
  };

  if (kind === "report") {
    const photos = (Array.isArray(job.photos) ? (job.photos as Row[]) : [])
      .filter((photo) => typeof photo.data === "string" && (photo.data as string).startsWith("data:image/"))
      .sort((a, b) => String(a.date).localeCompare(String(b.date)))
      .slice(-16)
      .map((photo) => ({ stage: photo.stage === "after" ? "after" : "before", data: photo.data as string, date: text(photo.date, 40) }));
    const steps = (Array.isArray(job.steps) ? (job.steps as Row[]) : []).filter((step) => step.isDone === true).map((step) => text(step.title, 120));
    const data = { ...base, steps, photos, note: text(input.note, 600) };
    const value = await upsertLink(pool, studio, "report", jobId, data, true);
    return json(200, { token: value, kind });
  }

  const product = typeof input.product === "string" && PRODUCTS[input.product] ? input.product : "ceramic";
  const years = Math.min(Math.max(Math.round(Number(input.years) || 1), 1), 10);
  const issued = new Date();
  const until = new Date(issued);
  until.setFullYear(until.getFullYear() + years);
  const existing = await pool.query(
    `select token, data from public_links where studio = $1 and kind = 'certificate' and ref = $2 and revoked = false`,
    [studio, `${jobId}:${product}`],
  );
  let number = existing.rows[0] ? String((existing.rows[0].data as Row).number) : "";
  if (!number) {
    const { rows } = await pool.query(`select count(*)::int as n from public_links where studio = $1 and kind = 'certificate'`, [studio]);
    number = `UM-${issued.getFullYear()}-${String((rows[0]?.n ?? 0) + 1).padStart(4, "0")}`;
  }
  const data = {
    ...base,
    number,
    product,
    productTitle: PRODUCTS[product],
    years,
    issuedAt: issued.toISOString(),
    validUntil: until.toISOString(),
    care: text(input.care, 600),
  };
  const value = await upsertLink(pool, studio, "certificate", `${jobId}:${product}`, data, true);
  return json(200, { token: value, kind, number });
}

const giftCode = (): string => {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = randomBytes(8);
  let out = "";
  for (let i = 0; i < 8; i += 1) out += alphabet[bytes[i] % alphabet.length];
  return `${out.slice(0, 4)}-${out.slice(4)}`;
};

async function createGift(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  if (person.role === "master") return json(403, { message: "reception or manager" });
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const amount = Math.round(Number(input.amount));
  if (!(amount >= 500 && amount <= 1_000_000)) return json(400, { message: "amount" });
  const months = Math.min(Math.max(Math.round(Number(input.months) || 12), 1), 36);
  const issued = new Date();
  const until = new Date(issued);
  until.setMonth(until.getMonth() + months);
  const code = giftCode();
  const card = await studioCard(pool, studio);
  const data = {
    studio: card,
    code,
    amount,
    balance: amount,
    buyer: text(input.buyer, 80),
    recipient: text(input.recipient, 80),
    message: text(input.message, 300),
    issuedAt: issued.toISOString(),
    validUntil: until.toISOString(),
    issuedBy: person.email,
    redemptions: [] as Row[],
  };
  const value = await upsertLink(pool, studio, "gift", code, data, false);
  return json(201, { token: value, code, amount, validUntil: data.validUntil });
}

async function redeemGift(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  if (person.role === "master") return json(403, { message: "reception or manager" });
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const amount = Math.round(Number(input.amount));
  if (!(amount > 0)) return json(400, { message: "amount" });
  const key = text(input.token, 40);
  const code = text(input.code, 12).toUpperCase();
  const client = await pool.connect();
  try {
    await client.query("begin");
    const { rows } = await client.query(
      `select token, data, revoked from public_links
        where studio = $1 and kind = 'gift' and (token = $2 or ref = $3) for update`,
      [studio, key || "-", code || "-"],
    );
    const row = rows[0];
    if (!row) {
      await client.query("rollback");
      return json(404, { message: "gift card not found" });
    }
    const data = row.data as Row;
    if (row.revoked) {
      await client.query("rollback");
      return json(410, { message: "revoked" });
    }
    if (Date.parse(String(data.validUntil)) < Date.now()) {
      await client.query("rollback");
      return json(410, { message: "expired" });
    }
    const balance = Number(data.balance) || 0;
    if (amount > balance) {
      await client.query("rollback");
      return json(409, { message: "balance", balance });
    }
    const redemptions = Array.isArray(data.redemptions) ? (data.redemptions as Row[]) : [];
    redemptions.push({ amount, at: new Date().toISOString(), by: person.email, jobId: text(input.jobId, 80) || null });
    const next = { ...data, balance: balance - amount, redemptions };
    await client.query(`update public_links set data = $2::jsonb, updated_at = now() where token = $1`, [row.token, JSON.stringify(next)]);
    await client.query("commit");
    return json(200, { ok: true, balance: balance - amount, code: data.code });
  } catch (error) {
    await client.query("rollback").catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

/** A prepaid package: N visits of a service (e.g. 4 washes, a year of coating care). */
async function createPackage(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  if (person.role === "master") return json(403, { message: "reception or manager" });
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const title = text(input.title, 120);
  const visits = Math.round(Number(input.visits));
  if (title.length < 2) return json(400, { message: "title" });
  if (!(visits >= 1 && visits <= 100)) return json(400, { message: "visits" });
  const amount = Math.max(0, Math.round(Number(input.amount) || 0));
  const months = Math.min(Math.max(Math.round(Number(input.months) || 12), 1), 36);
  const issued = new Date();
  const until = new Date(issued);
  until.setMonth(until.getMonth() + months);
  const code = giftCode();
  const data = {
    studio: await studioCard(pool, studio),
    code,
    title,
    visits,
    remaining: visits,
    amount,
    client: firstName(input.client),
    note: text(input.note, 300),
    issuedAt: issued.toISOString(),
    validUntil: until.toISOString(),
    issuedBy: person.email,
    uses: [] as Row[],
  };
  const value = await upsertLink(pool, studio, "package", code, data, false);
  return json(201, { token: value, code, visits, validUntil: data.validUntil });
}

async function useVisit(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const key = text(input.token, 40);
  const code = text(input.code, 12).toUpperCase();
  const client = await pool.connect();
  try {
    await client.query("begin");
    const { rows } = await client.query(
      `select token, data, revoked from public_links
        where studio = $1 and kind = 'package' and (token = $2 or ref = $3) for update`,
      [studio, key || "-", code || "-"],
    );
    const row = rows[0];
    const refuse = async (status: number, message: string, extra: Row = {}) => {
      await client.query("rollback");
      return json(status, { message, ...extra });
    };
    if (!row) return refuse(404, "package not found");
    const data = row.data as Row;
    if (row.revoked) return refuse(410, "revoked");
    if (Date.parse(String(data.validUntil)) < Date.now()) return refuse(410, "expired");
    const remaining = Number(data.remaining) || 0;
    if (remaining <= 0) return refuse(409, "no visits left", { remaining: 0 });
    const uses = Array.isArray(data.uses) ? (data.uses as Row[]) : [];
    uses.push({ at: new Date().toISOString(), by: person.email, jobId: text(input.jobId, 80) || null });
    const next = { ...data, remaining: remaining - 1, uses };
    await client.query(`update public_links set data = $2::jsonb, updated_at = now() where token = $1`, [row.token, JSON.stringify(next)]);
    await client.query("commit");
    return json(200, { ok: true, remaining: remaining - 1, visits: data.visits, code: data.code, title: data.title });
  } catch (error) {
    await client.query("rollback").catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

/** The online booking settings, as the manager sees and edits them. */
async function readSettings(pool: Pool, studio: string, json: Json): Promise<Response> {
  const config = await settings(pool, studio);
  return json(200, { ...config, defaultReviewUrl: DEFAULT_REVIEW_URL });
}

async function saveSettings(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  if (person.role !== "manager") return json(403, { message: "manager only" });
  const input = await body(request);
  if (!input) return json(400, { message: "invalid JSON" });
  const hours: Record<string, [string, string] | null> = {};
  const given = input.hours as Record<string, unknown> | undefined;
  for (let day = 0; day <= 6; day += 1) {
    const value = given?.[String(day)];
    if (value === null) hours[day] = null;
    else if (Array.isArray(value) && value.length === 2 && value.every((v) => typeof v === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(v)) && value[0] < value[1]) {
      hours[day] = [value[0] as string, value[1] as string];
    } else {
      return json(400, { message: `hours for day ${day}` });
    }
  }
  const reviewUrl = text(input.reviewUrl, 400);
  if (reviewUrl && !/^https:\/\/[^\s]+$/.test(reviewUrl)) return json(400, { message: "reviewUrl must start with https://" });
  const data = {
    enabled: input.enabled !== false,
    hours,
    reviewUrl,
    bookingNote: text(input.bookingNote, 400),
    updatedBy: person.email,
    updatedAt: new Date().toISOString(),
  };
  await pool.query(
    `insert into sync_records (studio, collection, id, data, deleted, client_ts, device)
     values ($1, 'publicBooking', 'settings', $2::jsonb, false, $3, 'public-settings')
     on conflict (studio, collection, id) do update set data = excluded.data, deleted = false, client_ts = excluded.client_ts, device = excluded.device`,
    [studio, JSON.stringify(data), Date.now()],
  );
  return json(200, { ok: true, ...(await settings(pool, studio)) });
}

async function revoke(request: Request, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  if (person.role !== "manager") return json(403, { message: "manager only" });
  const input = await body(request);
  const key = text(input?.token, 40);
  const { rowCount } = await pool.query(`update public_links set revoked = true, updated_at = now() where studio = $1 and token = $2`, [studio, key]);
  return rowCount ? json(200, { ok: true }) : json(404, { message: "not found" });
}

async function listLinks(url: URL, pool: Pool, studio: string, person: Person, json: Json): Promise<Response> {
  const kind = url.searchParams.get("kind") ?? "";
  const ref = url.searchParams.get("ref") ?? "";
  // Gift cards and packages carry amounts: masters see only an order's report
  // and certificate (they may still mark package visits by code).
  const master = person.role === "master";
  if (master && !(kind === "report" || kind === "certificate" || (kind === "" && ref !== ""))) {
    return json(403, { message: "reception or manager" });
  }
  const { rows } = await pool.query(
    `select token, kind, ref, revoked, created_at, updated_at,
            data - 'photos' - 'studio' as data
       from public_links
      where studio = $1 and ($2 = '' or kind = $2) and ($3 = '' or ref = $3 or ref like $3 || ':%')
        and ($4 = false or kind in ('report', 'certificate'))
      order by created_at desc
      limit 300`,
    [studio, kind, ref, master],
  );
  return json(200, rows);
}

/* -------------------------------------------------------------------------- */
/* Router                                                                     */
/* -------------------------------------------------------------------------- */

export interface PublicDeps {
  pool: Pool;
  json: Json;
  /** The studio the public site belongs to (one studio: Unique Motorworks). */
  publicStudio: string;
  /** For staff routes: the caller's studio and person, or a refusal response. */
  staff: (request: Request) => Promise<{ studio: string; person: Person } | Response>;
}

export async function publicRoute(request: Request, url: URL, deps: PublicDeps): Promise<Response> {
  const { pool, json, publicStudio } = deps;
  const path = url.pathname.replace(/\/+$/, "");
  const ip = clientIp(request);

  if (request.method === "GET" && path === "/public/studio") {
    if (limited(`studio:${ip}`, 120, 60_000)) return json(429, { message: "too many requests" });
    return studioInfo(pool, publicStudio, json);
  }
  if (request.method === "GET" && path === "/public/availability") {
    if (limited(`slots:${ip}`, 120, 60_000)) return json(429, { message: "too many requests" });
    return availability(url, pool, publicStudio, json);
  }
  if (request.method === "POST" && path === "/public/booking") {
    // Per address, and a ceiling for the whole server (an address can be faked).
    if (limited(`book:${ip}`, 5, 3_600_000) || limited("book:all", 30, 3_600_000)) return json(429, { message: "too many requests" });
    return booking(request, pool, publicStudio, json);
  }
  if (request.method === "GET" && path.startsWith("/public/link/")) {
    if (limited(`link:${ip}`, 120, 60_000)) return json(429, { message: "too many requests" });
    return readLink(path.slice("/public/link/".length), pool, json);
  }

  const staffRoutes = ["/public/publish", "/public/gift", "/public/redeem", "/public/package", "/public/visit", "/public/revoke", "/public/links", "/public/settings"];
  if (!staffRoutes.includes(path)) return json(404, { message: "not found" });
  const caller = await deps.staff(request);
  if (caller instanceof Response) return caller;
  if (limited(`staff:${caller.studio}`, 120, 60_000)) return json(429, { message: "too many requests" });
  if (request.method === "POST" && path === "/public/publish") return publish(request, pool, caller.studio, json);
  if (request.method === "POST" && path === "/public/gift") return createGift(request, pool, caller.studio, caller.person, json);
  if (request.method === "POST" && path === "/public/redeem") return redeemGift(request, pool, caller.studio, caller.person, json);
  if (request.method === "POST" && path === "/public/package") return createPackage(request, pool, caller.studio, caller.person, json);
  if (request.method === "POST" && path === "/public/visit") return useVisit(request, pool, caller.studio, caller.person, json);
  if (request.method === "POST" && path === "/public/revoke") return revoke(request, pool, caller.studio, caller.person, json);
  if (request.method === "GET" && path === "/public/links") return listLinks(url, pool, caller.studio, caller.person, json);
  if (request.method === "GET" && path === "/public/settings") return readSettings(pool, caller.studio, json);
  if (request.method === "POST" && path === "/public/settings") return saveSettings(request, pool, caller.studio, caller.person, json);
  return json(405, { message: "method not allowed" });
}
