/**
 * Pay for a calendar month: each person's handed-over orders (by the name the
 * order is assigned to), their commission and fixed pay, and hours from
 * shifts. Rates come from the server (manager only, see backend/sync/private.ts).
 * Same rules as iOS Payroll.swift and Android Payroll.kt.
 */
import { jobTotal, type Job, type ShiftRecord, type StaffMember } from "./domain";

export interface Rate {
  percent: number;
  /** Fixed monthly pay, cents. */
  base: number;
}

export interface PayrollRow {
  staffId: string | null;
  name: string;
  orders: number;
  revenue: number;
  percent: number;
  commission: number;
  base: number;
  total: number;
  hours: number;
}

export interface Payroll {
  from: Date;
  to: Date;
  rows: PayrollRow[];
  totals: { orders: number; revenue: number; pay: number; hours: number };
}

const key = (name: string) => name.trim().toLocaleLowerCase("lt").replace(/\s+/g, " ");

/** Ids are stored lower-case on the server; iOS records may carry capitals. */
export const rateFor = (rates: Record<string, Rate>, id: string): Rate | undefined => rates[id.toLowerCase()] ?? rates[id];

/** `offset` 0 = this month (up to now), -1 = last month, … */
export function monthRange(offset: number, now = new Date()): { from: Date; to: Date } {
  const from = new Date(now.getFullYear(), now.getMonth() + offset, 1);
  const end = new Date(now.getFullYear(), now.getMonth() + offset + 1, 1);
  return { from, to: end > now ? now : end };
}

export function payroll(jobs: Job[], staff: StaffMember[], shifts: ShiftRecord[], rates: Record<string, Rate>, offset = 0, now = new Date()): Payroll {
  const { from, to } = monthRange(offset, now);
  const fromMs = from.getTime();
  const toMs = to.getTime();
  const byName = new Map(staff.map((person) => [key(person.fullName), person]));
  const rows = new Map<string, PayrollRow>();
  const rowFor = (person: StaffMember | null, name: string): PayrollRow => {
    const id = person?.id ?? `name:${key(name) || "—"}`;
    let row = rows.get(id);
    if (!row) {
      const rate = person ? rateFor(rates, person.id) : undefined;
      row = { staffId: person?.id ?? null, name: person?.fullName ?? (name.trim() || "—"), orders: 0, revenue: 0, percent: rate?.percent ?? 0, commission: 0, base: rate?.base ?? 0, total: 0, hours: 0 };
      rows.set(id, row);
    }
    return row;
  };

  for (const job of jobs) {
    if (job.status !== "done") continue;
    const at = Date.parse(job.completedAt ?? job.end);
    if (!(at >= fromMs && at < toMs)) continue;
    const row = rowFor(byName.get(key(job.assignedTo)) ?? null, job.assignedTo);
    row.orders += 1;
    row.revenue += jobTotal(job);
  }

  for (const shift of shifts) {
    const person = staff.find((member) => member.id === shift.staffID);
    if (!person) continue;
    const start = Math.max(Date.parse(shift.start), fromMs);
    const end = Math.min(shift.end ? Date.parse(shift.end) : toMs, toMs);
    if (end > start) rowFor(person, person.fullName).hours += (end - start) / 3_600_000;
  }

  // Everyone with a rate appears, even in a month without orders (fixed pay).
  for (const person of staff) {
    const rate = rateFor(rates, person.id);
    if (rate && (rate.percent > 0 || rate.base > 0) && person.isActive) rowFor(person, person.fullName);
  }

  const list = [...rows.values()].map((row) => {
    const commission = Math.round((row.revenue * row.percent) / 100);
    return { ...row, commission, total: commission + row.base, hours: Math.round(row.hours * 10) / 10 };
  });
  list.sort((a, b) => b.total - a.total || b.revenue - a.revenue || a.name.localeCompare(b.name, "lt"));

  return {
    from,
    to,
    rows: list,
    totals: {
      orders: list.reduce((sum, row) => sum + row.orders, 0),
      revenue: list.reduce((sum, row) => sum + row.revenue, 0),
      pay: list.reduce((sum, row) => sum + row.total, 0),
      hours: Math.round(list.reduce((sum, row) => sum + row.hours, 0) * 10) / 10,
    },
  };
}

/** CSV for the accountant (semicolon, comma decimals — opens right in Lithuanian Excel). */
export function payrollCsv(result: Payroll, labels: { name: string; orders: string; revenue: string; percent: string; commission: string; base: string; total: string; hours: string }): string {
  const euros = (cents: number) => (cents / 100).toFixed(2).replace(".", ",");
  const quote = (text: string) => `"${text.replace(/"/g, '""')}"`;
  const lines = [[labels.name, labels.orders, labels.revenue, labels.percent, labels.commission, labels.base, labels.total, labels.hours].map(quote).join(";")];
  for (const row of result.rows) {
    lines.push([quote(row.name), row.orders, euros(row.revenue), String(row.percent).replace(".", ","), euros(row.commission), euros(row.base), euros(row.total), String(row.hours).replace(".", ",")].join(";"));
  }
  return "\ufeff" + lines.join("\r\n");
}
