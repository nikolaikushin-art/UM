import { describe, expect, it } from "vitest";
import { applicableOffers, bestOffer, canChangeDiscount, cashUp, clientVisits, manualDiscountBlock, offerBlock, offerDiscount, type Offer } from "./pricing";

const offer = (patch: Partial<Offer>): Offer => ({
  id: "o", name: "Akcija", kind: "percent", value: 10, services: [], startsOn: null, endsOn: null,
  code: "", minVisits: 0, active: true, createdAt: "", ...patch,
});
const ctx = { service: "Poliravimas", date: new Date(2026, 11, 14), clientVisits: 0 };

describe("offers", () => {
  it("applies only when active, in its dates, for its services, visits and code", () => {
    expect(offerBlock(offer({}), ctx)).toBeNull();
    expect(offerBlock(offer({ active: false }), ctx)).toBe("inactive");
    expect(offerBlock(offer({ startsOn: "2026-12-15" }), ctx)).toBe("notStarted");
    expect(offerBlock(offer({ endsOn: "2026-12-13" }), ctx)).toBe("ended");
    expect(offerBlock(offer({ endsOn: "2026-12-14" }), ctx)).toBeNull(); // last day inclusive
    expect(offerBlock(offer({ services: ["Keramika"] }), ctx)).toBe("service");
    expect(offerBlock(offer({ minVisits: 3 }), { ...ctx, clientVisits: 2 })).toBe("visits");
    expect(offerBlock(offer({ minVisits: 3 }), { ...ctx, clientVisits: 3 })).toBeNull();
    expect(offerBlock(offer({ code: "ZIEMA" }), ctx)).toBe("code");
    expect(offerBlock(offer({ code: "ZIEMA" }), { ...ctx, code: " ziema " })).toBeNull();
  });

  it("never discounts more than the price, rounds percent to the cent", () => {
    expect(offerDiscount({ kind: "percent", value: 15 }, 33_333)).toBe(5000);
    expect(offerDiscount({ kind: "amount", value: 50_000 }, 20_000)).toBe(20_000);
    expect(offerDiscount({ kind: "percent", value: 150 }, 10_000)).toBe(10_000);
    expect(offerDiscount({ kind: "amount", value: 1000 }, 0)).toBe(0);
  });

  it("suggests the best automatic offer; code offers only when the code is named", () => {
    const offers = [offer({ id: "a", value: 10 }), offer({ id: "b", kind: "amount", value: 3000 }), offer({ id: "c", value: 50, code: "VIP" })];
    expect(bestOffer(offers, ctx, 20_000)?.offer.id).toBe("b");
    expect(applicableOffers(offers, { ...ctx, code: "vip" }, 20_000).map((e) => e.offer.id)).toEqual(["c", "b", "a"]);
  });
});

describe("manual discounts", () => {
  const job = { price: 20_000, status: "scheduled" as const };
  it("limits the front desk to 10 %, needs a reason, never above the price", () => {
    expect(manualDiscountBlock(job, 2000, "Nuolatinis", "reception")).toBeNull();
    expect(manualDiscountBlock(job, 2001, "Nuolatinis", "reception")).toBe("needsManager");
    expect(manualDiscountBlock(job, 2001, "Nuolatinis", "manager")).toBeNull();
    expect(manualDiscountBlock(job, 1000, " ", "manager")).toBe("reason");
    expect(manualDiscountBlock(job, 20_001, "x", "manager")).toBe("overPrice");
    expect(manualDiscountBlock(job, -1, "x", "manager")).toBe("negative");
    expect(manualDiscountBlock({ price: 20_000, status: "done" }, 100, "x", "reception")).toBe("handedOver");
    expect(canChangeDiscount({ status: "done" }, "reception")).toBe(false);
    expect(canChangeDiscount({ status: "done" }, "manager")).toBe(true);
    expect(canChangeDiscount({ status: "inProgress" }, "master")).toBe(false);
  });
});

describe("loyalty visits and cash-up", () => {
  it("counts handed-over orders of the client (by id or phone)", () => {
    const jobs = [
      { id: "1", clientID: "c", customerPhone: "", status: "done", start: "" },
      { id: "2", clientID: null, customerPhone: "+370 600 00001", status: "done", start: "" },
      { id: "3", clientID: "c", customerPhone: "", status: "scheduled", start: "" },
    ] as never[];
    expect(clientVisits(jobs, { id: "c", phone: "37060000001" })).toBe(2);
  });

  it("sums the day's takings by method, refunds apart", () => {
    const at = (h: number) => new Date(2026, 11, 14, h).toISOString();
    const result = cashUp(
      [
        { amount: 10_000, method: "card", date: at(10) },
        { amount: 5000, method: "cash", date: at(11) },
        { amount: -2000, method: "card", date: at(12) },
        { amount: 9999, method: "cash", date: new Date(2026, 11, 13, 12).toISOString() },
      ],
      new Date(2026, 11, 14),
      new Date(2026, 11, 15),
    );
    expect(result).toEqual({ byMethod: { card: 8000, cash: 5000 }, received: 15_000, refunded: 2000, net: 13_000, count: 3 });
  });
});

describe("cash closing", () => {
  it("closes once per day, needs a note on a difference, never for the future", async () => {
    const { closingBlock } = await import("./pricing");
    const closed = [{ id: "c", day: "2026-12-12", expected: 0, counted: 0, difference: 0, note: "", closedBy: "", closedAt: "" }];
    expect(closingBlock(closed, "2026-12-12", 100, 100, "", "2026-12-13")).toBe("alreadyClosed");
    expect(closingBlock(closed, "2026-12-14", 100, 100, "", "2026-12-13")).toBe("future");
    expect(closingBlock(closed, "2026-12-13", 100, -1, "", "2026-12-13")).toBe("negative");
    expect(closingBlock(closed, "2026-12-13", 100, 90, " ", "2026-12-13")).toBe("note");
    expect(closingBlock(closed, "2026-12-13", 100, 90, "Grąža klientui", "2026-12-13")).toBeNull();
    expect(closingBlock(closed, "2026-12-13", 100, 100, "", "2026-12-13")).toBeNull();
  });
});
