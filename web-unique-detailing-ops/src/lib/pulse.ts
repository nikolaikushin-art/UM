/**
 * The owner's morning numbers: revenue today / this week / this month against
 * the same stretch of the previous period, a 30-day trend, the masters'
 * output and how many clients come back. Same rules as iOS OwnerPulse.swift.
 */
import { jobTotal, type Job } from "./domain";

export interface PeriodFigure {
  revenue: number;
  previous: number;
  orders: number;
  /** Change against the previous period in percent; null when there is nothing to compare. */
  change: number | null;
}

export interface Pulse {
  today: PeriodFigure;
  week: PeriodFigure;
  month: PeriodFigure;
  averageCheck: number;
  /** Revenue per day, oldest first, 30 entries ending today. */
  trend: Array<{ day: string; revenue: number }>;
  masters: Array<{ name: string; revenue: number; orders: number }>;
  /** Share of this month's clients who had an earlier handed-over order, 0–1. */
  returning: number;
  /** Booked revenue still ahead this month (scheduled, not yet handed over). */
  pipeline: number;
}

const DAY = 86_400_000;
const startOfDay = (at: Date) => new Date(at.getFullYear(), at.getMonth(), at.getDate());
const startOfWeek = (at: Date) => {
  const day = startOfDay(at);
  const offset = (day.getDay() + 6) % 7; // Monday first
  return new Date(day.getTime() - offset * DAY);
};
const startOfMonth = (at: Date) => new Date(at.getFullYear(), at.getMonth(), 1);

const doneAt = (job: Job): number | null => (job.status === "done" ? Date.parse(job.completedAt ?? job.end) : null);

function revenueBetween(jobs: Job[], from: number, to: number) {
  let revenue = 0;
  let orders = 0;
  for (const job of jobs) {
    const at = doneAt(job);
    if (at !== null && at >= from && at < to) {
      revenue += jobTotal(job);
      orders += 1;
    }
  }
  return { revenue, orders };
}

const change = (now: number, before: number): number | null => (before > 0 ? Math.round(((now - before) / before) * 100) : null);

/** "Same stretch" comparison: this week so far vs last week up to the same moment. */
function figure(jobs: Job[], from: Date, now: Date, previousFrom: Date): PeriodFigure {
  const current = revenueBetween(jobs, from.getTime(), now.getTime() + 1);
  const elapsed = now.getTime() - from.getTime();
  const before = revenueBetween(jobs, previousFrom.getTime(), previousFrom.getTime() + elapsed + 1);
  return { revenue: current.revenue, orders: current.orders, previous: before.revenue, change: change(current.revenue, before.revenue) };
}

export function ownerPulse(jobs: Job[], now = new Date()): Pulse {
  const today = startOfDay(now);
  const week = startOfWeek(now);
  const month = startOfMonth(now);
  const previousMonth = new Date(month.getFullYear(), month.getMonth() - 1, 1);

  const monthDone = jobs.filter((job) => {
    const at = doneAt(job);
    return at !== null && at >= month.getTime() && at <= now.getTime();
  });

  const trend = Array.from({ length: 30 }, (_, index) => {
    const day = new Date(today.getTime() - (29 - index) * DAY);
    const next = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1);
    // Today only up to now, like the "today" figure.
    const to = index === 29 ? now.getTime() + 1 : next.getTime();
    return { day: day.toISOString(), revenue: revenueBetween(jobs, day.getTime(), to).revenue };
  });

  const masterMap = new Map<string, { revenue: number; orders: number }>();
  for (const job of monthDone) {
    const name = job.assignedTo.trim() || "—";
    const entry = masterMap.get(name) ?? { revenue: 0, orders: 0 };
    entry.revenue += jobTotal(job);
    entry.orders += 1;
    masterMap.set(name, entry);
  }

  const clientKey = (job: Job) => job.clientID ?? job.customerPhone.replace(/\D/g, "").slice(-8);
  const monthClients = new Set(monthDone.map(clientKey).filter(Boolean));
  const earlierClients = new Set(
    jobs.filter((job) => {
      const at = doneAt(job);
      return at !== null && at < month.getTime();
    }).map(clientKey),
  );
  const returning = monthClients.size ? [...monthClients].filter((key) => earlierClients.has(key)).length / monthClients.size : 0;

  const monthEnd = new Date(month.getFullYear(), month.getMonth() + 1, 1).getTime();
  const pipeline = jobs
    .filter((job) => job.status !== "done" && Date.parse(job.start) >= now.getTime() && Date.parse(job.start) < monthEnd)
    .reduce((sum, job) => sum + jobTotal(job), 0);

  return {
    today: figure(jobs, today, now, new Date(today.getTime() - 7 * DAY)),
    week: figure(jobs, week, now, new Date(week.getTime() - 7 * DAY)),
    month: figure(jobs, month, now, previousMonth),
    averageCheck: monthDone.length ? Math.round(monthDone.reduce((sum, job) => sum + jobTotal(job), 0) / monthDone.length) : 0,
    trend,
    masters: [...masterMap.entries()].map(([name, value]) => ({ name, ...value })).sort((a, b) => b.revenue - a.revenue),
    returning,
    pipeline,
  };
}
