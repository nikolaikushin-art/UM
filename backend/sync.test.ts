/**
 * End-to-end checks for the sync Function over HTTP.
 *   SYNC_URL=http://127.0.0.1:54331 SYNC_APP_KEY=… npm run test:sync
 * Works the same against the deployed Neon URL.
 */
import { createHash, randomBytes } from "node:crypto";

const base = (process.env.SYNC_URL ?? "http://127.0.0.1:54331").replace(/\/+$/, "");
const appKey = process.env.SYNC_APP_KEY ?? "";
const endpoint = `${base}/rest/v1/sync_records`;

let failures = 0;
const check = (name: string, ok: boolean, info = "") => {
  if (!ok) failures += 1;
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${info ? ` — ${info}` : ""}`);
};

const newKey = () => randomBytes(30).toString("base64url");
const hash = (key: string) => createHash("sha256").update(key).digest("hex");
const headers = (studioKey: string, apikey = appKey) => ({
  apikey,
  Authorization: `Bearer ${apikey}`,
  "x-studio-key": studioKey,
  "Content-Type": "application/json",
  Prefer: "resolution=merge-duplicates,return=minimal",
});
const push = (studioKey: string, rows: unknown[], apikey = appKey) =>
  fetch(`${endpoint}?on_conflict=studio,collection,id`, { method: "POST", headers: headers(studioKey, apikey), body: JSON.stringify(rows) });
const pull = async (studioKey: string, after = 0) => {
  const response = await fetch(
    `${endpoint}?select=collection,id,data,deleted,client_ts,rev&studio=eq.${hash(studioKey)}&rev=gt.${after}&order=rev.asc&limit=500`,
    { headers: headers(studioKey) },
  );
  return { status: response.status, rows: response.ok ? ((await response.json()) as Array<Record<string, unknown>>) : [] };
};
const row = (studioKey: string, collection: string, id: string, data: unknown, clientTs: number, deleted = false) => ({
  studio: hash(studioKey), collection, id, data, deleted, client_ts: clientTs, device: "test",
});

const health = await fetch(`${base}/health`);
check("health endpoint", health.ok, String(health.status));

const A = newKey();
const B = newKey();

check("wrong apikey refused", (await push(A, [row(A, "jobs", "1", { a: 1 }, 1)], "wrong-key-wrong-key-wrong-key")).status === 401);
check("short studio key refused", (await push("short", [])).status === 401);
check("row for another studio refused", (await push(A, [row(B, "jobs", "1", { a: 1 }, 1)])).status === 403);
check("pull of another studio refused", (await fetch(`${endpoint}?studio=eq.${hash(B)}&rev=gt.0`, { headers: headers(A) })).status === 403);
check("bad collection refused", (await push(A, [row(A, "jobs;drop", "1", {}, 1)])).status === 400);

const t = Date.now();
const created = await push(A, [
  row(A, "jobs", "j1", { id: "j1", price: 15000 }, t),
  row(A, "services", "s1", { id: "s1", name: "Poliravimas" }, t),
  row(A, "credentials", "mantas@uniquemotorworks.lt", { email: "mantas@uniquemotorworks.lt" }, t),
]);
check("push accepted", created.status === 201, String(created.status));

let a = await pull(A);
check("pull returns pushed rows", a.status === 200 && a.rows.length === 3, `${a.rows.length} rows`);
check("data round-trips as JSON", (a.rows.find((r) => r.id === "j1")?.data as { price?: number })?.price === 15000);
const b = await pull(B);
check("other studio sees nothing", b.status === 200 && b.rows.length === 0);

const cursor = Math.max(...a.rows.map((r) => Number(r.rev)));
await push(A, [row(A, "jobs", "j1", { id: "j1", price: 20000 }, t + 1000)]);
a = await pull(A, cursor);
check("newer edit wins and is pulled incrementally", a.rows.length === 1 && (a.rows[0].data as { price: number }).price === 20000);

const cursor2 = Number(a.rows[0].rev);
await push(A, [row(A, "jobs", "j1", { id: "j1", price: 1 }, t - 5000)]);
a = await pull(A, cursor2);
check("older offline edit loses but devices re-pull the winner", a.rows.length === 1 && (a.rows[0].data as { price: number }).price === 20000);

await push(A, [row(A, "services", "s1", null, t + 2000, true)]);
a = await pull(A);
const tomb = a.rows.find((r) => r.id === "s1");
check("delete becomes a tombstone", tomb?.deleted === true && tomb?.data === null);

await push(A, [row(A, "leads", "l1", { v: 1 }, t + 3000), row(A, "leads", "l1", { v: 2 }, t + 3000)]);
a = await pull(A);
check("duplicate id in one batch keeps the last", (a.rows.find((r) => r.id === "l1")?.data as { v: number })?.v === 2);

const big = Array.from({ length: 600 }, (_, i) => row(A, "audit", `e${i}`, { i }, t + 4000));
check("large batch accepted", (await push(A, big)).status === 201);
let total = 0, from = 0;
for (;;) {
  const page = await pull(A, from);
  if (!page.rows.length) break;
  total += page.rows.length;
  from = Math.max(...page.rows.map((r) => Number(r.rev)));
}
check("paged pull reaches every record", total === 604, `${total}`);

const cors = await fetch(endpoint, { method: "OPTIONS" });
check("CORS preflight for browsers", cors.status === 204 && cors.headers.get("access-control-allow-headers")?.includes("x-studio-key") === true);

console.log(failures ? `${failures} FAILED` : "ALL PASS");
process.exit(failures ? 1 : 0);
