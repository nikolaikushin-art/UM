import { describe, expect, it } from "vitest";
import {
  activeZones, bayNameError, bookableBays, checkDeleteBay, checkDeleteZone, defaultBays, defaultZones, jobBayID,
  legacyNumber, missingStructure, nextBayNames, placeLabel, reorder, zoneBays, zoneNameError, type Bay,
} from "./zones";

const job = (bay: number, status = "booked", bayId?: string) => ({ bay, status, end: "2026-12-13T12:00:00Z", bayId }) as never;

describe("zones", () => {
  it("creates the three default zones once, with the legacy bays in Detailingas", () => {
    const first = missingStructure([], [], [job(1), job(2)], false);
    expect(first.zones.map((zone) => zone.name)).toEqual(["Plovykla", "Detailingas", "Klijavimas"]);
    expect(first.bays.find((bay) => bay.id === "bay-2")?.zoneId).toBe("zone-detailingas");
    // Already initialised (e.g. the admin deleted every zone): no defaults come back.
    expect(missingStructure([], [], [], true).zones).toEqual([]);
  });

  it("adds a bay for a legacy bay number no bay covers, deterministically", () => {
    const add = missingStructure(defaultZones(), defaultBays(), [job(5), job(5), job(2)], true);
    expect(add.bays.map((bay) => [bay.id, bay.name, bay.zoneId])).toEqual([["bay-5", "Boksas 5", "zone-detailingas"]]);
  });

  it("maps old jobs to their bay and labels them with zone and bay", () => {
    expect(jobBayID(job(2))).toBe("bay-2");
    expect(jobBayID(job(2, "booked", "bay-klijavimas-1"))).toBe("bay-klijavimas-1");
    expect(placeLabel(defaultZones(), defaultBays(), job(2))).toBe("Detailingas · Boksas 2");
    expect(placeLabel(defaultZones(), defaultBays(), job(9))).toBe("Boksas 9");
  });

  it("offers only active bays of active zones, each zone its own", () => {
    const zones = defaultZones().map((zone) => (zone.name === "Klijavimas" ? { ...zone, active: false } : zone));
    const bays = defaultBays().map((bay) => (bay.id === "bay-plovykla-2" ? { ...bay, active: false } : bay));
    const ids = bookableBays(zones, bays).map((entry) => entry.bay.id);
    expect(ids).toEqual(["bay-plovykla-1", "bay-1", "bay-2", "bay-3"]);
    expect(activeZones(zones).map((zone) => zone.name)).toEqual(["Plovykla", "Detailingas"]);
    expect(zoneBays(bays, "zone-plovykla", true)).toHaveLength(2);
  });

  it("validates names: unique zone names, bay names unique within a zone", () => {
    expect(zoneNameError(defaultZones(), "  plovykla ")).toBe("duplicate");
    expect(zoneNameError(defaultZones(), "Plovykla", "zone-plovykla")).toBeNull();
    expect(zoneNameError(defaultZones(), " ")).toBe("empty");
    expect(bayNameError(defaultBays(), "zone-plovykla", "boksas 1")).toBe("duplicate");
    expect(bayNameError(defaultBays(), "zone-plovykla", "Boksas 3")).toBeNull();
  });

  it("blocks deleting a bay or zone with unfinished jobs and archives used ones", () => {
    expect(checkDeleteBay([job(1)], "bay-1")).toEqual({ ok: false, activeJobs: 1 });
    expect(checkDeleteBay([job(1, "done")], "bay-1")).toEqual({ ok: true, archive: true });
    expect(checkDeleteBay([], "bay-1")).toEqual({ ok: true, archive: false });
    expect(checkDeleteZone([job(2)], defaultBays(), "zone-detailingas")).toEqual({ ok: false, activeJobs: 1 });
    expect(checkDeleteZone([job(2)], defaultBays(), "zone-plovykla")).toEqual({ ok: true, archive: false });
  });

  it("names new bays after the free numbers and keeps a legacy number", () => {
    expect(nextBayNames(defaultBays(), "zone-plovykla", 3)).toEqual(["Boksas 3", "Boksas 4", "Boksas 5"]);
    expect(legacyNumber(defaultBays().find((bay) => bay.id === "bay-3") as Bay)).toBe(3);
  });

  it("reorders and renumbers siblings", () => {
    const list = defaultZones();
    const changed = reorder(list, "zone-klijavimas", -1);
    expect(changed.map((zone) => [zone.id, zone.order])).toEqual([["zone-klijavimas", 2], ["zone-detailingas", 3]]);
    expect(reorder(list, "zone-plovykla", -1)).toEqual([]);
  });
});

describe("zone stats", () => {
  it("counts bookings, hours and handed-over revenue per zone in the period", async () => {
    const { zoneStats } = await import("./zones");
    const at = (h: number) => new Date(2026, 11, 14, h).toISOString();
    const jobs = [
      { bay: 1, status: "done", start: at(9), end: at(11), price: 10000, discount: 1000 },
      { bay: 0, bayId: "bay-plovykla-1", status: "scheduled", start: at(10), end: at(11), price: 5000, discount: 0 },
      { bay: 2, status: "done", start: new Date(2026, 10, 1).toISOString(), end: new Date(2026, 10, 1, 2).toISOString(), price: 999, discount: 0 },
    ] as never[];
    const stats = zoneStats(defaultZones(), defaultBays(), jobs, new Date(2026, 11, 1), new Date(2027, 0, 1));
    expect(stats.map((s) => [s.name, s.bookings, s.completed, s.hours, s.revenue])).toEqual([
      ["Plovykla", 1, 0, 1, 0],
      ["Detailingas", 1, 1, 2, 9000],
      ["Klijavimas", 0, 0, 0, 0],
    ]);
  });
});
