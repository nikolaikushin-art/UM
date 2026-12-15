import { describe, expect, it } from "vitest";
import {
  activeZones, bayNameError, bookableBays, checkDeleteBay, checkDeleteZone, defaultBays, defaultZones, jobBayID,
  legacyNumber, missingStructure, nextBayNames, placeLabel, reorder, serviceZoneID, servicesInZone, workshopBoard, zoneBays, zoneDay, zoneNameError, type Bay,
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

describe("workshop board", () => {
  const job = (bayId: string | null, bay: number, status: string, start = "2026-12-14T08:00:00.000Z", vehicle = "BMW X5") =>
    ({ bay, bayId, status, start, vehicle }) as unknown as Parameters<typeof workshopBoard>[2][number] & { vehicle: string };

  it("shows every active zone and bay, in order, empty by default", () => {
    const board = workshopBoard(defaultZones(), defaultBays(), []);
    expect(board.map((row) => row.zone.name)).toEqual(["Plovykla", "Detailingas", "Klijavimas"]);
    expect(board.map((row) => row.bays.length)).toEqual([2, 3, 2]);
    expect(board.every((row) => row.occupied === 0 && row.bays.every((b) => b.job === null))).toBe(true);
  });

  it("puts cars in their bays; legacy jobs go to bay-N; booked and handed-over cars do not occupy", () => {
    const jobs = [
      job("bay-plovykla-1", 1, "checkedIn", undefined, "Audi A6"),
      job(null, 2, "inProgress", undefined, "Tesla 3"),
      job("bay-klijavimas-2", 2, "scheduled"),
      job("bay-klijavimas-1", 1, "done"),
    ];
    const board = workshopBoard(defaultZones(), defaultBays(), jobs);
    expect(board[0].bays[0].job?.vehicle).toBe("Audi A6");
    expect(board[1].bays[1].job?.vehicle).toBe("Tesla 3");
    expect(board[2].occupied).toBe(0);
    expect(board.map((row) => row.occupied)).toEqual([1, 1, 0]);
  });

  it("shows work in progress first and counts the other cars in the bay", () => {
    const jobs = [job("bay-1", 1, "ready", "2026-12-14T07:00:00.000Z", "Old"), job("bay-1", 1, "inProgress", "2026-12-14T09:00:00.000Z", "Now")];
    const bay = workshopBoard(defaultZones(), defaultBays(), jobs)[1].bays[0];
    expect(bay.job?.vehicle).toBe("Now");
    expect(bay.more).toBe(1);
  });

  it("adapts to new zones and bays and hides inactive or archived ones", () => {
    const zones = [...defaultZones(), { id: "z4", name: "Poliravimas", order: 4, active: true, createdAt: "" }, { id: "z5", name: "Senas", order: 5, active: true, archived: true, createdAt: "" }];
    const bays = [
      ...defaultBays(),
      ...Array.from({ length: 6 }, (_, i) => ({ id: `p${i}`, zoneId: "z4", name: `Boksas ${i + 1}`, order: i + 1, active: true, createdAt: "" })),
      { id: "off", zoneId: "z4", name: "Off", order: 9, active: false, createdAt: "" },
    ];
    const board = workshopBoard(zones, bays, [job("p5", 0, "pending")]);
    expect(board.map((row) => row.zone.name)).toEqual(["Plovykla", "Detailingas", "Klijavimas", "Poliravimas"]);
    expect(board[3].bays.length).toBe(6);
    expect(board[3].bays[5].job).not.toBeNull();
  });
});

describe("zone day", () => {
  it("counts the zone's day and lists who is still coming", () => {
    const day = new Date(2026, 11, 15, 12);
    const at = (h: number) => new Date(2026, 11, 15, h).toISOString();
    const j = (bayId: string, status: string, h: number, price = 10000, discount = 0) => ({ bay: 0, bayId, status, start: at(h), price, discount }) as never;
    const jobs = [
      j("bay-klijavimas-1", "inProgress", 8, 50000, 5000),
      j("bay-klijavimas-2", "scheduled", 15),
      j("bay-klijavimas-1", "scheduled", 13),
      j("bay-klijavimas-2", "done", 7),
      j("bay-plovykla-1", "scheduled", 9),
      { bay: 0, bayId: "bay-klijavimas-1", status: "scheduled", start: new Date(2026, 11, 16, 9).toISOString(), price: 1, discount: 0 } as never,
    ];
    const result = zoneDay("zone-klijavimas", defaultBays(), jobs, day);
    expect(result.cars).toBe(4);
    expect(result.done).toBe(1);
    expect(result.revenue).toBe(45000 + 10000 + 10000 + 10000);
    expect(result.queue.map((x: { start: string }) => new Date(x.start).getHours())).toEqual([13, 15]);
  });

  it("links each service to a physical zone: set in the price list, else inferred from the name", () => {
    const zones = defaultZones();
    const svc = (name: string, zoneId?: string | null) => ({ name, zoneId });
    expect(serviceZoneID(svc("Išorės plovimas"), zones)).toBe("zone-plovykla");
    expect(serviceZoneID(svc("PPF apsauginė plėvelė"), zones)).toBe("zone-klijavimas");
    expect(serviceZoneID(svc("Keraminė danga"), zones)).toBe("zone-detailingas");
    // A zone chosen in the price list wins over the name.
    expect(serviceZoneID(svc("Išorės plovimas", "zone-detailingas"), zones)).toBe("zone-detailingas");
    // A removed zone falls back to the name.
    expect(serviceZoneID(svc("Keraminė danga", "zone-gone"), zones)).toBe("zone-detailingas");
    const list = [svc("Plovimas"), svc("Poliravimas"), svc("Spalvos keitimas plėvele")];
    expect(servicesInZone(list, "zone-plovykla", zones).map((entry) => entry.name)).toEqual(["Plovimas"]);
    expect(servicesInZone(list, "zone-klijavimas", zones).map((entry) => entry.name)).toEqual(["Spalvos keitimas plėvele"]);
    // Without the Detailingas zone, its services are offered in every zone.
    const noDetailing = zones.filter((zone) => zone.id !== "zone-detailingas");
    expect(servicesInZone(list, "zone-plovykla", noDetailing).map((entry) => entry.name)).toEqual(["Plovimas", "Poliravimas"]);
  });
});
