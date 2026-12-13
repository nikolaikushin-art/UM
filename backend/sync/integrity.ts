/**
 * Server-side bookkeeping rules. Clients enforce them too; the server makes
 * sure no device (an old app version, a bug, a tampered client) can break them:
 *
 *  - payments are append-only: never deleted, and their money fields never
 *    change; a refund is a new negative payment referencing an existing paid
 *    one, at most one refund per payment;
 *  - the audit journal is append-only: entries are never edited, and deleted
 *    only once older than the retention window (180 days);
 *  - an order with a live payment is never deleted — except the manager's full
 *    database purge, which removes the order and its payments together.
 *
 * A rejected row is not written. Instead the stored row is "touched" (its
 * revision bumped) so the device that sent it pulls the server's truth back on
 * its next sync — its local copy heals instead of drifting.
 */
import type { Pool } from "pg";

export interface IncomingRow {
  collection: string;
  id: string;
  data: Record<string, unknown> | null;
  deleted: boolean;
}

/** Journal entries may be dropped by the apps' retention only after this age. */
const AUDIT_RETENTION_MS = 179 * 86_400_000;

const PAYMENT_FIELDS = ["amount", "jobID", "refundOf", "method"] as const;

const sameValue = (a: unknown, b: unknown): boolean => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
const lower = (value: unknown): string => (typeof value === "string" ? value.toLowerCase() : "");

export interface Verdict {
  /** Indexes of rows to write. */
  accepted: number[];
  /** Rows refused; `touch` = the stored row exists and should be re-sent to devices. */
  rejected: Array<{ index: number; collection: string; id: string; reason: string; touch: boolean }>;
}

const CLOSING_FIELDS = ["day", "expected", "counted", "difference"];

export async function checkIntegrity(pool: Pool, studio: string, rows: IncomingRow[]): Promise<Verdict> {
  const verdict: Verdict = { accepted: [], rejected: [] };
  // An order's discount stays within 0…price, whatever a device sends.
  const badDiscount = new Set<number>();
  rows.forEach((row, index) => {
    if (row.collection !== "jobs" || row.deleted || !row.data) return;
    const discount = row.data.discount;
    if (discount === undefined || discount === null) return;
    const price = Number(row.data.price);
    if (typeof discount !== "number" || !Number.isFinite(discount) || discount < 0 || (Number.isFinite(price) && discount > price)) {
      badDiscount.add(index);
      verdict.rejected.push({ index, collection: row.collection, id: row.id, reason: "discount must be between 0 and the price", touch: true });
    }
  });
  const relevant = rows.some((row) => row.collection === "payments" || row.collection === "audit" || row.collection === "cashClosings" || (row.collection === "jobs" && row.deleted));
  if (!relevant) {
    verdict.accepted = rows.map((_, index) => index).filter((index) => !badDiscount.has(index));
    return verdict;
  }

  // What the server already holds for the payment / audit rows in this batch.
  const keys = rows.filter((row) => row.collection === "payments" || row.collection === "audit" || row.collection === "cashClosings");
  const stored = new Map<string, { data: Record<string, unknown> | null; deleted: boolean }>();
  if (keys.length) {
    const { rows: found } = await pool.query(
      `select collection, id, data, deleted from sync_records
        where studio = $1 and (collection, id) in (select * from unnest($2::text[], $3::text[]))`,
      [studio, keys.map((row) => row.collection), keys.map((row) => row.id)],
    );
    for (const row of found) stored.set(`${row.collection}/${row.id}`, { data: row.data, deleted: row.deleted });
  }

  // Live payments per order and refunds per payment (stored + this batch).
  const deletedJobs = rows.filter((row) => row.collection === "jobs" && row.deleted).map((row) => row.id);
  const needsPayments = deletedJobs.length > 0 || rows.some((row) => row.collection === "payments");
  const livePayments: Array<{ id: string; jobID: string; refundOf: string; amount: number; status: string }> = [];
  if (needsPayments) {
    const { rows: payments } = await pool.query(
      `select id, data from sync_records where studio = $1 and collection = 'payments' and not deleted`,
      [studio],
    );
    for (const row of payments) {
      const data = (row.data ?? {}) as Record<string, unknown>;
      livePayments.push({ id: row.id, jobID: lower(data.jobID), refundOf: lower(data.refundOf), amount: Number(data.amount ?? 0), status: String(data.status ?? "paid") });
    }
  }

  // Orders already deleted on the server (a purge split over several batches).
  const deletedOnServer = new Set<string>();
  const paymentJobs = rows.filter((row) => row.collection === "payments" && row.deleted).map((row) => lower(stored.get(`payments/${row.id}`)?.data?.jobID));
  if (paymentJobs.length) {
    const { rows: gone } = await pool.query(
      `select lower(id) as id from sync_records where studio = $1 and collection = 'jobs' and deleted and lower(id) = any($2::text[])`,
      [studio, paymentJobs],
    );
    for (const row of gone) deletedOnServer.add(row.id);
  }

  // Days already closed (cash drawer), id → day.
  const closedDays = new Map<string, string>();
  if (rows.some((row) => row.collection === "cashClosings")) {
    const { rows: closings } = await pool.query(
      `select lower(id) as id, data->>'day' as day from sync_records where studio = $1 and collection = 'cashClosings' and not deleted`,
      [studio],
    );
    for (const row of closings) closedDays.set(row.id, String(row.day));
  }

  const refundsAccepted = new Set<string>();
  rows.forEach((row, index) => {
    if (badDiscount.has(index)) return;
    const key = `${row.collection}/${row.id}`;
    const existing = stored.get(key);
    const reject = (reason: string) =>
      verdict.rejected.push({ index, collection: row.collection, id: row.id, reason, touch: Boolean(existing && !existing.deleted) });

    if (row.collection === "audit") {
      // Entries are written once; a re-send of the same entry (any id case) is harmless.
      if (existing && !existing.deleted && row.deleted) {
        const at = Date.parse(String((existing.data ?? {}).date ?? ""));
        if (!(Number.isFinite(at) && Date.now() - at > AUDIT_RETENTION_MS)) return reject("audit is append-only");
      }
      if (existing && !existing.deleted && !row.deleted && !sameValue((existing.data ?? {}).action, row.data?.action)) return reject("audit is append-only");
    } else if (row.collection === "payments") {
      if (existing && !existing.deleted) {
        // Only a full purge removes a payment: its order goes in the same batch
        // (or is already gone).
        if (row.deleted) {
          const jobID = lower((existing.data ?? {}).jobID);
          const orderGoes = rows.some((other) => other.collection === "jobs" && other.deleted && other.id.toLowerCase() === jobID) || deletedOnServer.has(jobID);
          if (!orderGoes) return reject("payments are never deleted");
          verdict.accepted.push(index);
          return;
        }
        const before = existing.data ?? {};
        const after = row.data ?? {};
        // Ids compare case-insensitively: iOS writes UUIDs upper-case, web and Android lower-case.
        const norm = (data: Record<string, unknown>, field: (typeof PAYMENT_FIELDS)[number]) =>
          field === "amount" ? Number(data[field] ?? 0) : field === "method" ? data[field] ?? null : lower(data[field]);
        if (PAYMENT_FIELDS.some((field) => !sameValue(norm(before, field), norm(after, field)))) return reject("payment amounts are immutable");
      } else if (!row.deleted && row.data) {
        const amount = Number(row.data.amount ?? 0);
        const refundOf = lower(row.data.refundOf);
        if (!Number.isFinite(amount) || amount === 0) return reject("payment amount must be non-zero");
        if (refundOf) {
          const original = livePayments.find((payment) => payment.id.toLowerCase() === refundOf);
          const already = livePayments.some((payment) => payment.refundOf === refundOf && payment.id.toLowerCase() !== row.id.toLowerCase());
          if (amount >= 0) return reject("a refund is negative");
          if (!original || original.amount <= 0) return reject("refund of an unknown payment");
          if (-amount > original.amount) return reject("refund exceeds the payment");
          if (already || refundsAccepted.has(refundOf)) return reject("payment already refunded");
          refundsAccepted.add(refundOf);
        } else if (amount < 0) {
          return reject("a negative payment must be a refund");
        }
      }
    } else if (row.collection === "cashClosings") {
      // A closed drawer is a record of fact: written once, never edited or deleted.
      if (existing && !existing.deleted) {
        if (row.deleted) return reject("cash closings are never deleted");
        if (CLOSING_FIELDS.some((field) => !sameValue((existing.data ?? {})[field], row.data?.[field]))) return reject("cash closings are immutable");
      } else if (!row.deleted) {
        const day = String(row.data?.day ?? "");
        const id = row.id.toLowerCase();
        if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) return reject("cash closing needs a day");
        if ([...closedDays].some(([other, otherDay]) => other !== id && otherDay === day)) return reject("this day is already closed");
        closedDays.set(id, day);
      }
    } else if (row.collection === "jobs" && row.deleted) {
      const jobID = row.id.toLowerCase();
      const purged = (paymentID: string) =>
        rows.some((other) => other.collection === "payments" && other.deleted && other.id.toLowerCase() === paymentID.toLowerCase());
      const paid = livePayments.some((payment) => payment.jobID === jobID && !purged(payment.id)) ||
        rows.some((other) => other.collection === "payments" && !other.deleted && lower(other.data?.jobID) === jobID);
      if (paid) {
        verdict.rejected.push({ index, collection: row.collection, id: row.id, reason: "an order with payments is never deleted", touch: true });
        return;
      }
    }
    verdict.accepted.push(index);
  });
  return verdict;
}

/** Bumps the revision of stored rows, so devices re-pull the server's version. */
export async function touch(pool: Pool, studio: string, rows: Array<{ collection: string; id: string }>): Promise<void> {
  if (!rows.length) return;
  await pool.query(
    `update sync_records set client_ts = client_ts
      where studio = $1 and (collection, id) in (select * from unnest($2::text[], $3::text[]))`,
    [studio, rows.map((row) => row.collection), rows.map((row) => row.id)],
  );
}
