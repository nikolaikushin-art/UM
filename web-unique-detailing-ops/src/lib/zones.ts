/**
 * Zones and bays: the studio's operational structure (Zona → Boksas).
 *
 * Both are synced collections the administrator edits in Studio → Zones and
 * bays; nothing here is a fixed list. Every bay belongs to exactly one zone.
 *
 * Backward compatibility: jobs created before zones existed carry only a bay
 * number. Such a job belongs to the bay with id `bay-<number>`, which the
 * migration creates in the Detailingas zone, so no job record is rewritten.
 * Zones and bays referenced by jobs are archived instead of removed, so
 * history keeps its labels.
 */
import type { Job } from "./domain";

export interface Zone {
  id: string;
  name: string;
  order: number;
  active: boolean;
  /** Archived: hidden everywhere but still resolves labels of old jobs. */
  archived?: boolean;
  createdAt: string;
}

export interface Bay {
  id: string;
  zoneId: string;
  name: string;
  order: number;
  active: boolean;
  archived?: boolean;
  createdAt: string;
}

export const DEFAULT_ZONE_IDS = { wash: "zone-plovykla", detailing: "zone-detailingas", wrap: "zone-klijavimas" } as const;

const SEEDED_AT = "2026-12-13T00:00:00.000Z";

/** The three starting zones; the administrator may rename, add or remove them. */
/**
 * How long one booking or service may take, by zone: wrapping (PPF, colour
 * change) runs 6–72 h, every other zone 0.5–12 h. Same rule as iOS
 * `Zones.durationRange` and Android `Zones.durationRange`.
 */
export const durationRange = (zoneId: string | null | undefined): { min: number; max: number } =>
  zoneId === DEFAULT_ZONE_IDS.wrap ? { min: 6, max: 72 } : { min: 0.5, max: 12 };

export const defaultZones = (): Zone[] => [
  { id: DEFAULT_ZONE_IDS.wash, name: "Plovykla", order: 1, active: true, createdAt: SEEDED_AT },
  { id: DEFAULT_ZONE_IDS.detailing, name: "Detailingas", order: 2, active: true, createdAt: SEEDED_AT },
  { id: DEFAULT_ZONE_IDS.wrap, name: "Klijavimas", order: 3, active: true, createdAt: SEEDED_AT },
];

/**
 * How names are shown on screen. zoneTitles.ts installs the translated ones;
 * the server (which imports this file) keeps the names as stored.
 */
export const titles = { zone: (name: string) => name, bay: (name: string) => name };

/** Legacy bay number N lives on as bay `bay-N` (Detailingas). */
export const legacyBayID = (number: number): string => `bay-${number}`;

/** Starting bays: the three existing studio bays in Detailingas, two each elsewhere. */
export const defaultBays = (): Bay[] => [
  { id: "bay-plovykla-1", zoneId: DEFAULT_ZONE_IDS.wash, name: "Boksas 1", order: 1, active: true, createdAt: SEEDED_AT },
  { id: "bay-plovykla-2", zoneId: DEFAULT_ZONE_IDS.wash, name: "Boksas 2", order: 2, active: true, createdAt: SEEDED_AT },
  { id: legacyBayID(1), zoneId: DEFAULT_ZONE_IDS.detailing, name: "Boksas 1", order: 1, active: true, createdAt: SEEDED_AT },
  { id: legacyBayID(2), zoneId: DEFAULT_ZONE_IDS.detailing, name: "Boksas 2", order: 2, active: true, createdAt: SEEDED_AT },
  { id: legacyBayID(3), zoneId: DEFAULT_ZONE_IDS.detailing, name: "Boksas 3", order: 3, active: true, createdAt: SEEDED_AT },
  { id: "bay-klijavimas-1", zoneId: DEFAULT_ZONE_IDS.wrap, name: "Boksas 1", order: 1, active: true, createdAt: SEEDED_AT },
  { id: "bay-klijavimas-2", zoneId: DEFAULT_ZONE_IDS.wrap, name: "Boksas 2", order: 2, active: true, createdAt: SEEDED_AT },
];

/** The bay a job is in (new jobs carry `bayId`, older ones only the number). */
export const jobBayID = (job: Pick<Job, "bay"> & { bayId?: string | null }): string =>
  job.bayId || legacyBayID(job.bay);

/**
 * What must be added so the structure is complete: the defaults when the
 * studio has never had zones, and a Detailingas bay for every legacy bay
 * number a job uses that no bay covers. Ids are deterministic, so two devices
 * migrating at once produce the same records.
 */
export const missingStructure = (
  zones: Zone[],
  bays: Bay[],
  jobs: Array<Pick<Job, "bay"> & { bayId?: string | null }>,
  initialized: boolean,
): { zones: Zone[]; bays: Bay[] } => {
  const addZones: Zone[] = [];
  const addBays: Bay[] = [];
  if (!initialized && zones.length === 0) {
    addZones.push(...defaultZones());
    addBays.push(...defaultBays().filter((bay) => !bays.some((existing) => existing.id === bay.id)));
  }
  const known = new Set([...bays, ...addBays].map((bay) => bay.id));
  const zoneIDs = new Set([...zones, ...addZones].map((zone) => zone.id));
  const legacyZone = zoneIDs.has(DEFAULT_ZONE_IDS.detailing)
    ? DEFAULT_ZONE_IDS.detailing
    : [...zones, ...addZones].sort((a, b) => a.order - b.order)[0]?.id;
  if (legacyZone) {
    for (const job of jobs) {
      if (job.bayId || !(job.bay > 0)) continue;
      const id = legacyBayID(job.bay);
      if (known.has(id)) continue;
      known.add(id);
      addBays.push({ id, zoneId: legacyZone, name: `Boksas ${job.bay}`, order: job.bay, active: true, createdAt: SEEDED_AT });
    }
  }
  return { zones: addZones, bays: addBays };
};

/* ------------------------------------------------------------------------ */
/* Reading                                                                  */
/* ------------------------------------------------------------------------ */

const byOrder = <T extends { order: number; name: string }>(a: T, b: T) => a.order - b.order || a.name.localeCompare(b.name, "lt");

/** Zones shown in pickers and the calendar (active, not archived), in order. */
export const activeZones = (zones: Zone[]): Zone[] => zones.filter((zone) => zone.active && !zone.archived).sort(byOrder);

/** All zones the settings screen lists (archived ones are hidden). */
export const visibleZones = (zones: Zone[]): Zone[] => zones.filter((zone) => !zone.archived).sort(byOrder);

export const zoneBays = (bays: Bay[], zoneID: string, includeInactive = false): Bay[] =>
  bays.filter((bay) => bay.zoneId === zoneID && !bay.archived && (includeInactive || bay.active)).sort(byOrder);

/** Bookable bays, zone by zone (only active bays of active zones). */
export const bookableBays = (zones: Zone[], bays: Bay[]): Array<{ zone: Zone; bay: Bay }> =>
  activeZones(zones).flatMap((zone) => zoneBays(bays, zone.id).map((bay) => ({ zone, bay })));

export interface Place {
  zone: Zone | null;
  bay: Bay | null;
}

export const placeOf = (zones: Zone[], bays: Bay[], bayID: string): Place => {
  const bay = bays.find((candidate) => candidate.id === bayID) ?? null;
  const zone = bay ? zones.find((candidate) => candidate.id === bay.zoneId) ?? null : null;
  return { zone, bay };
};

/** "Detailingas · Boksas 2" (falls back to the bay number of old jobs). */
export const placeLabel = (
  zones: Zone[],
  bays: Bay[],
  job: Pick<Job, "bay"> & { bayId?: string | null },
  bayWord = "Boksas",
): string => {
  const { zone, bay } = placeOf(zones, bays, jobBayID(job));
  if (bay) return zone ? `${titles.zone(zone.name)} · ${titles.bay(bay.name)}` : titles.bay(bay.name);
  return job.bay > 0 ? titles.bay(`${bayWord} ${job.bay}`) : "—";
};

/** A number for the legacy `bay` field of new jobs (old app versions show it). */
export const legacyNumber = (bay: Bay): number => {
  const match = /^bay-(\d+)$/.exec(bay.id) ?? /(\d+)\s*$/.exec(bay.name);
  return match ? Number(match[1]) : bay.order;
};

/* ------------------------------------------------------------------------ */
/* Validation                                                               */
/* ------------------------------------------------------------------------ */

const norm = (value: string) => value.trim().replace(/\s+/g, " ").toLocaleLowerCase("lt");

export type StructureError = "empty" | "tooLong" | "duplicate";

export const zoneNameError = (zones: Zone[], name: string, exceptID?: string): StructureError | null => {
  if (!name.trim()) return "empty";
  if (name.trim().length > 40) return "tooLong";
  return zones.some((zone) => !zone.archived && zone.id !== exceptID && norm(zone.name) === norm(name)) ? "duplicate" : null;
};

/** Bay names must be unique inside their zone ("Boksas 1" may exist in every zone). */
export const bayNameError = (bays: Bay[], zoneID: string, name: string, exceptID?: string): StructureError | null => {
  if (!name.trim()) return "empty";
  if (name.trim().length > 40) return "tooLong";
  return bays.some((bay) => !bay.archived && bay.zoneId === zoneID && bay.id !== exceptID && norm(bay.name) === norm(name))
    ? "duplicate"
    : null;
};

type JobRef = Pick<Job, "bay" | "status" | "end"> & { bayId?: string | null };

/** Jobs still using a bay: anything not handed over yet. */
export const activeJobsInBay = (jobs: JobRef[], bayID: string): JobRef[] =>
  jobs.filter((job) => jobBayID(job) === bayID && job.status !== "done");

export const jobsInBay = (jobs: JobRef[], bayID: string): JobRef[] => jobs.filter((job) => jobBayID(job) === bayID);

export type DeleteCheck =
  | { ok: true; archive: boolean }
  | { ok: false; activeJobs: number };

/**
 * A bay with unfinished jobs cannot be deleted (move or finish them first).
 * A bay used only by finished jobs is archived so their history keeps its label;
 * an unused bay is removed.
 */
export const checkDeleteBay = (jobs: JobRef[], bayID: string): DeleteCheck => {
  const active = activeJobsInBay(jobs, bayID).length;
  if (active > 0) return { ok: false, activeJobs: active };
  return { ok: true, archive: jobsInBay(jobs, bayID).length > 0 };
};

export const checkDeleteZone = (jobs: JobRef[], bays: Bay[], zoneID: string): DeleteCheck => {
  const ids = bays.filter((bay) => bay.zoneId === zoneID).map((bay) => bay.id);
  const active = ids.reduce((sum, id) => sum + activeJobsInBay(jobs, id).length, 0);
  if (active > 0) return { ok: false, activeJobs: active };
  return { ok: true, archive: ids.some((id) => jobsInBay(jobs, id).length > 0) };
};

/** Next free "Boksas N" names for adding `count` bays to a zone. */
export const nextBayNames = (bays: Bay[], zoneID: string, count: number, word = "Boksas"): string[] => {
  const taken = new Set(bays.filter((bay) => bay.zoneId === zoneID && !bay.archived).map((bay) => norm(bay.name)));
  const names: string[] = [];
  for (let n = 1; names.length < count && n < 10_000; n++) {
    const name = `${word} ${n}`;
    if (!taken.has(norm(name))) names.push(name);
  }
  return names;
};

/** Order value that puts a new record last. */
export const nextOrder = (items: Array<{ order: number }>): number =>
  items.reduce((max, item) => Math.max(max, item.order), 0) + 1;

/**
 * Moves `id` one place up (-1) or down (+1) among `siblings` (in display
 * order) and renumbers them 1..n; returns only the records whose order changed.
 */
export const reorder = <T extends { id: string; order: number }>(siblings: T[], id: string, direction: -1 | 1): T[] => {
  const list = [...siblings];
  const index = list.findIndex((item) => item.id === id);
  const target = index + direction;
  if (index < 0 || target < 0 || target >= list.length) return [];
  [list[index], list[target]] = [list[target], list[index]];
  return list.map((item, position) => ({ ...item, order: position + 1 })).filter((item, position) => item.order !== siblings.find((s) => s.id === item.id)!.order || position !== siblings.findIndex((s) => s.id === item.id));
};

/* ------------------------------------------------------------------------ */
/* Reports                                                                  */
/* ------------------------------------------------------------------------ */

export interface ZoneStat {
  zoneId: string;
  name: string;
  /** Bookings starting in the period (any status). */
  bookings: number;
  /** Handed-over orders in the period. */
  completed: number;
  /** Booked hours in the period. */
  hours: number;
  /** Total of handed-over orders, in cents. */
  revenue: number;
}

/** Per-zone workload and revenue for jobs starting in [from, to). */
export const zoneStats = (
  zones: Zone[],
  bays: Bay[],
  jobs: Array<Pick<Job, "bay" | "status" | "start" | "end" | "price" | "discount"> & { bayId?: string | null }>,
  from: Date,
  to: Date,
): ZoneStat[] => {
  const zoneOfBay = new Map(bays.map((bay) => [bay.id, bay.zoneId]));
  const stats = new Map<string, ZoneStat>(
    visibleZones(zones).map((zone) => [zone.id, { zoneId: zone.id, name: zone.name, bookings: 0, completed: 0, hours: 0, revenue: 0 }]),
  );
  for (const job of jobs) {
    const start = new Date(job.start).getTime();
    if (start < from.getTime() || start >= to.getTime()) continue;
    const stat = stats.get(zoneOfBay.get(jobBayID(job)) ?? "");
    if (!stat) continue;
    stat.bookings += 1;
    stat.hours += Math.max(0, new Date(job.end).getTime() - start) / 3_600_000;
    if (job.status === "done") {
      stat.completed += 1;
      stat.revenue += Math.max(job.price - (job.discount ?? 0), 0);
    }
  }
  return Array.from(stats.values());
};

/* ------------------------------------------------------------------------ */
/* Workshop board (Apžvalga)                                                */
/* ------------------------------------------------------------------------ */

type BoardJob = Pick<Job, "bay" | "status" | "start"> & { bayId?: string | null };

/** A car physically in the studio occupies its bay until it is handed over. */
const OCCUPYING: Record<string, number> = { inProgress: 0, checkedIn: 1, pending: 2, ready: 3 };

export interface BoardBay<J> {
  bay: Bay;
  /** The car shown in the bay (work in progress first, then the earliest). */
  job: J | null;
  /** Other cars parked in the same bay. */
  more: number;
}

export interface BoardZone<J> {
  zone: Zone;
  bays: BoardBay<J>[];
  occupied: number;
}

/**
 * Every active zone with its active bays and the car in each, built only from
 * the synced zones, bays and jobs — a zone or bay added in Studio appears here
 * with no other change.
 */
export const workshopBoard = <J extends BoardJob>(zones: Zone[], bays: Bay[], jobs: J[]): BoardZone<J>[] => {
  const inside = new Map<string, J[]>();
  for (const job of jobs) {
    if (!(job.status in OCCUPYING)) continue;
    const id = jobBayID(job);
    inside.set(id, [...(inside.get(id) ?? []), job]);
  }
  return activeZones(zones).map((zone) => {
    const rows = zoneBays(bays, zone.id).map((bay) => {
      const cars = (inside.get(bay.id) ?? []).sort(
        (a, b) => OCCUPYING[a.status] - OCCUPYING[b.status] || Date.parse(a.start) - Date.parse(b.start),
      );
      return { bay, job: cars[0] ?? null, more: Math.max(0, cars.length - 1) };
    });
    return { zone, bays: rows, occupied: rows.filter((row) => row.job).length };
  });
};

/* ------------------------------------------------------------------------ */
/* One zone's day (zone dashboard)                                          */
/* ------------------------------------------------------------------------ */

type DayJob = BoardJob & { start: string; price: number; discount: number };

export interface ZoneDay<J> {
  /** Booked for this zone on the day and not in the studio yet, by start time. */
  queue: J[];
  /** All of the zone's orders on the day (any status). */
  cars: number;
  /** Handed over on the day. */
  done: number;
  /** Sum of the day's orders after discounts. */
  revenue: number;
}

const sameDay = (iso: string, day: Date): boolean => {
  const date = new Date(iso);
  return date.getFullYear() === day.getFullYear() && date.getMonth() === day.getMonth() && date.getDate() === day.getDate();
};

/** The zone's orders for a day: the queue still to come and the day's totals. */
export const zoneDay = <J extends DayJob>(zoneID: string, bays: Bay[], jobs: J[], day: Date = new Date()): ZoneDay<J> => {
  const inZone = new Set(bays.filter((bay) => bay.zoneId === zoneID).map((bay) => bay.id));
  const today = jobs.filter((job) => inZone.has(jobBayID(job)) && sameDay(job.start, day));
  return {
    queue: today.filter((job) => job.status === "scheduled").sort((a, b) => Date.parse(a.start) - Date.parse(b.start)),
    cars: today.length,
    done: today.filter((job) => job.status === "done").length,
    revenue: today.reduce((sum, job) => sum + Math.max(job.price - job.discount, 0), 0),
  };
};

/** Today's bookings in a zone that are not in yet, earliest first. */
export const zoneQueue = <J extends BoardJob & { start: string }>(zoneID: string, bays: Bay[], jobs: J[], day = new Date()): J[] => {
  const ids = new Set(bays.filter((bay) => bay.zoneId === zoneID).map((bay) => bay.id));
  const same = (iso: string) => new Date(iso).toDateString() === day.toDateString();
  return jobs.filter((job) => job.status === "scheduled" && ids.has(jobBayID(job)) && same(job.start)).sort((a, b) => Date.parse(a.start) - Date.parse(b.start));
};

/** The next booking in a bay today (shown on a free bay). */
export const nextBooking = <J extends BoardJob & { start: string; end: string }>(bayID: string, jobs: J[], after = new Date()): J | null =>
  jobs
    .filter((job) => job.status === "scheduled" && jobBayID(job) === bayID && new Date(job.start).toDateString() === after.toDateString() && Date.parse(job.end) > after.getTime())
    .sort((a, b) => Date.parse(a.start) - Date.parse(b.start))[0] ?? null;

/**
 * The zone a service belongs to: the one set in the price list if it still
 * exists, otherwise inferred from the name (washing → Plovykla, film and colour
 * change → Klijavimas, the rest → Detailingas). null = every zone.
 */
export const serviceZoneID = (service: { name: string; zoneId?: string | null }, zones: Zone[]): string | null => {
  const active = new Set(activeZones(zones).map((zone) => zone.id));
  if (service.zoneId && active.has(service.zoneId)) return service.zoneId;
  const name = service.name.toLocaleLowerCase("lt");
  const guess = /plovim|wash|мойк/.test(name)
    ? "zone-plovykla"
    : /klijav|ppf|plėvel|spalvos keitim|wrap|оклей|плёнк|пленк/.test(name)
      ? "zone-klijavimas"
      : "zone-detailingas";
  return active.has(guess) ? guess : null;
};

/** Services offered in a zone, in price-list order (services without a zone are offered everywhere). */
export const servicesInZone = <S extends { name: string; zoneId?: string | null }>(services: S[], zoneID: string, zones: Zone[]): S[] =>
  services.filter((service) => {
    const zone = serviceZoneID(service, zones);
    return zone === null || zone === zoneID;
  });
