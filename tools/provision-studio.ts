/**
 * Creates the studio on the sync server and issues the first manager login.
 * There is no registration in the apps — logins are provided, and this is
 * where the first one comes from. Everyone else is added in the app
 * (Studija → Komanda) by that manager.
 *
 *   npm run provision -- \
 *     --url https://<branch>-sync.compute.<cell>.aws.neon.tech --app-key <SYNC_APP_KEY> \
 *     --name "Mantas Jonaitis" --email mantas@uniquemotorworks.lt \
 *     [--role manager|reception|master] [--password …] [--studio-key …]
 *
 * Without --password a temporary one is generated and must be changed at the
 * first sign-in. Without --studio-key a new studio is created. Prints the
 * login and the device pairing code (UMW1.…) to give to the studio.
 * Re-running with the same --studio-key adds another person to that studio
 * (default role: manager; also used for the App Store / Google Play review login).
 */
import { createHash, pbkdf2Sync, randomBytes, randomUUID } from "node:crypto";

import { seedServices } from "../web-unique-detailing-ops/src/lib/priceList.ts";

const ROUNDS = 150_000;
const KEY_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";

const args = new Map<string, string>();
for (let i = 2; i < process.argv.length; i += 2) {
  const key = process.argv[i];
  if (!key.startsWith("--")) throw new Error(`Unexpected argument: ${key}`);
  args.set(key.slice(2), process.argv[i + 1] ?? "");
}
const need = (name: string, alias?: string): string => {
  const value = (args.get(name) ?? (alias ? args.get(alias) : undefined) ?? process.env[`UMW_${name.toUpperCase().replace(/-/g, "_")}`] ?? "").trim();
  if (!value) {
    console.error(`Missing --${name}`);
    process.exit(2);
  }
  return value;
};

const url = need("url").replace(/\/+$/, "");
const anonKey = need("app-key", "anon");
const role = (args.get("role") ?? "manager").trim();
if (!["manager", "reception", "master"].includes(role)) throw new Error("--role must be manager, reception or master");
const fullName = need("name");
const email = need("email").toLowerCase();
if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new Error("Invalid e-mail");

const randomFrom = (alphabet: string, length: number): string =>
  Array.from(randomBytes(length), (byte) => alphabet[byte % alphabet.length]).join("");

const newStudio = !args.get("studio-key");
const studioKey = args.get("studio-key")?.trim() || randomFrom(KEY_ALPHABET, 40);
if (studioKey.length < 32) throw new Error("--studio-key must be at least 32 characters");
const givenPassword = args.get("password")?.trim();
const password = givenPassword || `${randomFrom(KEY_ALPHABET, 10)}!${randomFrom("23456789", 2)}`;
if (password.length < 8) throw new Error("Password must be at least 8 characters");

const studio = createHash("sha256").update(studioKey).digest("hex");
const now = new Date().toISOString();
const clientTs = Date.now();
const device = "provisioning";

const salt = randomBytes(16);
const hash = pbkdf2Sync(password, salt, ROUNDS, 32, "sha256");

const initials = fullName
  .split(/\s+/)
  .slice(0, 2)
  .map((part) => part.charAt(0))
  .join("")
  .toUpperCase();

const manager = {
  id: randomUUID(),
  fullName,
  email,
  role,
  initials,
  dailyTarget: 6,
  isActive: true,
  createdAt: now,
};

const auditID = randomUUID();

const row = (collection: string, id: string, data: unknown) => ({
  studio, collection, id, data, deleted: false, client_ts: clientTs, device,
});

const rows = [
  row("staff", manager.id, manager),
  row("credentials", email, {
    email,
    algorithm: "pbkdf2-sha256",
    iterations: ROUNDS,
    salt: salt.toString("base64"),
    hash: hash.toString("base64"),
    mustChangePassword: !givenPassword,
    updatedAt: now,
  }),
  row("audit", auditID, {
    id: auditID,
    date: now,
    action: "staffCreated",
    actor: "Unique Motorworks",
    actorRole: "manager",
    object: email,
    details: "",
  }),
  // A new studio starts with the site's price list (same fixed IDs as the apps).
  ...(newStudio ? seedServices.map((service) => row("services", service.id, service)) : []),
];

const response = await fetch(`${url}/rest/v1/sync_records?on_conflict=studio,collection,id`, {
  method: "POST",
  headers: {
    apikey: anonKey,
    Authorization: `Bearer ${anonKey}`,
    "x-studio-key": studioKey,
    "Content-Type": "application/json",
    Prefer: "resolution=merge-duplicates,return=minimal",
  },
  body: JSON.stringify(rows),
});
if (!response.ok) {
  console.error(`Server refused (${response.status}): ${(await response.text()).slice(0, 300)}`);
  process.exit(1);
}

const pairing = `UMW1.${Buffer.from(JSON.stringify({ u: url, k: anonKey, s: studioKey })).toString("base64url")}`;

console.log(newStudio ? "Studio created." : `Login added to the studio (${role}).`);
console.log("");
console.log(`Login:     ${email}`);
console.log(`Password:  ${password}${givenPassword ? "" : "   (temporary — must be changed at first sign-in)"}`);
console.log("");
console.log("Device pairing code (each new device: “Link this device” on the sign-in screen):");
console.log(pairing);
if (newStudio) {
  console.log("");
  console.log(`Studio key (keep private, needed to add another manager): ${studioKey}`);
}
