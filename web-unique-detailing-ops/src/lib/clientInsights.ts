/**
 * One client at a glance: what they are worth to the studio and which
 * protection or care services are coming due on each car.
 *
 * Only handed-over orders count. A repeatable service (ServiceItem.repeatMonths)
 * done on a car shows when it falls due; a later visit for the same service
 * on the same car replaces it. Same rules as iOS ClientInsights.swift and
 * Android ClientInsights.kt.
 */
import type { Job, ServiceItem } from "@/lib/domain";
import { jobTotal } from "@/lib/domain";

const DAY = 86_400_000;

export type PlanState = "ok" | "soon" | "overdue";

export interface PlanItem {
  service: string;
  vehicle: string;
  doneAt: Date;
  due: Date;
  state: PlanState;
}

export interface ClientInsights {
  spent: number;
  visits: number;
  average: number;
  firstVisit: Date | null;
  lastVisit: Date | null;
  /** Booked and not yet handed over (future value). */
  upcoming: number;
  plan: PlanItem[];
}

const addMonths = (date: Date, months: number): Date => {
  const next = new Date(date.getFullYear(), date.getMonth() + months, date.getDate(), date.getHours(), date.getMinutes());
  if (next.getDate() !== date.getDate()) next.setDate(0);
  return next;
};

/** "soon" is within 30 days. */
export const planState = (due: Date, now: Date): PlanState => {
  const days = (due.getTime() - now.getTime()) / DAY;
  return days < 0 ? "overdue" : days <= 30 ? "soon" : "ok";
};

export function clientInsights(jobs: Job[], services: ServiceItem[], now = new Date()): ClientInsights {
  const done = jobs
    .filter((job) => job.status === "done")
    .map((job) => ({ job, at: new Date(job.completedAt ?? job.end) }))
    .filter((entry) => !Number.isNaN(entry.at.getTime()))
    .sort((a, b) => b.at.getTime() - a.at.getTime());
  const spent = done.reduce((sum, entry) => sum + jobTotal(entry.job), 0);
  const repeatOf = new Map(services.filter((service) => (service.repeatMonths ?? 0) > 0).map((service) => [service.name, service.repeatMonths as number]));

  const plan: PlanItem[] = [];
  const seen = new Set<string>();
  for (const { job, at } of done) {
    const months = repeatOf.get(job.service);
    if (!months) continue;
    const car = job.vehicleID ?? job.vehicle.trim().toLowerCase();
    const key = `${car}|${job.service}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const due = addMonths(at, months);
    plan.push({ service: job.service, vehicle: job.vehicle, doneAt: at, due, state: planState(due, now) });
  }
  plan.sort((a, b) => a.due.getTime() - b.due.getTime());

  return {
    spent,
    visits: done.length,
    average: done.length ? Math.round(spent / done.length) : 0,
    firstVisit: done.length ? done[done.length - 1].at : null,
    lastVisit: done.length ? done[0].at : null,
    upcoming: jobs.filter((job) => job.status !== "done").reduce((sum, job) => sum + jobTotal(job), 0),
    plan,
  };
}
