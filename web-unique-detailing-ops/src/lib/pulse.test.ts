import { describe, expect, it } from "vitest";

import type { Job } from "./domain";
import { ownerPulse } from "./pulse";

const job = (over: Partial<Job>): Job =>
  ({
    id: Math.random().toString(36),
    vehicle: "Audi",
    plate: "",
    customerName: "A",
    customerPhone: "+37060000001",
    service: "Plovimas",
    bay: 1,
    start: "2026-12-01T08:00:00.000Z",
    end: "2026-12-01T10:00:00.000Z",
    price: 10000,
    status: "done",
    assetName: "",
    assignedTo: "Tomas",
    steps: [],
    materials: [],
    photos: [],
    notes: "",
    completedAt: "2026-12-01T10:00:00.000Z",
    clientID: "c1",
    vehicleID: null,
    discount: 0,
    checkIn: null,
    handover: null,
    invoice: null,
    history: [],
    ...over,
  }) as Job;

describe("owner pulse", () => {
  const now = new Date(2026, 11, 17, 15, 0); // Thursday 17 Dec 2026, 15:00 local
  const at = (d: number, h = 12) => new Date(2026, 11, d, h, 0).toISOString();

  it("counts revenue after discount for handed-over orders only", () => {
    const pulse = ownerPulse(
      [
        job({ completedAt: at(17, 10), discount: 2000 }),
        job({ completedAt: at(17, 11), status: "ready" }),
        job({ completedAt: at(17, 16) }), // later today: not yet
      ],
      now,
    );
    expect(pulse.today.revenue).toBe(8000);
    expect(pulse.today.orders).toBe(1);
  });

  it("compares the week so far with the same stretch of last week", () => {
    const pulse = ownerPulse(
      [
        job({ completedAt: at(15) }), // this Tue
        job({ completedAt: at(8) }), // last Tue
        job({ completedAt: at(8) }),
        job({ completedAt: at(11) }), // last Fri: after the same moment, not compared
      ],
      now,
    );
    expect(pulse.week.revenue).toBe(10000);
    expect(pulse.week.previous).toBe(20000);
    expect(pulse.week.change).toBe(-50);
  });

  it("has no change figure when the previous period was empty", () => {
    expect(ownerPulse([job({ completedAt: at(16) })], now).week.change).toBeNull();
  });

  it("ranks masters and computes the average check for the month", () => {
    const pulse = ownerPulse(
      [job({ completedAt: at(2), assignedTo: "Jonas", price: 30000 }), job({ completedAt: at(3) }), job({ completedAt: at(4) })],
      now,
    );
    expect(pulse.masters[0]).toEqual({ name: "Jonas", revenue: 30000, orders: 1 });
    expect(pulse.masters[1]).toEqual({ name: "Tomas", revenue: 20000, orders: 2 });
    expect(pulse.averageCheck).toBe(16667);
  });

  it("knows returning clients and the booked pipeline", () => {
    const pulse = ownerPulse(
      [
        job({ clientID: "old", completedAt: new Date(2026, 9, 5).toISOString() }),
        job({ clientID: "old", completedAt: at(3) }),
        job({ clientID: "new", completedAt: at(4) }),
        job({ status: "scheduled", completedAt: null, start: at(28), price: 45000 }),
      ],
      now,
    );
    expect(pulse.returning).toBe(0.5);
    expect(pulse.pipeline).toBe(45000);
  });

  it("draws 30 days ending today", () => {
    const pulse = ownerPulse([job({ completedAt: at(17, 9) })], now);
    expect(pulse.trend).toHaveLength(30);
    expect(pulse.trend[29].revenue).toBe(10000);
  });
});
