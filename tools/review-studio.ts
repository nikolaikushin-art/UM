/**
 * Creates a separate demonstration studio for App Review (and for showing the
 * app to the client): its own studio key, a reviewer login and invented clients,
 * orders and payments. It never touches the real studio — a studio is the hash
 * of its key, so a new key is a new, isolated set of records.
 *
 *   SYNC_URL=… SYNC_APP_KEY=… REVIEW_PASSWORD=… OUT=/tmp/review.json \
 *     npx tsx tools/review-studio.ts
 *
 * Writes {email, password, pairing} to OUT. Prints nothing secret.
 */
import { createHash, pbkdf2Sync, randomBytes } from "node:crypto";
import { writeFileSync } from "node:fs";

import {
  demoStaff,
  seedCustomers,
  seedInventory,
  seedJobs,
  seedLeads,
  seedPayments,
  seedServices,
  seedVehicles,
} from "../web-unique-detailing-ops/src/lib/seed.ts";
import { defaultBays, defaultZones } from "../web-unique-detailing-ops/src/lib/zones.ts";

const env = (name: string): string => {
  const value = (process.env[name] ?? "").trim();
  if (!value) throw new Error(`Missing ${name}`);
  return value;
};

const url = env("SYNC_URL").replace(/\/+$/, "");
const appKey = env("SYNC_APP_KEY");
const password = env("REVIEW_PASSWORD");
const out = env("OUT");
const email = (process.env.REVIEW_EMAIL ?? "appreview@uniquemotorworks.lt").trim().toLowerCase();

const ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
const studioKey = Array.from(randomBytes(40), (byte) => ALPHABET[byte % ALPHABET.length]).join("");
const studio = createHash("sha256").update(studioKey).digest("hex");
const now = new Date().toISOString();
const clientTs = Date.now();

const salt = randomBytes(16);
const hash = pbkdf2Sync(password, salt, 150_000, 32, "sha256");

const reviewer = {
  id: "a0000000-0000-4000-8000-0000000000a1",
  fullName: "App Review",
  email,
  role: "manager",
  initials: "AR",
  dailyTarget: 6,
  isActive: true,
  createdAt: now,
};

type Row = { studio: string; collection: string; id: string; data: unknown; deleted: boolean; client_ts: number; device: string };
const row = (collection: string, id: string, data: unknown): Row => ({
  studio, collection, id, data, deleted: false, client_ts: clientTs, device: "review-studio",
});
const all = <T extends { id: string }>(collection: string, items: T[]): Row[] => items.map((item) => row(collection, item.id, item));

const inventory = seedInventory;
const rows: Row[] = [
  row("staff", reviewer.id, reviewer),
  row("credentials", email, {
    email,
    algorithm: "pbkdf2-sha256",
    iterations: 150_000,
    salt: salt.toString("base64"),
    hash: hash.toString("base64"),
    mustChangePassword: false,
    updatedAt: now,
  }),
  // The rest of the (invented) team, without logins.
  ...all("staff", demoStaff),
  ...all("services", seedServices),
  ...all("zones", defaultZones()),
  ...all("bays", defaultBays()),
  ...all("customers", seedCustomers),
  ...all("vehicles", seedVehicles),
  ...all("leads", seedLeads),
  ...all("inventory", inventory),
  ...all("jobs", seedJobs(inventory)),
  ...all("payments", seedPayments),
];

for (let i = 0; i < rows.length; i += 200) {
  const response = await fetch(`${url}/rest/v1/sync_records?on_conflict=studio,collection,id`, {
    method: "POST",
    headers: {
      apikey: appKey,
      Authorization: `Bearer ${appKey}`,
      "x-studio-key": studioKey,
      "Content-Type": "application/json",
      Prefer: "resolution=merge-duplicates,return=minimal",
    },
    body: JSON.stringify(rows.slice(i, i + 200)),
  });
  if (!response.ok) {
    console.error(`Server refused (${response.status}): ${(await response.text()).slice(0, 300)}`);
    process.exit(1);
  }
  const rejected = response.headers.get("x-sync-rejected");
  if (rejected && rejected !== "0") console.log(`note: ${rejected} demo rows were refused by the server rules`);
}

const pairing = `UMW1.${Buffer.from(JSON.stringify({ u: url, k: appKey, s: studioKey })).toString("base64url")}`;
writeFileSync(out, JSON.stringify({ email, password, pairing }), { mode: 0o600 });
console.log(`Review studio created: ${rows.length} records, login ${email}.`);
