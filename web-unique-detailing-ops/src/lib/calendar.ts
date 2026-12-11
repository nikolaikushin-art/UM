/**
 * Calendar logic shared by every calendar view and the booking forms.
 * All views read the same `store.jobs`, so a change in one is a change in all.
 */
import type { Job, JobStatus } from "./domain";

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

export const jobsOnDay = (jobs: Job[], day: Date): Job[] =>
  jobs
    .filter((job) => sameDay(new Date(job.start), day))
    .sort((a, b) => a.start.localeCompare(b.start));

export const overlaps = (aStart: number, aEnd: number, bStart: number, bEnd: number): boolean =>
  aStart < bEnd && bStart < aEnd;

/** A job that no longer occupies its bay (handed over). */
const freesBay = (status: JobStatus): boolean => status === "done";

/** Bookings that would clash with a booking in `bay` from `start` to `end`. */
export const bayConflicts = (jobs: Job[], bay: number, start: Date, end: Date, excludeID?: string): Job[] =>
  jobs.filter(
    (job) =>
      job.id !== excludeID &&
      job.bay === bay &&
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
  const to = end.getHours() + end.getMinutes() / 60 + (sameDay(start, end) ? 0 : 24);
  return from < WORK_START || to > WORK_END;
};

/** Moves a booking keeping its duration. */
export const moveJob = (job: Job, start: Date, bay?: number): Job => {
  const duration = new Date(job.end).getTime() - new Date(job.start).getTime();
  return {
    ...job,
    bay: bay ?? job.bay,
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

/** Bays the studio uses: every bay that appears in bookings, at least 1–3. */
export const studioBays = (jobs: Job[]): number[] => {
  const set = new Set<number>([1, 2, 3]);
  for (const job of jobs) if (job.bay > 0) set.add(job.bay);
  return Array.from(set).sort((a, b) => a - b);
};

export interface CalendarFilters {
  assignee: string;
  service: string;
  status: JobStatus | "";
  bay: number | 0;
  query: string;
}

export const emptyFilters: CalendarFilters = { assignee: "", service: "", status: "", bay: 0, query: "" };

export const applyFilters = (jobs: Job[], filters: CalendarFilters): Job[] => {
  const q = filters.query.trim().toLowerCase();
  return jobs.filter(
    (job) =>
      (!filters.assignee || job.assignedTo === filters.assignee) &&
      (!filters.service || job.service === filters.service) &&
      (!filters.status || job.status === filters.status) &&
      (!filters.bay || job.bay === filters.bay) &&
      (!q ||
        job.customerName.toLowerCase().includes(q) ||
        job.vehicle.toLowerCase().includes(q) ||
        job.plate.toLowerCase().includes(q) ||
        job.customerPhone.replace(/\s/g, "").includes(q.replace(/\s/g, ""))),
  );
};

export const activeFilterCount = (filters: CalendarFilters): number =>
  [filters.assignee, filters.service, filters.status, filters.bay, filters.query.trim()].filter(Boolean).length;
