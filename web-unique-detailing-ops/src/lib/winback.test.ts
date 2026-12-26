import { describe, expect, it } from "vitest";

import type { Job, Lead, ServiceItem } from "./domain";
import { monthsBetween, winBack, winBackLead, winBackText } from "./winback";

const now = new Date(2026, 11, 20, 12, 0);
const at = (y: number, m: number, d: number) => new Date(y, m, d, 14, 0).toISOString();

let counter = 0;
const job = (phone: string, completed: string, service = "Plovimas", extra: Partial<Job> = {}): Job =>
  ({
    id: `j${++counter}`,
    customerName: "Jonas Petraitis",
    customerPhone: phone,
    vehicle: "BMW X5",
    service,
    status: "done",
    start: completed,
    end: completed,
    completedAt: completed,
    price: 10000,
    discount: 0,
    clientID: null,
    ...extra,
  }) as unknown as Job;

const services = [
  { name: "Keramika", repeatMonths: 12 },
  { name: "Plovimas", repeatMonths: null },
] as unknown as ServiceItem[];

const lead = (phone: string, createdAt: string, extra: Partial<Lead> = {}): Lead =>
  ({ id: "l", fullName: "", phone, vehicleModel: "", serviceName: "", source: "repeatVisit", callbackAt: null, note: "", createdAt, isConverted: true, convertedJobID: null, ...extra }) as Lead;

describe("win-back", () => {
  it("lists a repeat service that falls due within 30 days", () => {
    const rows = winBack([job("+37060000001", at(2026, 0, 5), "Keramika")], services, [], [], now);
    expect(rows).toHaveLength(1);
    expect(rows[0].kind).toBe("repeat");
    expect(rows[0].service).toBe("Keramika");
    expect(rows[0].due?.getMonth()).toBe(0);
  });

  it("skips repeats too far ahead or more than 90 days overdue", () => {
    const ahead = winBack([job("+37060000001", at(2026, 2, 1), "Keramika")], services, [], [], now);
    const stale = winBack([job("+37060000001", at(2025, 7, 1), "Keramika")], services, [], [], now);
    expect(ahead).toHaveLength(0);
    // Stale repeat, but 16 months quiet → still invited, as "quiet".
    expect(stale.map((row) => row.kind)).toEqual(["quiet"]);
  });

  it("lists quiet clients (6–24 months) and leaves recent and long-gone ones out", () => {
    const rows = winBack(
      [job("+37060000002", at(2026, 3, 1)), job("+37060000003", at(2026, 10, 1)), job("+37060000004", at(2023, 0, 1))],
      services,
      [],
      [],
      now,
    );
    expect(rows.map((row) => row.phone)).toEqual(["+37060000002"]);
    expect(rows[0].months).toBe(8);
  });

  it("drops clients with something booked, an open lead or a recent invite", () => {
    const jobs = [
      job("+37060000005", at(2026, 3, 1)),
      job("+37060000005", at(2026, 11, 28), "Plovimas", { status: "scheduled" }),
      job("+37060000006", at(2026, 3, 1)),
      job("+37060000007", at(2026, 3, 1)),
      job("+37060000008", at(2026, 3, 1)),
    ];
    const leads = [
      lead("860000006", at(2026, 5, 1), { isConverted: false, source: "phone" as Lead["source"] }),
      lead("+370 600 00007", at(2026, 11, 1)),
      lead("+37060000008", at(2026, 8, 1)),
    ];
    const rows = winBack(jobs, services, leads, [], now);
    expect(rows.map((row) => row.phone)).toEqual(["+37060000008"]);
  });

  it("puts repeats first, then quiet clients by how much they spent", () => {
    const rows = winBack(
      [
        job("+37060000010", at(2026, 3, 1), "Plovimas", { price: 5000 }),
        job("+37060000011", at(2026, 3, 1), "Plovimas", { price: 90000 }),
        job("+37060000012", at(2026, 0, 2), "Keramika"),
      ],
      services,
      [],
      [],
      now,
    );
    expect(rows.map((row) => row.phone)).toEqual(["+37060000012", "+37060000011", "+37060000010"]);
    expect(rows[1].spent).toBe(90000);
  });

  it("writes the invitation with the first name only and the booking link", () => {
    const [row] = winBack([job("+37060000001", at(2026, 0, 5), "Keramika")], services, [], [], now);
    const text = winBackText(row, "Unique Motorworks", "https://umw.lt/book");
    expect(text).toContain("Jonas");
    expect(text).not.toContain("Petraitis");
    expect(text).toContain("https://umw.lt/book");
    expect(text).toContain("Keramika");
  });

  it("records the invite as a repeat-visit lead with a call-back in 3 days", () => {
    const [row] = winBack([job("+37060000001", at(2026, 0, 5), "Keramika")], services, [], [], now);
    const invite = winBackLead(row, "WhatsApp", now);
    expect(invite.source).toBe("repeatVisit");
    expect(new Date(invite.callbackAt!).getDate()).toBe(23);
    expect(winBack([job("+37060000001", at(2026, 0, 5), "Keramika")], services, [invite], [], now)).toHaveLength(0);
  });

  it("counts whole months", () => {
    expect(monthsBetween(new Date(2026, 0, 31), new Date(2026, 1, 28))).toBe(0);
    expect(monthsBetween(new Date(2026, 0, 15), new Date(2026, 6, 15))).toBe(6);
  });
});

describe("erased clients", () => {
  it("are recognised only by the erase label with no phone", async () => {
    const { isErasedClient } = await import("./domain");
    const base = { id: "c", email: "", note: "", createdAt: "" };
    expect(isErasedClient({ ...base, fullName: "Pašalintas klientas", phone: "" })).toBe(true);
    expect(isErasedClient({ ...base, fullName: "Удалённый клиент", phone: " " })).toBe(true);
    expect(isErasedClient({ ...base, fullName: "Pašalintas klientas", phone: "+37060000000" })).toBe(false);
    expect(isErasedClient({ ...base, fullName: "Band", phone: "" })).toBe(false);
  });
});
