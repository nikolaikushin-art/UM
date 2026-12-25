import { describe, expect, it } from "vitest";

import type { Job, ShiftRecord, StaffMember } from "./domain";
import { monthRange, payroll, payrollCsv } from "./payroll";

const person = (id: string, fullName: string, isActive = true): StaffMember =>
  ({ id, fullName, email: `${id}@um.lt`, role: "master", initials: "", dailyTarget: 6, isActive, createdAt: "2026-01-01T00:00:00Z" }) as StaffMember;

const job = (assignedTo: string, completedAt: string, price = 10000, discount = 0, status: Job["status"] = "done"): Job =>
  ({ id: Math.random().toString(36), assignedTo, completedAt, end: completedAt, start: completedAt, price, discount, status, photos: [], steps: [], history: [] }) as unknown as Job;

const now = new Date(2026, 11, 20, 12, 0);

describe("payroll", () => {
  const staff = [person("t", "Tomas Jonaitis"), person("j", "Jonas Petraitis"), person("x", "Buvęs Meistras", false)];

  it("pays commission on handed-over orders after discount, plus fixed pay", () => {
    const result = payroll(
      [job("Tomas Jonaitis", new Date(2026, 11, 3).toISOString(), 30000, 5000), job("tomas  jonaitis", new Date(2026, 11, 4).toISOString(), 20000)],
      staff,
      [],
      { t: { percent: 30, base: 50000 } },
      0,
      now,
    );
    const tomas = result.rows.find((row) => row.staffId === "t")!;
    expect(tomas.orders).toBe(2);
    expect(tomas.revenue).toBe(45000);
    expect(tomas.commission).toBe(13500);
    expect(tomas.total).toBe(63500);
  });

  it("only counts this month up to now and handed-over orders", () => {
    const result = payroll(
      [
        job("Tomas Jonaitis", new Date(2026, 10, 30).toISOString()),
        job("Tomas Jonaitis", new Date(2026, 11, 25).toISOString()),
        job("Tomas Jonaitis", new Date(2026, 11, 5).toISOString(), 10000, 0, "ready"),
      ],
      staff,
      [],
      { t: { percent: 30, base: 0 } },
      0,
      now,
    );
    expect(result.rows.find((row) => row.staffId === "t")?.orders ?? 0).toBe(0);
  });

  it("last month is the whole calendar month", () => {
    const { from, to } = monthRange(-1, now);
    expect(from.getMonth()).toBe(10);
    expect(to.getMonth()).toBe(11);
    expect(to.getDate()).toBe(1);
    const result = payroll([job("Jonas Petraitis", new Date(2026, 10, 30, 18).toISOString())], staff, [], {}, -1, now);
    expect(result.rows[0].name).toBe("Jonas Petraitis");
  });

  it("shows people with fixed pay and no orders, but not those who left", () => {
    const result = payroll([], staff, [], { j: { percent: 0, base: 90000 }, x: { percent: 10, base: 1000 } }, 0, now);
    expect(result.rows.map((row) => row.staffId)).toEqual(["j"]);
    expect(result.totals.pay).toBe(90000);
  });

  it("keeps orders assigned to a name that is not on the team, without pay", () => {
    const result = payroll([job("Svečias", new Date(2026, 11, 2).toISOString())], staff, [], {}, 0, now);
    expect(result.rows[0]).toMatchObject({ staffId: null, name: "Svečias", orders: 1, total: 0 });
  });

  it("adds shift hours inside the month", () => {
    const shifts: ShiftRecord[] = [
      { id: "1", staffID: "t", start: new Date(2026, 11, 2, 9).toISOString(), end: new Date(2026, 11, 2, 17, 30).toISOString() },
      { id: "2", staffID: "t", start: new Date(2026, 10, 30, 20).toISOString(), end: new Date(2026, 11, 1, 2).toISOString() },
    ];
    const result = payroll([], staff, shifts, {}, 0, now);
    expect(result.rows.find((row) => row.staffId === "t")?.hours).toBe(10.5);
  });

  it("writes a CSV the accountant can open", () => {
    const result = payroll([job("Tomas Jonaitis", new Date(2026, 11, 3).toISOString(), 12345)], staff, [], { t: { percent: 25.5, base: 0 } }, 0, now);
    const csv = payrollCsv(result, { name: "Vardas", orders: "Užs.", revenue: "Pajamos", percent: "%", commission: "Komisinis", base: "Bazė", total: "Iš viso", hours: "Val." });
    expect(csv.startsWith("\ufeff")).toBe(true);
    expect(csv).toContain('"Tomas Jonaitis";1;123,45;25,5;31,48;0,00;31,48;0');
  });
});
