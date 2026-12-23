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

// Bookkeeping rules enforced by the server.
const C = newKey();
const tc = Date.now();
await push(C, [
  row(C, "jobs", "job-paid", { id: "job-paid", price: 10000 }, tc),
  row(C, "jobs", "job-free", { id: "job-free", price: 5000 }, tc),
  row(C, "payments", "pay-1", { id: "pay-1", jobID: "JOB-PAID", amount: 4000, method: "card", status: "paid", refundOf: null }, tc),
  row(C, "audit", "ev-1", { id: "ev-1", action: "paymentTaken" }, tc),
]);
const rejectedHeader = async (response: Response) => Number(response.headers.get("x-sync-rejected") ?? 0);
let r = await push(C, [row(C, "payments", "pay-1", null, tc + 1000, true)]);
let c = await pull(C);
check("a payment cannot be deleted", (await rejectedHeader(r)) === 1 && c.rows.find((x) => x.id === "pay-1")?.deleted === false);
r = await push(C, [row(C, "payments", "pay-1", { id: "pay-1", jobID: "job-paid", amount: 1, method: "card", status: "paid", refundOf: null }, tc + 2000)]);
c = await pull(C);
check("a payment amount cannot change", (await rejectedHeader(r)) === 1 && (c.rows.find((x) => x.id === "pay-1")?.data as { amount: number }).amount === 4000);
r = await push(C, [row(C, "payments", "pay-1", { id: "pay-1", jobID: "job-paid", amount: 4000, method: "card", status: "paid", refundOf: null, note: "same" }, tc + 2500)]);
check("re-sending the same payment (id case differs) is fine", (await rejectedHeader(r)) === 0);
r = await push(C, [row(C, "jobs", "job-paid", null, tc + 3000, true), row(C, "jobs", "job-free", null, tc + 3000, true)]);
c = await pull(C);
check("an order with payments is not deleted, an unpaid one is", (await rejectedHeader(r)) === 1 &&
  c.rows.find((x) => x.id === "job-paid")?.deleted === false && c.rows.find((x) => x.id === "job-free")?.deleted === true);
r = await push(C, [row(C, "payments", "ref-1", { id: "ref-1", jobID: "job-paid", amount: -4000, method: "card", status: "paid", refundOf: "PAY-1" }, tc + 4000)]);
check("a refund of a paid payment is accepted", (await rejectedHeader(r)) === 0);
r = await push(C, [row(C, "payments", "ref-2", { id: "ref-2", jobID: "job-paid", amount: -4000, method: "card", status: "paid", refundOf: "pay-1" }, tc + 5000)]);
check("a second refund of the same payment is refused", (await rejectedHeader(r)) === 1);
r = await push(C, [row(C, "payments", "bad-1", { id: "bad-1", jobID: "job-paid", amount: -50, method: "card", status: "paid", refundOf: null }, tc + 6000)]);
check("a negative payment that is not a refund is refused", (await rejectedHeader(r)) === 1);
r = await push(C, [row(C, "audit", "ev-1", null, tc + 7000, true)]);
c = await pull(C);
check("the audit journal cannot be deleted", (await rejectedHeader(r)) === 1 && c.rows.find((x) => x.id === "ev-1")?.deleted === false);

r = await push(C, [row(C, "audit", "ev-old", { id: "ev-old", action: "signIn", date: "2025-01-01T00:00:00.000Z" }, tc + 8000)]);
r = await push(C, [row(C, "audit", "ev-old", null, tc + 9000, true)]);
check("journal entries past retention may be dropped", (await rejectedHeader(r)) === 0);
r = await push(C, [row(C, "jobs", "job-paid", null, tc + 10000, true), row(C, "payments", "pay-1", null, tc + 10000, true), row(C, "payments", "ref-1", null, tc + 10000, true)]);
c = await pull(C);
check("a full purge removes the order with its payments", (await rejectedHeader(r)) === 0 && c.rows.find((x) => x.id === "job-paid")?.deleted === true);

r = await push(C, [row(C, "jobs", "job-disc", { id: "job-disc", price: 10000, discount: 2000 }, tc + 11000)]);
check("a discount within the price is accepted", (await rejectedHeader(r)) === 0);
r = await push(C, [row(C, "jobs", "job-disc", { id: "job-disc", price: 10000, discount: 15000 }, tc + 12000)]);
c = await pull(C);
check("a discount above the price is refused", (await rejectedHeader(r)) === 1 && (c.rows.find((x) => x.id === "job-disc")?.data as { discount: number }).discount === 2000);
r = await push(C, [row(C, "jobs", "job-neg", { id: "job-neg", price: 10000, discount: -500 }, tc + 12000)]);
check("a negative discount is refused", (await rejectedHeader(r)) === 1);

const closing = (id: string, day: string, counted: number) => ({ id, day, expected: 5000, counted, difference: counted - 5000, note: "", closedBy: "T", closedAt: "x" });
r = await push(C, [row(C, "cashClosings", "cl-1", closing("cl-1", "2026-12-13", 5000), tc + 13000)]);
check("a cash closing is accepted", (await rejectedHeader(r)) === 0);
r = await push(C, [row(C, "cashClosings", "cl-1", closing("cl-1", "2026-12-13", 9000), tc + 14000)]);
check("a cash closing cannot be edited", (await rejectedHeader(r)) === 1);
r = await push(C, [row(C, "cashClosings", "cl-1", null, tc + 15000, true)]);
check("a cash closing cannot be deleted", (await rejectedHeader(r)) === 1);
r = await push(C, [row(C, "cashClosings", "cl-2", closing("cl-2", "2026-12-13", 4000), tc + 16000)]);
check("a day is closed only once", (await rejectedHeader(r)) === 1);


/* ---------------------------------------------------- roles on the server */
{
  const { pbkdf2Sync } = await import("node:crypto");
  const S = newKey();
  const cred = (email: string, password: string) => {
    const salt = randomBytes(16);
    return { email, algorithm: "pbkdf2-sha256", iterations: 150000, salt: salt.toString("base64"), hash: pbkdf2Sync(password, salt, 150000, 32, "sha256").toString("base64"), mustChangePassword: false };
  };
  const ts = Date.now();
  await push(S, [
    row(S, "staff", "st-boss", { id: "st-boss", fullName: "Boss", email: "boss@um.lt", role: "manager", isActive: true }, ts),
    row(S, "staff", "st-desk", { id: "st-desk", fullName: "Desk", email: "desk@um.lt", role: "reception", isActive: true }, ts),
    row(S, "staff", "st-tom", { id: "st-tom", fullName: "Tom", email: "tom@um.lt", role: "master", isActive: true }, ts),
    row(S, "credentials", "boss@um.lt", cred("boss@um.lt", "Boss-pass-2026"), ts),
    row(S, "credentials", "desk@um.lt", cred("desk@um.lt", "Desk-pass-2026"), ts),
    row(S, "credentials", "tom@um.lt", cred("tom@um.lt", "Tom-pass-2026"), ts),
    row(S, "jobs", "job-r", { id: "job-r", price: 9000, discount: 0, status: "inProgress" }, ts),
    row(S, "payments", "pay-r", { id: "pay-r", jobID: "job-r", amount: 9000 }, ts),
    row(S, "customers", "cu-r", { id: "cu-r", fullName: "Client" }, ts),
    row(S, "services", "sv-r", { id: "sv-r", name: "Plovimas", price: 2500 }, ts),
  ]);
  const session = async (email: string, password: string) => {
    const response = await fetch(`${base}/auth/session`, { method: "POST", headers: headers(S), body: JSON.stringify({ email, password }) });
    return { status: response.status, body: response.ok ? ((await response.json()) as { token: string; role: string }) : null };
  };
  const wrong = await session("tom@um.lt", "nope");
  check("server sign-in refuses a wrong password", wrong.status === 401);
  const tom = await session("TOM@um.lt", "Tom-pass-2026");
  check("server sign-in gives a master a token", tom.status === 200 && tom.body?.role === "master" && !!tom.body?.token);
  const desk = await session("desk@um.lt", "Desk-pass-2026");
  const renewed = await fetch(`${base}/auth/refresh`, { method: "POST", headers: { ...headers(S), "x-user-token": tom.body?.token ?? "" } });
  const renewedBody = renewed.ok ? ((await renewed.json()) as { token?: string; role?: string }) : null;
  check("a valid token is renewed with the same role", renewed.status === 200 && renewedBody?.role === "master" && !!renewedBody?.token);
  check("a forged token is not renewed", (await fetch(`${base}/auth/refresh`, { method: "POST", headers: { ...headers(S), "x-user-token": "forged.token" } })).status === 401);
  const as = (token: string) => ({ ...headers(S), "x-user-token": token });
  const pullAs = async (token: string) => {
    const response = await fetch(`${endpoint}?select=collection,id,data,deleted,client_ts,rev&studio=eq.${hash(S)}&rev=gt.0&order=rev.asc&limit=500`, { headers: as(token) });
    return (await response.json()) as Array<Record<string, unknown>>;
  };
  const tomRows = await pullAs(tom.body!.token);
  check("a master does not receive payments or clients", !tomRows.some((x) => x.collection === "payments" || x.collection === "customers") && tomRows.some((x) => x.id === "job-r"));
  const deskRows = await pullAs(desk.body!.token);
  check("the front desk receives payments and clients", deskRows.some((x) => x.id === "pay-r") && deskRows.some((x) => x.id === "cu-r"));
  const pushAs = (token: string, rows: unknown[]) => fetch(`${endpoint}?on_conflict=studio,collection,id`, { method: "POST", headers: as(token), body: JSON.stringify(rows) });
  let r = await pushAs(tom.body!.token, [row(S, "services", "sv-r", { id: "sv-r", name: "Plovimas", price: 1 }, ts + 1000)]);
  check("a master cannot change prices", r.headers.get("x-sync-rejected") === "1");
  r = await pushAs(tom.body!.token, [row(S, "staff", "st-tom", { id: "st-tom", fullName: "Tom", email: "tom@um.lt", role: "manager", isActive: true }, ts + 1000)]);
  check("a master cannot make himself a manager", r.headers.get("x-sync-rejected") === "1");
  r = await pushAs(tom.body!.token, [row(S, "credentials", "boss@um.lt", cred("boss@um.lt", "hacked"), ts + 1000)]);
  check("a master cannot change someone else's password", r.headers.get("x-sync-rejected") === "1");
  r = await pushAs(tom.body!.token, [row(S, "jobs", "job-r", { id: "job-r", price: 9000, discount: 0, status: "ready" }, ts + 1000), row(S, "credentials", "tom@um.lt", cred("tom@um.lt", "Tom-new-2026"), ts + 1000)]);
  check("a master can update his work and his own password", r.headers.get("x-sync-rejected") === "0");
  r = await pushAs(desk.body!.token, [row(S, "meta", "studioProfile", { name: "X" }, ts + 1000)]);
  check("the front desk cannot change studio settings", r.headers.get("x-sync-rejected") === "1");
  const boss = await session("boss@um.lt", "Boss-pass-2026");
  r = await pushAs(boss.body!.token, [row(S, "staff", "st-tom", { id: "st-tom", fullName: "Tom", email: "tom@um.lt", role: "master", isActive: false }, ts + 2000)]);
  check("a manager can deactivate a person", r.headers.get("x-sync-rejected") === "0");
  await new Promise((resolve) => setTimeout(resolve, 61_000));
  const gone = await fetch(`${endpoint}?select=collection,id&studio=eq.${hash(S)}&rev=gt.0&limit=5`, { headers: as(tom.body!.token) });
  check("a deactivated person's token stops working", gone.headers.get("x-user-session") === "invalid");
  const forged = await fetch(`${endpoint}?select=collection,id&studio=eq.${hash(S)}&rev=gt.0&limit=5`, { headers: as(desk.body!.token.replace(/.$/, (last) => (last === "x" ? "y" : "x"))) });
  check("a forged token is not accepted", forged.headers.get("x-user-session") === "invalid");
  // Every spelling of the last signature character except the issued one is refused.
  const issued = desk.body!.token;
  const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  let respelled = 0;
  for (const letter of alphabet.slice(0, 16)) {
    if (letter === issued.slice(-1)) continue;
    const r2 = await fetch(`${endpoint}?select=collection,id&studio=eq.${hash(S)}&rev=gt.0&limit=1`, { headers: as(issued.slice(0, -1) + letter) });
    if (r2.headers.get("x-user-session") !== "invalid") respelled += 1;
  }
  check("no other spelling of a signature is accepted", respelled === 0, String(respelled));
  const otherStudio = newKey();
  const cross = await fetch(`${endpoint}?select=collection,id&studio=eq.${hash(otherStudio)}&rev=gt.0&limit=5`, { headers: { ...headers(otherStudio), "x-user-token": desk.body!.token } });
  check("a token does not open another studio", cross.headers.get("x-user-session") === "invalid");
}

const cors = await fetch(endpoint, { method: "OPTIONS" });
check("CORS preflight for browsers", cors.status === 204 && cors.headers.get("access-control-allow-headers")?.includes("x-studio-key") === true);

console.log(failures ? `${failures} FAILED` : "ALL PASS");
process.exit(failures ? 1 : 0);
