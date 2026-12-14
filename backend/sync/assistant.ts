/**
 * POST /assistant — Senis' "big brain".
 *
 * The apps answer known commands on the device (instant, offline). When Senis
 * on the device doesn't understand a question, the app asks here: the studio's
 * own synced records (read server-side, same studio-key auth as /sync) plus the
 * question go to a language model through the Neon AI Gateway.
 *
 * Safety:
 * - Read-only. The model only writes an answer; anything that changes data
 *   still goes through the on-device engine with the user's confirmation.
 * - Only an allowlist of collections is sent, with secrets stripped
 *   (password hashes, salts, PINs, tokens, signatures, photos never leave).
 * - Per-studio rate limit; input size limits; 25 s timeout.
 * - Without NEON_AI_GATEWAY_* the endpoint answers 503 and the app keeps its
 *   on-device reply.
 */
import type { Pool } from "pg";

import { deniedCollections, type Role } from "./access.ts";

const COLLECTIONS: Record<string, number> = {
  jobs: 80,
  customers: 60,
  vehicles: 40,
  services: 40,
  staff: 40,
  shifts: 40,
  payments: 80,
  inventory: 60,
  movements: 40,
  leads: 40,
  senis: 60,
  studioProfile: 1,
};

const SECRET_KEY = /hash|salt|password|passcode|pin$|^pin|token|secret|signature|photo|image|file|base64|iterations|algorithm/i;
const MAX_CONTEXT = 60_000;
const LIMIT_PER_MINUTE = 20;
const hits = new Map<string, number[]>();

const clean = (value: unknown, depth = 0): unknown => {
  if (depth > 4) return undefined;
  if (typeof value === "string") return value.length > 300 ? `${value.slice(0, 300)}…` : value;
  if (Array.isArray(value)) return value.slice(0, 30).map((item) => clean(item, depth + 1));
  if (value && typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, item] of Object.entries(value as Record<string, unknown>)) {
      if (SECRET_KEY.test(key)) continue;
      const cleaned = clean(item, depth + 1);
      if (cleaned !== undefined && cleaned !== null && cleaned !== "") out[key] = cleaned;
    }
    return out;
  }
  return value;
};

const rateLimited = (studio: string): boolean => {
  const now = Date.now();
  const recent = (hits.get(studio) ?? []).filter((t) => now - t < 60_000);
  recent.push(now);
  hits.set(studio, recent);
  return recent.length > LIMIT_PER_MINUTE;
};

export async function studioContext(pool: Pool, studio: string, hidden: readonly string[] = []): Promise<string> {
  const parts: string[] = [];
  for (const [collection, limit] of Object.entries(COLLECTIONS)) {
    if (hidden.includes(collection)) continue;
    const { rows } = await pool.query(
      `select data from sync_records
        where studio = $1 and collection = $2 and not deleted
        order by updated_at desc nulls last
        limit $3`,
      [studio, collection, limit],
    );
    if (!rows.length) continue;
    parts.push(`## ${collection} (${rows.length})\n${JSON.stringify(rows.map((row) => clean(row.data)))}`);
  }
  const text = parts.join("\n\n");
  return text.length > MAX_CONTEXT ? `${text.slice(0, MAX_CONTEXT)}\n…(truncated)` : text;
}

const LANGUAGE: Record<string, string> = { lt: "Lithuanian", en: "English", ru: "Russian" };

const systemPrompt = (lang: string, now: string, role: string, name: string) => `You are Senis, the digital colleague inside the Unique Motorworks staff app (a car detailing studio in Klaipėda, Lithuania).
You talk to a staff member: ${name || "unknown"} (role: ${role || "unknown"}).
Current local date and time: ${now}.
Reply in ${LANGUAGE[lang] ?? "Lithuanian"} — the language the person wrote in.

How you work:
- Answer from the STUDIO DATA below. It is the studio's real, live data (orders = "jobs", clients = "customers", prices in cents → divide by 100 and show €, timestamps are ISO strings or ms since epoch).
- Be concrete and useful like an experienced studio manager: give the number, names, plates, amounts, dates; then one short practical next step if it helps.
- Never invent orders, clients, prices, suppliers or figures that are not in the data. If the data doesn't contain it, say so plainly.
- You DO the work. When the person wants something done, or when an action clearly follows from the question, add at the very end one line per action, each starting with "DO: " followed by ONE command in Lithuanian from this list (fill in the real details). The app shows it with a confirm button and performs it after the person confirms — never claim it is already done; say "paruošiau" / "prepared".
  DO: Nauja rezervacija <paslauga> <diena> <laikas> <automobilis> <numeris> klientas <vardas> <telefonas>
  DO: Naujas klientas <vardas pavardė> <telefonas> [<markė modelis> <valst. numeris>]   (also adds a car to an existing client with that phone)
  DO: Nauja užklausa <vardas> <telefonas> <ko nori>
  DO: Sukurk užduotį <tekstas> [rytoj | iki <diena>] [meistrui <vardas>]
  DO: Primink <kada, pvz. rytoj 9:00> <ką>
  DO: Atsimink <faktas>
  DO: Užsakyk iš tiekėjų
  DO: Gavome <kiekis> <medžiaga>
  DO: Pradėk pamainą | DO: Baik pamainą
  DO: Atidaryk <sandėlis | kainoraštis | darbuotojai | klientai | užsakymai | grafikas>
  Also allowed, to show live lists inside the app: DO: Skolos | DO: Kas vėluoja? | DO: Kas paruošta atsiimti? | DO: Grafikas rytoj | DO: Laisvas laikas rytoj | DO: Ko trūksta sandėlyje? | DO: Kam perskambinti? | DO: Ataskaita už savaitę | DO: Darbo krūvis | DO: Mano užduotys | DO: Ką moki?
  At most 3 DO lines. No DO line when nothing needs doing. Deleting records is not possible.
- If the person asks what you can do, list your abilities concretely (look up anything in the studio data; bookings, clients, enquiries, tasks, reminders, notes, stock receipts and supplier orders, shifts, reports, schedule, debts, workload) and add "DO: Ką moki?".
- Respect roles: if role is "master" or "reception", do not reveal revenue, totals of payments or margins.
- Keep it short: at most ~8 lines, plain text, simple dashes for lists, no markdown headings, no code.`;

/** ASSISTANT_MODEL (comma-separated) overrides; otherwise the strongest available model is used. */
export const models = (): string[] => {
  const configured = (process.env.ASSISTANT_MODEL ?? "").split(",").map((m) => m.trim()).filter(Boolean);
  return configured.length ? configured : ["claude-sonnet-5-5", "claude-sonnet-4-6", "claude-haiku-5-5", "claude-haiku-4-5"];
};

interface AssistantBody {
  question?: unknown;
  lang?: unknown;
  now?: unknown;
  role?: unknown;
  name?: unknown;
  history?: unknown;
}

export async function assistant(
  request: Request,
  studio: string,
  pool: Pool,
  json: (status: number, body: unknown) => Response,
  /** The signed-in person's role from the server session; wins over what the app says. */
  verifiedRole?: string,
): Promise<Response> {
  // Any OpenAI-compatible server works: the Neon AI Gateway, or a free
  // open-source model on your own machine (Ollama, llama.cpp server, LM Studio)
  // via ASSISTANT_BASE_URL (e.g. https://your-tunnel.example → Ollama :11434).
  const base = process.env.ASSISTANT_BASE_URL || process.env.NEON_AI_GATEWAY_BASE_URL;
  const token = process.env.ASSISTANT_API_KEY || process.env.NEON_AI_GATEWAY_TOKEN || (process.env.ASSISTANT_BASE_URL ? "local" : "");
  if (!base || !token) return json(503, { message: "ai unavailable" });
  if (rateLimited(studio)) return json(429, { message: "too many questions, wait a minute" });

  let body: AssistantBody;
  try {
    body = (await request.json()) as AssistantBody;
  } catch {
    return json(400, { message: "invalid json" });
  }
  const question = typeof body.question === "string" ? body.question.trim().slice(0, 1000) : "";
  if (!question) return json(400, { message: "question is required" });
  const lang = typeof body.lang === "string" && body.lang in LANGUAGE ? body.lang : "lt";
  const now = typeof body.now === "string" ? body.now.slice(0, 60) : new Date().toISOString();
  const role = verifiedRole ?? (typeof body.role === "string" ? body.role.slice(0, 20) : "");
  const name = typeof body.name === "string" ? body.name.slice(0, 80) : "";
  const history = Array.isArray(body.history)
    ? body.history
        .slice(-6)
        .filter((m): m is { from: string; text: string } => !!m && typeof m === "object" && typeof (m as { text?: unknown }).text === "string")
        .map((m) => ({ role: m.from === "me" ? ("user" as const) : ("assistant" as const), content: m.text.slice(0, 600) }))
    : [];

  // A verified role only sees (and lets the model see) what that role may read.
  const context = await studioContext(pool, studio, verifiedRole ? deniedCollections(verifiedRole as Role) : []);
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 25_000);
  try {
    const messages = [
      { role: "system", content: `${systemPrompt(lang, now, role, name)}\n\nSTUDIO DATA:\n${context || "(no synced data yet)"}` },
      ...history,
      { role: "user", content: question },
    ];
    // Strongest model first; a model the gateway does not serve or has not
    // enabled answers 4xx at once, so the next one is tried.
    let response: Response | null = null;
    for (const model of models()) {
      response = await fetch(`${base.replace(/\/+$/, "")}/v1/chat/completions`, {
        method: "POST",
        signal: controller.signal,
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({ model, max_tokens: 900, messages }),
      });
      if (response.ok || ![400, 403, 404, 422].includes(response.status)) break;
      console.error("assistant model unavailable", model, response.status);
    }
    if (!response) return json(503, { message: "ai unavailable" });
    if (!response.ok) {
      const detail = (await response.text()).slice(0, 600);
      console.error("assistant gateway", response.status, detail);
      // Only the gateway's status and reason code go back (no data, no keys),
      // so "credits / plan / model not enabled" can be told apart.
      const reason = /"unavailable_reason"\s*:\s*"([a-z_]+)"/.exec(detail)?.[1] ?? /"(?:code|type)"\s*:\s*"([A-Za-z_]+)"/.exec(detail)?.[1] ?? "";
      const error = /"message"\s*:\s*"([^"]{0,200})/.exec(detail)?.[1] ?? "";
      return json(502, { message: "ai failed", gateway: response.status, reason, error });
    }
    const data = (await response.json()) as { choices?: { message?: { content?: unknown } }[] };
    const text = data.choices?.[0]?.message?.content;
    if (typeof text !== "string" || !text.trim()) return json(502, { message: "empty answer" });
    return json(200, { text: text.trim().slice(0, 4000) });
  } catch (error) {
    console.error("assistant error", error);
    return json(504, { message: "ai timeout" });
  } finally {
    clearTimeout(timer);
  }
}
