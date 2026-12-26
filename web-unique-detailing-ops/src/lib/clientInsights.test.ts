import { describe, expect, it } from "vitest";

import type { Job, ServiceItem } from "./domain";
import { clientInsights, planState } from "./clientInsights";

const now = new Date(2026, 11, 20, 12, 0);
const at = (y: number, m: number, d: number) => new Date(y, m, d, 14, 0).toISOString();
const job = (service: string, completed: string, extra: Partial<Job> = {}): Job =>
  ({ id: Math.random().toString(36), service, vehicle: "Audi Q7", vehicleID: "car-1", status: "done", start: completed, end: completed, completedAt: completed, price: 10000, discount: 0, ...extra }) as unknown as Job;
const services = [{ name: "Keramika", repeatMonths: 12 }, { name: "PPF", repeatMonths: 24 }, { name: "Plovimas", repeatMonths: null }] as unknown as ServiceItem[];

describe("client insights", () => {
  it("adds up handed-over orders only", () => {
    const result = clientInsights(
      [job("Plovimas", at(2026, 0, 10), { price: 5000 }), job("Keramika", at(2026, 5, 1), { price: 90000, discount: 10000 }), job("Plovimas", at(2026, 11, 28), { status: "scheduled", price: 6000 })],
      services,
      now,
    );
    expect(result.spent).toBe(85000);
    expect(result.visits).toBe(2);
    expect(result.average).toBe(42500);
    expect(result.upcoming).toBe(6000);
    expect(result.firstVisit?.getMonth()).toBe(0);
    expect(result.lastVisit?.getMonth()).toBe(5);
  });

  it("plans repeatable services per car; the latest visit wins", () => {
    const result = clientInsights(
      [
        job("Keramika", at(2025, 0, 5)),
        job("Keramika", at(2026, 0, 5)),
        job("Keramika", at(2025, 11, 1), { vehicleID: "car-2", vehicle: "BMW X5" }),
        job("PPF", at(2026, 2, 1)),
      ],
      services,
      now,
    );
    expect(result.plan.map((item) => [item.vehicle, item.service, item.state])).toEqual([
      ["BMW X5", "Keramika", "overdue"],
      ["Audi Q7", "Keramika", "soon"],
      ["Audi Q7", "PPF", "ok"],
    ]);
    expect(result.plan[1].due.getFullYear()).toBe(2027);
  });

  it("knows soon from overdue", () => {
    expect(planState(new Date(2026, 11, 19), now)).toBe("overdue");
    expect(planState(new Date(2027, 0, 15), now)).toBe("soon");
    expect(planState(new Date(2027, 3, 1), now)).toBe("ok");
  });

  it("is empty for a new client", () => {
    const result = clientInsights([], services, now);
    expect(result).toMatchObject({ spent: 0, visits: 0, average: 0, firstVisit: null, lastVisit: null, plan: [] });
  });
});
