/**
 * Business rules of an order, in one place, shared by the store (which refuses
 * what breaks them) and the screens (which explain why a button is missing).
 * The same rules live in Android (data/Rules.kt) and iOS (Models/Rules.swift).
 */
import type { Job, JobStatus, Payment } from "./domain";

/** Statuses from which the car can be checked in. */
export const canCheckIn = (status: JobStatus): boolean => status === "scheduled";

/** Work can be finished once the car is in the studio and not finished yet. */
export const canCompleteWork = (status: JobStatus): boolean =>
  status === "checkedIn" || status === "pending" || status === "inProgress";

/** Only a finished car is handed over. */
export const canHandOver = (status: JobStatus): boolean => status === "ready";

/** Statuses a booking may be set to directly (the rest have their own flow). */
export const directStatuses: readonly JobStatus[] = ["scheduled", "checkedIn", "pending", "inProgress"];

export type DeleteJobBlock = "payments" | "invoice" | null;

/**
 * An order with money on it or an issued invoice is bookkeeping: it is never
 * deleted (refund the payments instead). Anything else may be deleted after
 * confirmation.
 */
export const deleteJobBlock = (job: Pick<Job, "id" | "invoice">, payments: Array<Pick<Payment, "jobID">>): DeleteJobBlock => {
  if (payments.some((payment) => payment.jobID === job.id)) return "payments";
  if (job.invoice) return "invoice";
  return null;
};

/** A payment is refundable once: positive, and not refunded already. */
export const canRefund = (payment: Pick<Payment, "id" | "amount" | "refundOf">, payments: Array<Pick<Payment, "refundOf">>): boolean =>
  payment.amount > 0 && !payment.refundOf && !payments.some((entry) => entry.refundOf === payment.id);

/** Material can only be written off from what is on the shelf. */
export const fitsStock = (onHand: number, quantity: number): boolean => quantity > 0 && quantity <= onHand + 1e-9;
