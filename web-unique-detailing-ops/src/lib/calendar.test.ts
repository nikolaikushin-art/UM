import { describe, expect, it } from "vitest";
import {
  addMonths,
  applyFilters,
  bayConflicts,
  calendarBays,
  emptyFilters,
  moveJob,
  outsideHours,
  shiftAnchor,
  snapToSlot,
  staffConflicts,
  startOfWeek,
  viewDays,
} from "./calendar";
import { defaultBays, defaultZones } from "./zones";
import type { Job } from "./domain";

const job = (over: Partial<Job>): Job =>
  ({
    id: "j1", vehicle: "BMW X5", plate: "ABC123", customerName: "Jonas", customerPhone: "+37060000000",
    service: "Poliravimas", bay: 1, start: new Date(2026, 11, 14, 10).toISOString(), end: new Date(2026, 11, 14, 12).toISOString(),
    price: 100, status: "scheduled", assetName: "", assignedTo: "Tomas", steps: [], materials: [], photos: [], notes: "",
    completedAt: null, clientID: null, vehicleID: null, discount: 0, checkIn: null, handover: null, invoice: null, history: [],
    ...over,
  }) as Job;

describe("calendar", () => {
  it("weeks start on Monday and views cover the right days", () => {
    const wed = new Date(2026, 11, 16);
    expect(startOfWeek(wed).getDay()).toBe(1);
    expect(viewDays("week", wed)).toHaveLength(7);
    expect(viewDays("workweek", wed).map((d) => d.getDay())).toEqual([1, 2, 3, 4, 5]);
    expect(viewDays("month", wed)).toHaveLength(42);
    expect(viewDays("month", wed)[0].getDay()).toBe(1);
  });

  it("prev/next step by the view's period, months clamp the day", () => {
    const d = new Date(2026, 0, 31);
    expect(addMonths(d, 1).getMonth()).toBe(1);
    expect(addMonths(d, 1).getDate()).toBe(28);
    expect(shiftAnchor("week", new Date(2026, 11, 14), 1).getDate()).toBe(21);
    expect(shiftAnchor("day", new Date(2026, 11, 14), -1).getDate()).toBe(13);
  });

  it("detects bay clashes, ignores handed-over jobs and the job itself", () => {
    const jobs = [job({}), job({ id: "j2", bay: 2 }), job({ id: "j3", status: "done" })];
    const s = new Date(2026, 11, 14, 11), e = new Date(2026, 11, 14, 13);
    expect(bayConflicts(jobs, "bay-1", s, e).map((j) => j.id)).toEqual(["j1"]);
    expect(bayConflicts(jobs, "bay-1", s, e, "j1")).toEqual([]);
    expect(bayConflicts(jobs, "bay-1", new Date(2026, 11, 14, 12), new Date(2026, 11, 14, 13))).toEqual([]);
    expect(staffConflicts(jobs, "Tomas", s, e).map((j) => j.id).sort()).toEqual(["j1", "j2"]);
  });

  it("moves keep the duration; slots snap to 30 minutes inside working hours", () => {
    const target = calendarBays(defaultZones(), defaultBays()).find((bay) => bay.id === "bay-klijavimas-2")!;
    const moved = moveJob(job({}), new Date(2026, 11, 15, 9), target);
    expect([moved.bay, moved.bayId]).toEqual([2, "bay-klijavimas-2"]);
    expect(new Date(moved.end).getTime() - new Date(moved.start).getTime()).toBe(2 * 3_600_000);
    const snapped = snapToSlot(new Date(2026, 11, 15), 10.2);
    expect([snapped.getHours(), snapped.getMinutes()]).toEqual([10, 0]);
    expect(snapToSlot(new Date(2026, 11, 15), 5).getHours()).toBe(8);
    expect(outsideHours(new Date(2026, 11, 15, 20), new Date(2026, 11, 15, 22))).toBe(true);
  });

  it("lists bays zone by zone and keeps bays that only old bookings use", () => {
    const zones = defaultZones();
    const bays = defaultBays().map((bay) => (bay.id === "bay-3" ? { ...bay, active: false } : bay));
    const list = calendarBays(zones, bays, [job({ bay: 3 }), job({ bay: 7 })]);
    expect(list.filter((b) => b.bookable).map((b) => b.label)).toEqual([
      "Plovykla · Boksas 1", "Plovykla · Boksas 2", "Detailingas · Boksas 1", "Detailingas · Boksas 2", "Klijavimas · Boksas 1", "Klijavimas · Boksas 2",
    ]);
    expect(list.filter((b) => !b.bookable).map((b) => b.id)).toEqual(["bay-3", "bay-7"]);
    // Same name in two zones never clashes: clashes go by bay id.
    expect(bayConflicts([job({ bayId: "bay-plovykla-1" })], "bay-1", new Date(2026, 11, 14, 10), new Date(2026, 11, 14, 11))).toEqual([]);
  });

  it("filters by master, status, bay and free text", () => {
    const jobs = [job({}), job({ id: "j2", assignedTo: "Mantas", status: "inProgress", bay: 2, plate: "XYZ999" })];
    expect(applyFilters(jobs, { ...emptyFilters, assignee: "Mantas" }).map((j) => j.id)).toEqual(["j2"]);
    expect(applyFilters(jobs, { ...emptyFilters, status: "scheduled" }).map((j) => j.id)).toEqual(["j1"]);
    expect(applyFilters(jobs, { ...emptyFilters, bay: "bay-2" }).map((j) => j.id)).toEqual(["j2"]);
    const klijavimas = job({ id: "j3", bayId: "bay-klijavimas-1" });
    expect(applyFilters([...jobs, klijavimas], { ...emptyFilters, zone: "zone-klijavimas" }, defaultBays()).map((j) => j.id)).toEqual(["j3"]);
    expect(applyFilters([...jobs, klijavimas], { ...emptyFilters, zone: "zone-detailingas" }, defaultBays()).map((j) => j.id)).toEqual(["j1", "j2"]);
    expect(applyFilters(jobs, { ...emptyFilters, query: "xyz" }).map((j) => j.id)).toEqual(["j2"]);
  });
});
