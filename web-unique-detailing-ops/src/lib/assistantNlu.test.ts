import { describe, expect, it } from "vitest";
import cases from "../../../shared/assistant/cases.json";
import { findContent, understand } from "./assistantNlu";

const [y, m, d, h, min] = cases.now;
const now = new Date(y, m - 1, d, h, min);
const KEYS = ["intent", "plate", "phone", "amount", "hour", "minute", "dayOffset", "period", "method", "status", "verb", "section", "language", "theme", "question", "pronoun", "service", "staff", "customers", "item", "tone", "wake", "inMinutes"] as const;

describe("assistant understanding (shared cases)", () => {
  for (const testCase of cases.cases as Array<Record<string, unknown>>) {
    it(String(testCase.q), () => {
      const parsed = understand(String(testCase.q), cases.data, now) as unknown as Record<string, unknown>;
      const got: Record<string, unknown> = {};
      const want: Record<string, unknown> = {};
      for (const key of KEYS) if (key in testCase) { got[key] = parsed[key]; want[key] = testCase[key]; }
      if ("content" in testCase) { got.content = findContent(String(testCase.q), parsed.intent as string | null, cases.data.staff); want.content = testCase.content; }
      expect(got).toEqual(want);
    });
  }
});

describe("new client with a car in one sentence", () => {
  it("finds the name, phone, make/model and plate", async () => {
    const { understand, findPersonName, findVehicle } = await import("./assistantNlu");
    const raw = "Naujas klientas Marius Kairys +37064444444 BMW X5 ABC123";
    const parsed = understand(raw, { services: [], staff: [], customers: [], items: [] });
    expect(parsed.intent).toBe("newClient");
    expect(parsed.phone).toContain("64444444");
    expect(parsed.plate).toBe("ABC123");
    expect(findVehicle(raw)).toBe("BMW X5");
    expect(findPersonName(raw, { services: [], staff: [], customers: [], items: [] })).toBe("Marius Kairys");
  });
});
