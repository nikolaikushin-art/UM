/**
 * First-run bootstrap of the Unique Motorworks studio, applied by the Function
 * on cold start. Every row is inserted with ON CONFLICT DO NOTHING and an old
 * client timestamp, so it only fills an empty studio: anything changed later in
 * the apps (a new password, prices, the admin's name) always wins and is never
 * overwritten.
 *
 * What is here is safe in a repository:
 *  - STUDIO_ID is sha256 of the studio key. The server derives it from the key
 *    each device sends, so the hash alone gives no access; the key itself lives
 *    only in the device pairing code.
 *  - The admin password is stored only as a salted PBKDF2-SHA256 hash
 *    (150 000 rounds), and it must be changed at the first sign-in.
 */
import { seedServices } from "../../web-unique-detailing-ops/src/lib/priceList.ts";
import { defaultBays, defaultZones } from "../../web-unique-detailing-ops/src/lib/zones.ts";

export const STUDIO_ID = "82c242fc01fcb0da6433af5f96d7f653844556b0fe28771b2443a2582191cf7d";

const SEEDED_AT = "2026-12-08T00:00:00.000Z";
const ADMIN_EMAIL = "admin@uniquemotorworks.lt";

export const BOOTSTRAP_ROWS: Array<{ collection: string; id: string; data: unknown }> = [
  {
    collection: "staff",
    id: "a0000000-0000-4000-8000-000000000001",
    data: {
      id: "a0000000-0000-4000-8000-000000000001",
      fullName: "Administratorius",
      email: ADMIN_EMAIL,
      role: "manager",
      initials: "AD",
      dailyTarget: 6,
      isActive: true,
      createdAt: SEEDED_AT,
    },
  },
  {
    collection: "credentials",
    id: ADMIN_EMAIL,
    data: {
      email: ADMIN_EMAIL,
      algorithm: "pbkdf2-sha256",
      iterations: 150000,
      salt: "cIflocrLNBKKmU/L2kj8Yg==",
      hash: "pKGQzztqN7383l+BKYjho77W31hVSbsUWbbl4mEVvl0=",
      mustChangePassword: true,
      updatedAt: SEEDED_AT,
    },
  },
  ...seedServices.map((service) => ({ collection: "services", id: service.id, data: service })),
  // Starting operational structure (Zona → Boksas); the administrator edits it
  // in Studio → Zones and bays. Inserted once, never overwritten or revived.
  ...defaultZones().map((zone) => ({ collection: "zones", id: zone.id, data: zone })),
  ...defaultBays().map((bay) => ({ collection: "bays", id: bay.id, data: bay })),
];
