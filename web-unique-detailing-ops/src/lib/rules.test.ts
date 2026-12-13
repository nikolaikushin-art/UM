import { describe, expect, it } from "vitest";
import { canCheckIn, canCompleteWork, canHandOver, canRefund, deleteJobBlock, directStatuses, fitsStock } from "./rules";

describe("order rules", () => {
  it("moves through the lifecycle in order", () => {
    expect(canCheckIn("scheduled")).toBe(true);
    expect(canCheckIn("ready")).toBe(false);
    expect(canCompleteWork("scheduled")).toBe(false);
    expect(canCompleteWork("inProgress")).toBe(true);
    expect(canHandOver("inProgress")).toBe(false);
    expect(canHandOver("ready")).toBe(true);
    expect(directStatuses).not.toContain("done");
    expect(directStatuses).not.toContain("ready");
  });

  it("never deletes an order with money or an invoice on it", () => {
    expect(deleteJobBlock({ id: "j", invoice: null }, [{ jobID: "j" }])).toBe("payments");
    expect(deleteJobBlock({ id: "j", invoice: { number: 1 } as never }, [])).toBe("invoice");
    expect(deleteJobBlock({ id: "j", invoice: null }, [{ jobID: "other" }])).toBeNull();
  });

  it("refunds a payment once, never a refund", () => {
    const paid = { id: "p", amount: 100, refundOf: null };
    expect(canRefund(paid, [])).toBe(true);
    expect(canRefund(paid, [{ refundOf: "p" }])).toBe(false);
    expect(canRefund({ id: "r", amount: -100, refundOf: "p" }, [])).toBe(false);
  });

  it("writes off only what is on the shelf", () => {
    expect(fitsStock(2, 2)).toBe(true);
    expect(fitsStock(2, 2.5)).toBe(false);
    expect(fitsStock(2, 0)).toBe(false);
  });
});
