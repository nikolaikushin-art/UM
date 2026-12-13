/**
 * Prices, offers and discounts — one set of rules for the whole studio.
 * The same rules live in Android (data/Pricing.kt) and iOS (Models/Pricing.swift).
 *
 * An order's price comes from the price list and its `discount` (cents) is
 * what the client does not pay. A discount is either an offer from
 * Studio → Offers (snapshotted on the order, so later edits to the offer never
 * change an order already priced) or a manual discount with a reason.
 *
 * Money rules:
 *  - a discount is never negative and never more than the price;
 *  - the front desk may give a manual discount up to 10 %; more needs a manager;
 *  - after the car is handed over only a manager changes the discount;
 *  - every change is in the audit journal.
 */
import type { Job, StaffRole } from "./domain";

export type OfferKind = "percent" | "amount";

export interface Offer {
  id: string;
  name: string;
  kind: OfferKind;
  /** Percent (1–100) for "percent", cents for "amount". */
  value: number;
  /** Empty = every service. Service names (orders store the service by name). */
  services: string[];
  /** ISO dates, inclusive; null = open-ended. */
  startsOn: string | null;
  endsOn: string | null;
  /** Optional code the client names; empty = applies without a code. */
  code: string;
  /** Loyalty: the client needs at least this many handed-over orders (0 = anyone). */
  minVisits: number;
  active: boolean;
  createdAt: string;
}

/** The front desk's limit for a manual discount, in percent of the price. */
export const FRONT_DESK_MANUAL_LIMIT_PERCENT = 10;

export interface OfferContext {
  service: string;
  /** When the work is booked for. */
  date: Date;
  /** Handed-over orders of this client before this one. */
  clientVisits: number;
  /** Code the client named, if any. */
  code?: string;
}

const day = (iso: string): number => {
  const [y, m, d] = iso.slice(0, 10).split("-").map(Number);
  return new Date(y, m - 1, d).getTime();
};

/** Why an offer does not apply (null = it applies). */
export type OfferBlock = "inactive" | "notStarted" | "ended" | "service" | "visits" | "code" | null;

export const offerBlock = (offer: Offer, context: OfferContext): OfferBlock => {
  if (!offer.active) return "inactive";
  const today = new Date(context.date.getFullYear(), context.date.getMonth(), context.date.getDate()).getTime();
  if (offer.startsOn && today < day(offer.startsOn)) return "notStarted";
  if (offer.endsOn && today > day(offer.endsOn)) return "ended";
  if (offer.services.length && !offer.services.includes(context.service)) return "service";
  if (context.clientVisits < (offer.minVisits || 0)) return "visits";
  if (offer.code.trim() && offer.code.trim().toUpperCase() !== (context.code ?? "").trim().toUpperCase()) return "code";
  return null;
};

/** Cents the offer takes off `price` (never more than the price). */
export const offerDiscount = (offer: Pick<Offer, "kind" | "value">, price: number): number => {
  if (price <= 0) return 0;
  const raw = offer.kind === "percent" ? Math.round((price * Math.min(Math.max(offer.value, 0), 100)) / 100) : Math.max(offer.value, 0);
  return Math.min(raw, price);
};

/** Offers that apply, best first (offers needing a code only when it is named). */
export const applicableOffers = (offers: Offer[], context: OfferContext, price: number): Array<{ offer: Offer; discount: number }> =>
  offers
    .filter((offer) => offerBlock(offer, context) === null)
    .map((offer) => ({ offer, discount: offerDiscount(offer, price) }))
    .filter((entry) => entry.discount > 0)
    .sort((a, b) => b.discount - a.discount || a.offer.name.localeCompare(b.offer.name));

/** The best automatic offer (no code needed). */
export const bestOffer = (offers: Offer[], context: OfferContext, price: number) =>
  applicableOffers(offers.filter((offer) => !offer.code.trim()), { ...context, code: "" }, price)[0] ?? null;

export type DiscountBlock = "negative" | "overPrice" | "needsManager" | "handedOver" | "reason" | null;

/** Can `role` set a manual discount of `amount` cents on this order? */
export const manualDiscountBlock = (
  job: Pick<Job, "price" | "status">,
  amount: number,
  reason: string,
  role: StaffRole,
): DiscountBlock => {
  if (amount < 0) return "negative";
  if (amount > job.price) return "overPrice";
  if (job.status === "done" && role !== "manager") return "handedOver";
  if (amount > 0 && !reason.trim()) return "reason";
  if (role !== "manager" && amount > Math.floor((job.price * FRONT_DESK_MANUAL_LIMIT_PERCENT) / 100)) return "needsManager";
  return null;
};

/** Changing an order's discount at all (offers included). */
export const canChangeDiscount = (job: Pick<Job, "status">, role: StaffRole): boolean =>
  role === "manager" || (role === "reception" && job.status !== "done");

/** Percent text for a discount, e.g. "−15 %". */
export const discountPercent = (price: number, discount: number): number =>
  price > 0 ? Math.round((discount / price) * 100) : 0;

/** Handed-over orders of a client before `before` (loyalty visits). */
export const clientVisits = (
  jobs: Array<Pick<Job, "clientID" | "customerPhone" | "status" | "start" | "id">>,
  client: { id: string | null; phone: string },
  excludeJobID?: string,
): number => {
  const phone = client.phone.replace(/\D/g, "");
  return jobs.filter(
    (job) =>
      job.id !== excludeJobID &&
      job.status === "done" &&
      ((client.id && job.clientID === client.id) || (phone && job.customerPhone.replace(/\D/g, "") === phone)),
  ).length;
};

/* ------------------------------------------------------------- cash-up */

export interface CashUp {
  byMethod: Record<string, number>;
  received: number;
  refunded: number;
  net: number;
  count: number;
}

/** The day's (or any period's) takings by payment method, refunds apart. */
export const cashUp = (
  payments: Array<{ amount: number; method: string; date: string; status?: string }>,
  from: Date,
  to: Date,
): CashUp => {
  const result: CashUp = { byMethod: {}, received: 0, refunded: 0, net: 0, count: 0 };
  for (const payment of payments) {
    const at = Date.parse(payment.date);
    if (at < from.getTime() || at >= to.getTime() || (payment.status && payment.status !== "paid")) continue;
    result.count += 1;
    result.byMethod[payment.method] = (result.byMethod[payment.method] ?? 0) + payment.amount;
    if (payment.amount >= 0) result.received += payment.amount;
    else result.refunded += -payment.amount;
  }
  result.net = result.received - result.refunded;
  return result;
};

/* -------------------------------------------------------- cash closing */

/**
 * End-of-day cash closing: the counted drawer against what the system says
 * came in as cash that day. Written once per day and never edited (the server
 * keeps it append-only), so the journal shows every shortfall or surplus.
 */
export interface CashClosing {
  id: string;
  /** Local day, yyyy-mm-dd. */
  day: string;
  /** Cash the system expects (cash payments minus cash refunds), cents. */
  expected: number;
  /** Cash counted in the drawer, cents. */
  counted: number;
  /** counted − expected. */
  difference: number;
  note: string;
  closedBy: string;
  closedAt: string;
}

export type ClosingBlock = "alreadyClosed" | "future" | "negative" | "note" | null;

export const dayKey = (date: Date): string =>
  `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;

export const closingFor = (closings: CashClosing[], day: string): CashClosing | null =>
  closings.find((closing) => closing.day === day) ?? null;

/** Can the drawer for `day` be closed with `counted` cents? */
export const closingBlock = (
  closings: CashClosing[],
  day: string,
  expected: number,
  counted: number,
  note: string,
  today: string,
): ClosingBlock => {
  if (closingFor(closings, day)) return "alreadyClosed";
  if (day > today) return "future";
  if (!Number.isFinite(counted) || counted < 0) return "negative";
  if (counted !== expected && !note.trim()) return "note";
  return null;
};
