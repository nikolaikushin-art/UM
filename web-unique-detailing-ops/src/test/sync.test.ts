import { beforeEach, describe, expect, it, vi } from "vitest";

// Minimal browser globals for the engine (Node test environment).
const memory = new Map<string, string>();
Object.assign(globalThis, {
  localStorage: {
    getItem: (key: string) => memory.get(key) ?? null,
    setItem: (key: string, value: string) => void memory.set(key, value),
    removeItem: (key: string) => void memory.delete(key),
  },
  window: globalThis,
  document: { visibilityState: "visible" },
});

const {
  SyncEngine,
  decodePairingCode,
  encodePairingCode,
  fingerprint,
  generateStudioKey,
  mergeById,
  stableStringify,
} = await import("@/lib/sync");

type Row = {
  studio: string;
  collection: string;
  id: string;
  data: Record<string, unknown> | null;
  deleted: boolean;
  client_ts: number;
  rev: number;
};

/** In-memory stand-in for PostgREST + supabase/schema.sql (last write wins by client_ts). */
const fakeServer = () => {
  const rows = new Map<string, Row>();
  let rev = 0;
  const fetchMock = vi.fn(async (input: string, init?: RequestInit) => {
    const url = new URL(input);
    if (init?.method === "POST") {
      const body = JSON.parse(String(init.body)) as Row[];
      for (const incoming of body) {
        const key = `${incoming.studio}/${incoming.collection}/${incoming.id}`;
        const existing = rows.get(key);
        rev += 1;
        if (existing && existing.client_ts > incoming.client_ts) {
          rows.set(key, { ...existing, rev });
        } else {
          rows.set(key, { ...incoming, data: incoming.deleted ? null : incoming.data, rev });
        }
      }
      return new Response(null, { status: 201 });
    }
    const studio = url.searchParams.get("studio")!.replace("eq.", "");
    const after = Number(url.searchParams.get("rev")!.replace("gt.", ""));
    const limit = Number(url.searchParams.get("limit") ?? 1000);
    const out = [...rows.values()]
      .filter((row) => row.studio === studio && row.rev > after)
      .sort((a, b) => a.rev - b.rev)
      .slice(0, limit);
    return new Response(JSON.stringify(out), { status: 200, headers: { "Content-Type": "application/json" } });
  });
  return { rows, fetchMock };
};

const config = {
  url: "https://example.supabase.co",
  anonKey: "anon-key-0123456789abcdefghijklmnop",
  studioKey: "S".repeat(40),
};

/** A device = its own local records + its own engine state. */
const makeDevice = (initial: Record<string, Record<string, unknown>> = {}) => {
  let services: Record<string, Record<string, unknown>> = { ...initial };
  const engine = new SyncEngine(() => config);
  engine.register([
    {
      collection: "services",
      list: () => services,
      apply: (changes) => {
        const next = { ...services };
        for (const change of changes) {
          if (change.data) next[change.id] = change.data;
          else delete next[change.id];
        }
        services = next;
      },
    },
  ]);
  return {
    engine,
    get services() {
      return services;
    },
    set(id: string, value: Record<string, unknown> | null) {
      const next = { ...services };
      if (value) next[id] = value;
      else delete next[id];
      services = next;
    },
  };
};

/** Each device keeps its own engine state; swap it in and out of storage. */
const run = async (device: ReturnType<typeof makeDevice>, slot: Map<string, string>) => {
  const keys = ["umw.sync.state", "umw.sync.device"];
  for (const key of keys) {
    const value = slot.get(key);
    if (value === undefined) memory.delete(key);
    else memory.set(key, value);
  }
  (device.engine as unknown as { loadState(): void }).loadState();
  await device.engine.sync();
  for (const key of keys) {
    const value = memory.get(key);
    if (value !== undefined) slot.set(key, value);
  }
};

describe("pairing code", () => {
  it("round-trips the configuration", () => {
    const code = encodePairingCode(config);
    expect(code.startsWith("UMW1.")).toBe(true);
    expect(decodePairingCode(`  ${code}\n`)).toEqual(config);
  });

  it("rejects junk and short studio keys", () => {
    expect(decodePairingCode("hello")).toBeNull();
    expect(decodePairingCode(encodePairingCode({ ...config, studioKey: "short" }))).toBeNull();
  });

  it("generates long random studio keys", () => {
    const a = generateStudioKey();
    const b = generateStudioKey();
    expect(a.length).toBeGreaterThanOrEqual(32);
    expect(a).not.toEqual(b);
  });
});

describe("fingerprints", () => {
  it("ignore key order", () => {
    expect(stableStringify({ b: 1, a: [1, { d: 2, c: 3 }] })).toEqual(stableStringify({ a: [1, { c: 3, d: 2 }], b: 1 }));
    expect(fingerprint({ a: 1, b: 2 })).toEqual(fingerprint({ b: 2, a: 1 }));
    expect(fingerprint({ a: 1 })).not.toEqual(fingerprint({ a: 2 }));
  });

  it("mergeById replaces, appends and deletes", () => {
    const merged = mergeById(
      [
        { id: "1", v: 1 },
        { id: "2", v: 2 },
      ],
      [
        { id: "1", data: { id: "1", v: 10 } },
        { id: "2", data: null },
        { id: "3", data: { id: "3", v: 3 } },
      ],
    );
    expect(merged).toEqual([
      { id: "1", v: 10 },
      { id: "3", v: 3 },
    ]);
  });
});

describe("two devices", () => {
  let server: ReturnType<typeof fakeServer>;
  beforeEach(() => {
    memory.clear();
    server = fakeServer();
    vi.stubGlobal("fetch", server.fetchMock);
  });

  it("propagate edits, additions and deletions both ways without duplicates", async () => {
    const seed = { s1: { id: "s1", name: "PPF", price: 0 }, s2: { id: "s2", name: "Poliravimas", price: 34000 } };
    const a = makeDevice(seed);
    const b = makeDevice(seed);
    const slotA = new Map<string, string>();
    const slotB = new Map<string, string>();

    await run(a, slotA);
    await run(b, slotB);
    expect(Object.keys(b.services).sort()).toEqual(["s1", "s2"]);

    a.set("s1", { id: "s1", name: "PPF", price: 149999 });
    await run(a, slotA);
    await run(b, slotB);
    expect(b.services.s1.price).toBe(149999);

    b.set("s3", { id: "s3", name: "Žibintų priežiūra", price: 17500 });
    b.set("s2", null);
    await run(b, slotB);
    await run(a, slotA);
    expect(a.services.s3.price).toBe(17500);
    expect(a.services.s2).toBeUndefined();
    expect(Object.keys(a.services).sort()).toEqual(Object.keys(b.services).sort());
  });

  it("a new empty device pulls first and never wipes the studio", async () => {
    const a = makeDevice({ s1: { id: "s1", name: "PPF", price: 0 } });
    const slotA = new Map<string, string>();
    await run(a, slotA);

    const fresh = makeDevice();
    await run(fresh, new Map());
    expect(fresh.services.s1).toBeDefined();
    expect([...server.rows.values()].every((row) => !row.deleted)).toBe(true);
  });
});
