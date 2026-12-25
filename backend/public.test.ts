/**
 * End-to-end checks for the public pages API (public.ts) on a TEST database.
 *   SYNC_URL=http://127.0.0.1:54331 SYNC_APP_KEY=… npm run test:public
 *
 * Never point this at the live server: it books real slots in the studio's
 * calendar. The deploy runs only the read-only smoke check in deploy-backend.sh.
 */
import { createHash, pbkdf2Sync, randomBytes } from "node:crypto";

const base = (process.env.SYNC_URL ?? "http://127.0.0.1:54331").replace(/\/+$/, "");
if (/neon\.tech/.test(base)) {
  console.error("public.test.ts books real slots — run it against a test server only");
  process.exit(2);
}
const appKey = process.env.SYNC_APP_KEY ?? "";

let failures = 0;
const check = (name: string, ok: boolean, info = "") => {
  if (!ok) failures += 1;
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${info ? ` — ${info}` : ""}`);
};

const ipCounter = { n: 0 };
const from = () => ({ "x-forwarded-for": `10.0.0.${(ipCounter.n += 1)}` });
const getJson = async (path: string, extra: Record<string, string> = {}) => {
  const response = await fetch(`${base}${path}`, { headers: { ...from(), ...extra } });
  return { status: response.status, body: (await response.json().catch(() => null)) as Record<string, any> | null };
};
const postJson = async (path: string, body: unknown, extra: Record<string, string> = {}) => {
  const response = await fetch(`${base}${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...from(), ...extra },
    body: JSON.stringify(body),
  });
  return { status: response.status, body: (await response.json().catch(() => null)) as Record<string, any> | null };
};

/* ------------------------------------------------------------- the studio */
const info = await getJson("/public/studio");
check("studio card is public", info.status === 200 && typeof info.body?.studio?.name === "string", String(info.status));
const services = (info.body?.services ?? []) as Array<{ id: string; name: string; hours: number; bookable: boolean; price: number }>;
check("bookable services are listed", services.some((s) => s.bookable) && services.some((s) => !s.bookable));
check("no staff or client data in the studio card", !JSON.stringify(info.body).match(/credentials|pbkdf2|customerPhone/));

const short = services.filter((s) => s.bookable).sort((a, b) => a.hours - b.hours)[0];
const long = services.find((s) => !s.bookable)!;

/* --------------------------------------------------------- free slots */
const day = (() => {
  // The next Tuesday at least 3 days ahead: open all day, nothing booked yet.
  const d = new Date(Date.now() + 3 * 86_400_000);
  while (d.getUTCDay() !== 2) d.setUTCDate(d.getUTCDate() + 1);
  return d.toISOString().slice(0, 10);
})();
const slots = await getJson(`/public/availability?service=${encodeURIComponent(short.id)}&date=${day}`);
const free = (slots.body?.slots ?? []) as string[];
check("a weekday has free slots", slots.status === 200 && free.length > 4, `${free.length} slots`);
const sunday = (() => {
  const d = new Date(`${day}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + 5);
  return d.toISOString().slice(0, 10);
})();
check("closed on Sunday", ((await getJson(`/public/availability?service=${short.id}&date=${sunday}`)).body?.slots ?? []).length === 0);
check("long services are not offered as slots", ((await getJson(`/public/availability?service=${long.id}&date=${day}`)).body?.slots ?? []).length === 0);
check("closed on public holidays (Christmas)", ((await getJson(`/public/availability?service=${short.id}&date=${new Date().getUTCFullYear()}-12-25`)).body?.slots ?? []).length === 0);
check("the past has no slots", ((await getJson(`/public/availability?service=${short.id}&date=2020-01-07`)).body?.slots ?? []).length === 0);
check("first slot opens at 09:00 Vilnius", /T0[67]:00:00/.test(free[0] ?? ""), free[0]);

/* --------------------------------------------------------------- booking */
const person = { name: "Testas Testauskas", phone: "+370 600 11223", vehicle: "Audi A6", plate: "abc123", consent: true };
check("booking needs consent", (await postJson("/public/booking", { ...person, consent: false, serviceId: short.id, start: free[0] })).status === 400);
check("booking needs a real phone", (await postJson("/public/booking", { ...person, phone: "12", serviceId: short.id, start: free[0] })).status === 400);
const booked = await postJson("/public/booking", { ...person, serviceId: short.id, start: free[0], note: "Prašau skambinti" });
check("a client books a free slot", booked.status === 201 && booked.body?.kind === "booking" && booked.body?.start === free[0], JSON.stringify(booked.body));
check("an off-grid time is refused", (await postJson("/public/booking", { ...person, serviceId: short.id, start: new Date(Date.parse(free[0]) + 7 * 60_000).toISOString() })).status === 409);
const request = await postJson("/public/booking", { ...person, serviceId: long.id });
check("a long service becomes a call-back request", request.status === 201 && request.body?.kind === "request");
check("a filled hidden field is accepted silently, nothing stored", (await postJson("/public/booking", { ...person, website: "spam", serviceId: short.id, start: free[1] })).body?.kind === "request");

// Fill every bay of that zone at one time: the next client gets 409.
const after = await getJson(`/public/availability?service=${short.id}&date=${day}`);
const remainingAtFirst = ((after.body?.slots ?? []) as string[]).includes(free[0]);
let extra = 0;
while (extra < 10) {
  const again = await postJson("/public/booking", { ...person, phone: `+370 600 ${10000 + extra}`, serviceId: short.id, start: free[0] });
  if (again.status !== 201) {
    check("a full slot is refused, never double-booked", again.status === 409, String(again.status));
    break;
  }
  extra += 1;
}
check("the zone had a limited number of bays", extra < 10, `${extra + 1} bookings fit`);
check("availability shrinks as bays fill", remainingAtFirst || extra === 0);

// One phone number holds at most 3 future online bookings.
let samePhone = 0;
for (const value of free.slice(2, 8)) {
  const again = await postJson("/public/booking", { ...person, serviceId: short.id, start: value });
  if (again.status === 201) samePhone += 1;
  else {
    check("a fourth booking on the same phone is refused", again.status === 429, `${again.status} after ${samePhone + 1}`);
    break;
  }
}
check("the same phone got exactly 3 bookings", samePhone === 2, String(samePhone + 1));
const otherName = await postJson("/public/booking", { ...person, phone: "+370 699 00001", name: "Kitas Vardas", serviceId: short.id, start: free[9] ?? free[free.length - 1] });
check("another phone can still book", otherName.status === 201, String(otherName.status));

let limitedHit = false;
for (let i = 0; i < 7; i += 1) {
  const r = await fetch(`${base}/public/booking`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-forwarded-for": "10.9.9.9" },
    body: JSON.stringify({ ...person, phone: "1", serviceId: short.id }),
  });
  if (r.status === 429) limitedHit = true;
}
check("one address cannot flood bookings", limitedHit);

/* ------------------------------------- staff: report, certificate, gift */
const S = randomBytes(30).toString("base64url");
const studioHash = createHash("sha256").update(S).digest("hex");
const cred = (email: string, password: string) => {
  const salt = randomBytes(16);
  return { email, algorithm: "pbkdf2-sha256", iterations: 150000, salt: salt.toString("base64"), hash: pbkdf2Sync(password, salt, 150000, 32, "sha256").toString("base64"), mustChangePassword: false };
};
const headers = (extra: Record<string, string> = {}) => ({ apikey: appKey, "x-studio-key": S, "Content-Type": "application/json", ...extra });
const ts = Date.now();
const photo = "data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAP////////////////////////////////////////////////////////////////////////////////////8AAAsIAAEAAQEBEQD/xAAUAAEAAAAAAAAAAAAAAAAAAAAI/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQAAPwBH/9k=";
await fetch(`${base}/rest/v1/sync_records?on_conflict=studio,collection,id`, {
  method: "POST",
  headers: headers(),
  body: JSON.stringify(
    [
      ["staff", "st-boss", { id: "st-boss", fullName: "Boss", email: "boss@um.lt", role: "manager", isActive: true }],
      ["staff", "st-tom", { id: "st-tom", fullName: "Tom", email: "tom@um.lt", role: "master", isActive: true }],
      ["credentials", "boss@um.lt", cred("boss@um.lt", "Boss-pass-2026")],
      ["credentials", "tom@um.lt", cred("tom@um.lt", "Tom-pass-2026")],
      ["jobs", "job-p", {
        id: "job-p", vehicle: "BMW X5", plate: "KLP001", customerName: "Rasa Petraitienė", customerPhone: "+37060000000",
        service: "Keraminė danga", status: "done", end: "2026-12-20T15:00:00.000Z", completedAt: "2026-12-20T15:10:00.000Z",
        steps: [{ id: "a", title: "Plovimas", isDone: true }, { id: "b", title: "Danga", isDone: true }, { id: "c", title: "Neatlikta", isDone: false }],
        photos: [{ id: "p1", stage: "before", data: photo, date: "2026-12-20T09:00:00Z" }, { id: "p2", stage: "after", data: photo, date: "2026-12-20T15:00:00Z" }],
        price: 90000, discount: 0,
      }],
    ].map(([collection, id, data]) => ({ studio: studioHash, collection, id, data, deleted: false, client_ts: ts, device: "test" })),
  ),
});
const signIn = async (email: string, password: string) => {
  const r = await fetch(`${base}/auth/session`, { method: "POST", headers: headers(), body: JSON.stringify({ email, password }) });
  return ((await r.json()) as { token: string }).token;
};
const boss = await signIn("boss@um.lt", "Boss-pass-2026");
const tom = await signIn("tom@um.lt", "Tom-pass-2026");
const staffPost = (path: string, body: unknown, token = boss) =>
  fetch(`${base}${path}`, { method: "POST", headers: headers({ "x-user-token": token }), body: JSON.stringify(body) });

check("publishing needs a signed-in person", (await fetch(`${base}/public/publish`, { method: "POST", headers: headers(), body: "{}" })).status === 401);
check("publishing needs the app key", (await fetch(`${base}/public/publish`, { method: "POST", headers: { ...headers({ "x-user-token": boss }), apikey: "wrong" }, body: "{}" })).status === 401);

const report = await staffPost("/public/publish", { kind: "report", jobId: "job-p" });
const reportToken = ((await report.json()) as { token: string }).token;
check("a report is published", report.status === 200 && /^[A-Za-z0-9_-]{20,}$/.test(reportToken));
const again = (await (await staffPost("/public/publish", { kind: "report", jobId: "job-p" })).json()) as { token: string };
check("publishing again keeps the same link", again.token === reportToken);
const page = await getJson(`/public/link/${reportToken}`);
check("the report shows the car, work and photos", page.status === 200 && page.body?.vehicle === "BMW X5" && page.body?.photos?.length === 2 && page.body?.steps?.length === 2);
check("the report shows the first name only", page.body?.client === "Rasa" && !JSON.stringify(page.body).includes("Petraitien") && !JSON.stringify(page.body).includes("+37060000000"));
check("the report has no price", !("price" in (page.body ?? {})));
check("an unknown link is 404", (await getJson("/public/link/AAAAAAAAAAAAAAAAAAAAAA")).status === 404);
check("a malformed link is 404", (await getJson("/public/link/..%2F..")).status === 404);

const cert = await staffPost("/public/publish", { kind: "certificate", jobId: "job-p", product: "ceramic", years: 3 });
const certBody = (await cert.json()) as { token: string; number: string };
check("a certificate gets a number", cert.status === 200 && /^UM-\d{4}-\d{4}$/.test(certBody.number), certBody.number);
const certPage = await getJson(`/public/link/${certBody.token}`);
const years = (Date.parse(certPage.body?.validUntil) - Date.parse(certPage.body?.issuedAt)) / (365.25 * 86_400_000);
check("the certificate is valid for the years given", certPage.body?.kind === "certificate" && Math.round(years) === 3);
const certAgain = (await (await staffPost("/public/publish", { kind: "certificate", jobId: "job-p", product: "ceramic", years: 3 })).json()) as { number: string };
check("re-issuing keeps the certificate number", certAgain.number === certBody.number);

check("a master cannot sell gift cards", (await staffPost("/public/gift", { amount: 5000 }, tom)).status === 403);
check("a gift card needs a sensible amount", (await staffPost("/public/gift", { amount: 1 })).status === 400);
const gift = await staffPost("/public/gift", { amount: 10000, recipient: "Jonas", message: "Su gimtadieniu!" });
const giftBody = (await gift.json()) as { token: string; code: string };
check("a gift card is created with a code", gift.status === 201 && /^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(giftBody.code));
let redeem = await staffPost("/public/redeem", { code: giftBody.code, amount: 4000 });
check("part of a gift card is redeemed by code", redeem.status === 200 && ((await redeem.json()) as { balance: number }).balance === 6000);
redeem = await staffPost("/public/redeem", { token: giftBody.token, amount: 7000 });
check("more than the balance is refused", redeem.status === 409);
const giftPage = await getJson(`/public/link/${giftBody.token}`);
check("the gift page shows the balance", giftPage.body?.balance === 6000 && giftPage.body?.amount === 10000);
check("a master cannot revoke", (await staffPost("/public/revoke", { token: giftBody.token }, tom)).status === 403);
check("a manager revokes a link", (await staffPost("/public/revoke", { token: giftBody.token })).status === 200);
check("a revoked link is gone", (await getJson(`/public/link/${giftBody.token}`)).status === 410);
check("a master cannot sell packages", (await staffPost("/public/package", { title: "4 plovimai", visits: 4 }, tom)).status === 403);
const pack = await staffPost("/public/package", { title: "4 plovimai", visits: 2, amount: 12000, client: "Rasa Petraitienė" });
const packBody = (await pack.json()) as { token: string; code: string };
check("a package is sold with a code", pack.status === 201 && /^[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(packBody.code));
let visit = await staffPost("/public/visit", { code: packBody.code }, tom);
check("a master marks a visit", visit.status === 200 && ((await visit.json()) as { remaining: number }).remaining === 1);
visit = await staffPost("/public/visit", { token: packBody.token });
check("the last visit is used", visit.status === 200 && ((await visit.json()) as { remaining: number }).remaining === 0);
check("no visit beyond the package", (await staffPost("/public/visit", { code: packBody.code })).status === 409);
const packPage = await getJson(`/public/link/${packBody.token}`);
check("the package page shows visits left and the first name only", packPage.body?.kind === "package" && packPage.body?.remaining === 0 && packPage.body?.client === "Rasa");

const masterGifts = await fetch(`${base}/public/links?kind=gift`, { headers: headers({ "x-user-token": tom }) });
check("a master cannot list gift cards", masterGifts.status === 403);
const masterAll = await fetch(`${base}/public/links`, { headers: headers({ "x-user-token": tom }) });
check("a master cannot list everything", masterAll.status === 403);
const masterOrder = await fetch(`${base}/public/links?ref=job-p`, { headers: headers({ "x-user-token": tom }) });
const masterOrderRows = (await masterOrder.json()) as Array<{ kind: string }>;
check("a master sees an order's report and certificate", masterOrder.status === 200 && masterOrderRows.length === 2 && masterOrderRows.every((r) => r.kind === "report" || r.kind === "certificate"));

// Online booking settings (manager only).
const week = { 0: null, 1: ["08:00", "17:00"], 2: ["08:00", "17:00"], 3: ["08:00", "17:00"], 4: ["08:00", "17:00"], 5: ["08:00", "17:00"], 6: null };
check("a master cannot change booking settings", (await staffPost("/public/settings", { hours: week }, tom)).status === 403);
check("bad hours are refused", (await staffPost("/public/settings", { hours: { ...week, 1: ["18:00", "09:00"] } })).status === 400);
check("a review link must be https", (await staffPost("/public/settings", { hours: week, reviewUrl: "javascript:alert(1)" })).status === 400);
const saved = await staffPost("/public/settings", { hours: week, reviewUrl: "https://g.page/r/example/review", bookingNote: "Atvažiuokite 10 min. anksčiau", enabled: true });
const savedBody = (await saved.json()) as { hours: Record<string, unknown>; reviewUrl: string; bookingNote: string };
check("the manager saves booking settings", saved.status === 200 && savedBody.reviewUrl === "https://g.page/r/example/review" && savedBody.hours["6"] === null);
const readBack = await fetch(`${base}/public/settings`, { headers: headers({ "x-user-token": tom }) });
check("staff read the settings back", readBack.status === 200 && ((await readBack.json()) as { bookingNote: string }).bookingNote === "Atvažiuokite 10 min. anksčiau");
const reportAgain = await getJson(`/public/link/${((await (await staffPost("/public/publish", { kind: "report", jobId: "job-p" })).json()) as { token: string }).token}`);
check("a report published after the change carries the studio's review link", reportAgain.body?.reviewUrl === "https://g.page/r/example/review");

const list = await fetch(`${base}/public/links?kind=certificate`, { headers: headers({ "x-user-token": boss }) });
const listed = (await list.json()) as Array<{ kind: string; data: Record<string, unknown> }>;
check("the studio lists its certificates, without photos", list.status === 200 && listed.length === 1 && !("photos" in listed[0].data));

// Pay rates: manager only, never in the synced records.
const payroll = (method: string, token: string, body?: unknown) =>
  fetch(`${base}/private/payroll`, { method, headers: headers({ "x-user-token": token }), body: body === undefined ? undefined : JSON.stringify(body) });
check("a master cannot read pay rates", (await payroll("GET", tom)).status === 403);
check("a master cannot set pay rates", (await payroll("POST", tom, { rates: {} })).status === 403);
check("pay rates need a signed-in person", (await fetch(`${base}/private/payroll`, { headers: headers() })).status === 401);
const empty = await payroll("GET", boss);
check("no rates at first", empty.status === 200 && Object.keys(((await empty.json()) as { rates: object }).rates).length === 0);
check("a percent above 100 is refused", (await payroll("POST", boss, { rates: { "st-tom": { percent: 120, base: 0 } } })).status === 400);
check("a negative base is refused", (await payroll("POST", boss, { rates: { "st-tom": { percent: 30, base: -1 } } })).status === 400);
const setRates = await payroll("POST", boss, { rates: { "st-tom": { percent: 32.55, base: 80000 } } });
const setBody = (await setRates.json()) as { rates: Record<string, { percent: number; base: number }>; updatedBy: string };
check("the manager sets rates (percent rounded to one decimal)", setRates.status === 200 && setBody.rates["st-tom"].percent === 32.6 && setBody.rates["st-tom"].base === 80000 && setBody.updatedBy === "boss@um.lt");
const readRates = (await (await payroll("GET", boss)).json()) as { rates: Record<string, { percent: number }> };
check("rates read back", readRates.rates["st-tom"]?.percent === 32.6);
const pulled = await fetch(`${base}/rest/v1/sync_records?select=collection,id,data&studio=eq.${studioHash}&rev=gt.0&limit=1000`, { headers: headers({ "x-user-token": tom }) });
const pulledText = await pulled.text();
check("pay rates never travel with sync", pulled.status === 200 && !pulledText.includes("32.6") && !pulledText.includes("payroll"));
const upper = (await (await payroll("POST", boss, { rates: { "AB12-CD": { percent: 10, base: 0 } } })).json()) as { rates: Record<string, unknown> };
check("staff ids are stored in one spelling (iOS writes capitals)", Boolean(upper.rates["ab12-cd"]) && !upper.rates["AB12-CD"]);

console.log(failures ? `\n${failures} FAILED` : "\nALL PASS");
process.exit(failures ? 1 : 0);
