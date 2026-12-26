/**
 * "Time to come back": clients the studio should invite again.
 *
 * Two reasons, in this order:
 *  - repeat — a service with a repeat interval (ceramic check, wax…) falls due
 *    within 30 days, or fell due up to 90 days ago, and nothing later was booked;
 *  - quiet  — no visit for 6–24 months (and no repeat still months ahead).
 *
 * A client drops off the list when they have anything booked, an open lead, or
 * were invited in the last 60 days (an invite is a lead with source
 * "repeatVisit", so it syncs and shows up in Leads for the follow-up call).
 *
 * Same rules as iOS WinBack.swift and Android WinBack.kt.
 */
import type { Customer, Job, Lead, ServiceItem } from "@/lib/domain";
import { jobTotal, L10n } from "@/lib/domain";

const DAY = 86_400_000;

export type WinBackKind = "repeat" | "quiet";

export interface WinBackRow {
  key: string;
  name: string;
  phone: string;
  vehicle: string;
  kind: WinBackKind;
  /** The service to repeat (kind "repeat"). */
  service: string;
  /** When the repeat falls due (kind "repeat"). */
  due: Date | null;
  lastVisit: Date;
  /** Whole months since the last visit. */
  months: number;
  visits: number;
  /** Lifetime value of handed-over orders, cents. */
  spent: number;
}

export const phoneKey = (phone: string): string => phone.replace(/\D/g, "").slice(-8);

const addMonths = (date: Date, months: number): Date => {
  const next = new Date(date.getFullYear(), date.getMonth() + months, date.getDate(), date.getHours(), date.getMinutes());
  // 31 Jan + 1 month → 28/29 Feb, not 3 Mar.
  if (next.getDate() !== date.getDate()) next.setDate(0);
  return next;
};

export const monthsBetween = (from: Date, to: Date): number => {
  let months = (to.getFullYear() - from.getFullYear()) * 12 + (to.getMonth() - from.getMonth());
  if (to.getDate() < from.getDate()) months -= 1;
  return Math.max(months, 0);
};

export function winBack(
  jobs: Job[],
  services: ServiceItem[],
  leads: Lead[],
  customers: Customer[],
  now = new Date(),
): WinBackRow[] {
  const repeatOf = new Map(services.filter((service) => (service.repeatMonths ?? 0) > 0).map((service) => [service.name, service.repeatMonths as number]));
  const byPerson = new Map<string, Job[]>();
  for (const job of jobs) {
    const key = phoneKey(job.customerPhone);
    if (key.length < 8) continue;
    const list = byPerson.get(key);
    if (list) list.push(job);
    else byPerson.set(key, [job]);
  }

  const busy = new Set<string>();
  for (const lead of leads) {
    const key = phoneKey(lead.phone);
    if (key.length < 8) continue;
    const recentInvite = lead.source === "repeatVisit" && now.getTime() - Date.parse(lead.createdAt) < 60 * DAY;
    if (!lead.isConverted || recentInvite) busy.add(key);
  }

  const rows: WinBackRow[] = [];
  for (const [key, list] of byPerson) {
    if (busy.has(key)) continue;
    // Anything still to come (or in the bay) means they are already back.
    if (list.some((job) => job.status !== "done" && Date.parse(job.end) >= now.getTime() - DAY)) continue;
    const done = list
      .filter((job) => job.status === "done")
      .map((job) => ({ job, at: new Date(job.completedAt ?? job.end) }))
      .filter((entry) => !Number.isNaN(entry.at.getTime()) && entry.at.getTime() <= now.getTime())
      .sort((a, b) => b.at.getTime() - a.at.getTime());
    if (!done.length) continue;
    const latest = done[0];
    const customer = latest.job.clientID ? customers.find((entry) => entry.id === latest.job.clientID) : undefined;
    const base = {
      key,
      name: (customer?.fullName || latest.job.customerName).trim() || "—",
      phone: customer?.phone || latest.job.customerPhone,
      lastVisit: latest.at,
      months: monthsBetween(latest.at, now),
      visits: done.length,
      spent: done.reduce((sum, entry) => sum + jobTotal(entry.job), 0),
    };

    // Repeat: the latest visit of each repeatable service.
    let best: { service: string; due: Date; vehicle: string } | null = null;
    const seenService = new Set<string>();
    // A repeat still months ahead: invite then, with the right message, not now as "quiet".
    let repeatAhead = false;
    for (const entry of done) {
      const months = repeatOf.get(entry.job.service);
      if (!months || seenService.has(entry.job.service)) continue;
      seenService.add(entry.job.service);
      const due = addMonths(entry.at, months);
      const days = (due.getTime() - now.getTime()) / DAY;
      if (days > 30) repeatAhead = true;
      if (days > 30 || days < -90) continue;
      if (!best || due < best.due) best = { service: entry.job.service, due, vehicle: entry.job.vehicle };
    }
    if (best) {
      rows.push({ ...base, kind: "repeat", service: best.service, due: best.due, vehicle: best.vehicle });
      continue;
    }
    if (!repeatAhead && base.months >= 6 && base.months <= 24) {
      rows.push({ ...base, kind: "quiet", service: "", due: null, vehicle: latest.job.vehicle });
    }
  }

  return rows.sort((a, b) => {
    if (a.kind !== b.kind) return a.kind === "repeat" ? -1 : 1;
    if (a.kind === "repeat") return (a.due?.getTime() ?? 0) - (b.due?.getTime() ?? 0);
    return b.spent - a.spent || b.lastVisit.getTime() - a.lastVisit.getTime();
  });
}

/** The invitation the client receives (first name only, booking link when online booking is on). */
export const winBackText = (row: WinBackRow, studio: string, bookUrl: string | null): string => {
  const first = row.name.split(" ")[0] || row.name;
  const car = row.vehicle || L10n.t("automobilis", "car", "автомобиль");
  const link = bookUrl
    ? L10n.t(` Laiką galite pasirinkti čia: ${bookUrl}`, ` Pick a time here: ${bookUrl}`, ` Выбрать время можно здесь: ${bookUrl}`)
    : L10n.t(" Parašykite, kada jums patogu.", " Let us know when suits you.", " Напишите, когда вам удобно.");
  if (row.kind === "repeat") {
    return L10n.t(
      `Sveiki, ${first}! Jūsų ${car} laikas pakartoti „${row.service}“ — taip apsauga ir išvaizda išliks kaip naujos.${link} ${studio}`,
      `Hello ${first}! It's time to repeat “${row.service}” on your ${car}, so the protection and finish stay like new.${link} ${studio}`,
      `Здравствуйте, ${first}! Вашему ${car} пора повторить «${row.service}», чтобы защита и вид оставались как новые.${link} ${studio}`,
    );
  }
  return L10n.t(
    `Sveiki, ${first}! Seniai matėme jūsų ${car} — gal metas jį atgaivinti? Mielai pasirūpinsime.${link} ${studio}`,
    `Hello ${first}! We haven't seen your ${car} for a while — time for a refresh? We'd be glad to take care of it.${link} ${studio}`,
    `Здравствуйте, ${first}! Давно не видели ваш ${car} — может, пора его освежить? С радостью позаботимся.${link} ${studio}`,
  );
};

/** The lead that records the invite: drops the client off the list, waits in Leads for a call-back in 3 days. */
export const winBackLead = (row: WinBackRow, channel: string, now = new Date()): Lead => {
  const callback = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 3, 10, 0);
  return {
    id: crypto.randomUUID(),
    fullName: row.name,
    phone: row.phone,
    vehicleModel: row.vehicle,
    serviceName: row.service,
    source: "repeatVisit",
    callbackAt: callback.toISOString(),
    note:
      row.kind === "repeat"
        ? L10n.t(`Pakviesta (${channel}): laikas pakartoti paslaugą.`, `Invited (${channel}): repeat service due.`, `Приглашён (${channel}): пора повторить услугу.`)
        : L10n.t(`Pakviesta (${channel}): nesilankė ${row.months} mėn.`, `Invited (${channel}): no visit for ${row.months} months.`, `Приглашён (${channel}): не был ${row.months} мес.`),
    createdAt: now.toISOString(),
    isConverted: false,
    convertedJobID: null,
  };
};
