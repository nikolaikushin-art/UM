/**
 * Calendar logic shared by every calendar view and the booking forms.
 * All views read the same `store.jobs`, so a change in one is a change in all.
 */
import type { Job, JobStatus } from "./domain";
import { bookableBays, jobBayID, legacyNumber, placeOf, type Bay, type Zone } from "./zones";
import { bayTitle, zoneTitle } from "./zoneTitles";

/** Studio working hours shown in the time grids. */
export const WORK_START = 8;
export const WORK_END = 21;
export const SLOT_MINUTES = 30;

export type CalendarView = "day" | "week" | "workweek" | "month" | "agenda";

export const startOfDay = (date: Date): Date => {
  const copy = new Date(date);
  copy.setHours(0, 0, 0, 0);
  return copy;
};

export const addDays = (date: Date, days: number): Date => {
  const copy = new Date(date);
  copy.setDate(copy.getDate() + days);
  return copy;
};

export const addMonths = (date: Date, months: number): Date => {
  const copy = new Date(date);
  const day = copy.getDate();
  copy.setDate(1);
  copy.setMonth(copy.getMonth() + months);
  const last = new Date(copy.getFullYear(), copy.getMonth() + 1, 0).getDate();
  copy.setDate(Math.min(day, last));
  return copy;
};

/** Monday-based week, as in Lithuania. */
export const startOfWeek = (date: Date): Date => {
  const day = startOfDay(date);
  const shift = (day.getDay() + 6) % 7;
  return addDays(day, -shift);
};

export const sameDay = (a: Date, b: Date): boolean =>
  a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();

/** Days covered by a view around an anchor date. */
export const viewDays = (view: CalendarView, anchor: Date): Date[] => {
  switch (view) {
    case "day":
      return [startOfDay(anchor)];
    case "week":
      return Array.from({ length: 7 }, (_, i) => addDays(startOfWeek(anchor), i));
    case "workweek":
      return Array.from({ length: 5 }, (_, i) => addDays(startOfWeek(anchor), i));
    case "agenda":
      return Array.from({ length: 14 }, (_, i) => addDays(startOfDay(anchor), i));
    case "month": {
      const first = new Date(anchor.getFullYear(), anchor.getMonth(), 1);
      const gridStart = startOfWeek(first);
      return Array.from({ length: 42 }, (_, i) => addDays(gridStart, i));
    }
  }
};

/** Step for the previous/next buttons. */
export const shiftAnchor = (view: CalendarView, anchor: Date, direction: 1 | -1): Date => {
  switch (view) {
    case "day":
      return addDays(anchor, direction);
    case "week":
    case "workweek":
      return addDays(anchor, 7 * direction);
    case "agenda":
      return addDays(anchor, 14 * direction);
    case "month":
      return addMonths(anchor, direction);
  }
};

/** Any part of the booking falls on `day` (a 48-hour wrap shows on each of its days). */
export const occursOn = (job: Pick<Job, "start" | "end">, day: Date): boolean => {
  const from = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
  const to = from + 86_400_000;
  const start = new Date(job.start).getTime();
  const end = Math.max(new Date(job.end).getTime(), start + 1);
  return start < to && end > from;
};

export const jobsOnDay = (jobs: Job[], day: Date): Job[] =>
  jobs
    .filter((job) => occursOn(job, day))
    .sort((a, b) => a.start.localeCompare(b.start));

/** The hours of `day`'s working grid that a booking covers (multi-day work is clipped to the day). */
export const hoursOnDay = (job: Pick<Job, "start" | "end">, day: Date): { from: number; to: number } => {
  const base = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
  const hour = (ms: number) => (ms - base) / 3_600_000;
  const from = Math.max(hour(new Date(job.start).getTime()), WORK_START);
  const to = Math.min(hour(new Date(job.end).getTime()), WORK_END);
  return { from, to: Math.max(to, from) };
};

export const overlaps = (aStart: number, aEnd: number, bStart: number, bEnd: number): boolean =>
  aStart < bEnd && bStart < aEnd;

/** A job that no longer occupies its bay (handed over). */
const freesBay = (status: JobStatus): boolean => status === "done";

/** Bookings that would clash with a booking in bay `bayID` from `start` to `end`. */
export const bayConflicts = (jobs: Job[], bayID: string, start: Date, end: Date, excludeID?: string): Job[] =>
  jobs.filter(
    (job) =>
      job.id !== excludeID &&
      jobBayID(job) === bayID &&
      !freesBay(job.status) &&
      overlaps(start.getTime(), end.getTime(), new Date(job.start).getTime(), new Date(job.end).getTime()),
  );

/** Bookings the same master already has at that time. */
export const staffConflicts = (jobs: Job[], assignee: string, start: Date, end: Date, excludeID?: string): Job[] =>
  assignee
    ? jobs.filter(
        (job) =>
          job.id !== excludeID &&
          job.assignedTo === assignee &&
          !freesBay(job.status) &&
          overlaps(start.getTime(), end.getTime(), new Date(job.start).getTime(), new Date(job.end).getTime()),
      )
    : [];

/** Outside the studio's working hours? */
export const outsideHours = (start: Date, end: Date): boolean => {
  const from = start.getHours() + start.getMinutes() / 60;
  const to = end.getHours() + end.getMinutes() / 60;
  // Multi-day work (wrapping, 6–72 h) runs overnight by design: only its start
  // and its finish have to fall inside working hours.
  if (!sameDay(start, end)) return from < WORK_START || from >= WORK_END || to > WORK_END || to < WORK_START;
  return from < WORK_START || to > WORK_END;
};

/** Moves a booking keeping its duration (and optionally to another bay). */
export const moveJob = (job: Job, start: Date, bay?: BayOption): Job => {
  const duration = new Date(job.end).getTime() - new Date(job.start).getTime();
  return {
    ...job,
    ...(bay ? { bay: bay.number, bayId: bay.id } : {}),
    start: start.toISOString(),
    end: new Date(start.getTime() + duration).toISOString(),
  };
};

/** Snaps a fractional hour to the slot grid. */
export const snapToSlot = (day: Date, hourFraction: number): Date => {
  const minutes = Math.round((hourFraction * 60) / SLOT_MINUTES) * SLOT_MINUTES;
  const date = startOfDay(day);
  date.setMinutes(Math.max(WORK_START * 60, Math.min(minutes, WORK_END * 60 - SLOT_MINUTES)));
  return date;
};

export const toDateInput = (date: Date): string =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;

export const fromDateInput = (value: string): Date | null => {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!match) return null;
  return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
};

export const toTimeInput = (date: Date): string =>
  `${String(date.getHours()).padStart(2, "0")}:${String(date.getMinutes()).padStart(2, "0")}`;

/** A bay as the calendar and booking forms use it. */
export interface BayOption {
  id: string;
  /** Legacy number written to `job.bay` for older app versions. */
  number: number;
  zoneId: string;
  zoneName: string;
  bayName: string;
  /** "Detailingas · Boksas 2" */
  label: string;
  bookable: boolean;
}

/**
 * Bays for the calendar, zone by zone in the configured order: every bookable
 * bay, plus any inactive or archived bay that still holds one of `jobs`, so no
 * booking disappears from view.
 */
export const calendarBays = (zones: Zone[], bays: Bay[], jobs: Array<Pick<Job, "bay"> & { bayId?: string | null }> = []): BayOption[] => {
  const option = (zone: Zone | null, bay: Bay, bookable: boolean): BayOption => ({
    id: bay.id,
    number: legacyNumber(bay),
    zoneId: zone?.id ?? "",
    zoneName: zone ? zoneTitle(zone.name) : "",
    bayName: bayTitle(bay.name),
    label: zone ? `${zoneTitle(zone.name)} · ${bayTitle(bay.name)}` : bayTitle(bay.name),
    bookable,
  });
  const list = bookableBays(zones, bays).map(({ zone, bay }) => option(zone, bay, true));
  for (const job of jobs) {
    const id = jobBayID(job);
    if (list.some((entry) => entry.id === id)) continue;
    const { zone, bay } = placeOf(zones, bays, id);
    list.push(bay ? option(zone, bay, false) : {
      id, number: job.bay, zoneId: "", zoneName: "", bayName: bayTitle(`Boksas ${job.bay}`), label: bayTitle(`Boksas ${job.bay}`), bookable: false,
    });
  }
  // Bookable bays come first in zone order; bays kept only for their bookings follow.
  return list;
};

export interface CalendarFilters {
  assignee: string;
  service: string;
  status: JobStatus | "";
  /** Zone id, "" for every zone. */
  zone: string;
  /** Bay id, "" for every bay. */
  bay: string;
  query: string;
}

export const emptyFilters: CalendarFilters = { assignee: "", service: "", status: "", zone: "", bay: "", query: "" };

export const applyFilters = (jobs: Job[], filters: CalendarFilters, bays: Bay[] = []): Job[] => {
  const q = filters.query.trim().toLowerCase();
  const zoneOf = (job: Job) => bays.find((bay) => bay.id === jobBayID(job))?.zoneId ?? "";
  return jobs.filter(
    (job) =>
      (!filters.assignee || job.assignedTo === filters.assignee) &&
      (!filters.service || job.service === filters.service) &&
      (!filters.status || job.status === filters.status) &&
      (!filters.zone || zoneOf(job) === filters.zone) &&
      (!filters.bay || jobBayID(job) === filters.bay) &&
      (!q ||
        job.customerName.toLowerCase().includes(q) ||
        job.vehicle.toLowerCase().includes(q) ||
        job.plate.toLowerCase().includes(q) ||
        job.customerPhone.replace(/\s/g, "").includes(q.replace(/\s/g, ""))),
  );
};

export const activeFilterCount = (filters: CalendarFilters): number =>
  [filters.assignee, filters.service, filters.status, filters.zone, filters.bay, filters.query.trim()].filter(Boolean).length;
