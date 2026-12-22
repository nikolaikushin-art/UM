/**
 * Studio sync — keeps every device of the studio (iPhone, iPad, Android,
 * browser, desktop) on the same data.
 *
 * Transport: the studio sync API (Neon Function `backend/sync`, PostgREST-style
 * `/rest/v1/sync_records` over one Postgres table). Every record
 * of every shared collection is a JSON document addressed by
 * (collection, id). Access needs the studio's secret sync key, sent as the
 * `x-studio-key` header; row-level security hides every other studio.
 *
 * Algorithm (identical on iOS, Android and here):
 *  - each device remembers a fingerprint of every record as it last agreed
 *    with the server, plus the highest server revision it has seen;
 *  - push: records whose fingerprint changed are upserted, records that
 *    disappeared locally are sent as tombstones (device clock = last write wins);
 *  - pull: everything with a revision above the cursor is applied locally and
 *    re-fingerprinted, so nothing echoes back;
 *  - the very first sync of a device pulls before it pushes, so a new device
 *    never overwrites the studio's data with its empty defaults.
 *
 * The wire format is this app's own JSON shape: ISO-8601 dates, lower-case
 * UUIDs, money in integer cents, photos/signatures as data URLs.
 */

export interface SyncConfig {
  /** Sync API base URL, e.g. https://<branch>-sync.compute.<cell>.aws.neon.tech */
  url: string;
  /** Public app key (sent as `apikey`; the server checks it). */
  anonKey: string;
  /** Studio secret (≥ 32 chars). Whoever has it can read the studio's data. */
  studioKey: string;
}

export interface SyncChange {
  id: string;
  /** Wire JSON, or null for a deletion. */
  data: Record<string, unknown> | null;
}

/** One synced collection: how to list local records and apply remote ones. */
export interface SyncAdapter {
  collection: string;
  /** Current local records as wire JSON, keyed by record id. */
  list(): Promise<Record<string, Record<string, unknown>>> | Record<string, Record<string, unknown>>;
  /** Applies a batch of remote changes. */
  apply(changes: SyncChange[]): Promise<void> | void;
}

export type SyncPhase = "off" | "idle" | "syncing" | "error" | "offline";

export interface SyncStatus {
  phase: SyncPhase;
  lastSyncAt: string | null;
  lastError: string | null;
  pending: number;
  /** The server wants this person to sign in again (strict mode, session ran out). */
  needsSignIn?: boolean;
}

interface SyncState {
  cursor: number;
  initialised: boolean;
  fingerprints: Record<string, string>;
}

interface RemoteRow {
  collection: string;
  id: string;
  data: Record<string, unknown> | null;
  deleted: boolean;
  client_ts: number;
  rev: number;
}

const CONFIG_KEY = "umw.sync.config";
const STATE_KEY = "umw.sync.state";
const DEVICE_KEY = "umw.sync.device";
const TABLE = "sync_records";
/** Re-read a few revisions behind the cursor: catches out-of-order commits. */
const OVERLAP = 200;
const PAGE = 500;
const PUSH_BATCH_BYTES = 900_000;

/* -------------------------------------------------------------------------- */
/* Configuration & pairing code                                               */
/* -------------------------------------------------------------------------- */

const env = import.meta.env as Record<string, string | undefined>;

/** Sync API baked into the build (optional): VITE_SYNC_URL / VITE_SYNC_APP_KEY. */
export const builtInBackend = {
  url: (env.VITE_SYNC_URL ?? env.VITE_SUPABASE_URL ?? "").trim(),
  anonKey: (env.VITE_SYNC_APP_KEY ?? env.VITE_SUPABASE_ANON_KEY ?? "").trim(),
};

export const loadSyncConfig = (): SyncConfig | null => {
  try {
    const raw = localStorage.getItem(CONFIG_KEY);
    if (!raw) return null;
    const value = JSON.parse(raw) as SyncConfig;
    return isValidConfig(value) ? value : null;
  } catch {
    return null;
  }
};

export const saveSyncConfig = (config: SyncConfig | null): void => {
  try {
    if (config) localStorage.setItem(CONFIG_KEY, JSON.stringify(config));
    else localStorage.removeItem(CONFIG_KEY);
    localStorage.removeItem(STATE_KEY);
  } catch {
    /* storage unavailable: sync simply stays off */
  }
};

/* --------------------------------------------------------- user session */

/**
 * The signed-in person's server token (POST /auth/session). It lets the server
 * apply that person's role to what this device may read and write. Without it
 * (offline sign-in, older server) sync works as before.
 */
const USER_SESSION_KEY = "umw.sync.user";

interface UserSession {
  token: string;
  staffId: string;
  expiresAt: string;
}

export const loadUserSession = (): UserSession | null => {
  try {
    const raw = localStorage.getItem(USER_SESSION_KEY);
    const value = raw ? (JSON.parse(raw) as UserSession) : null;
    return value && typeof value.token === "string" && Date.parse(value.expiresAt) > Date.now() ? value : null;
  } catch {
    return null;
  }
};

export const clearUserSession = (): void => {
  try {
    localStorage.removeItem(USER_SESSION_KEY);
  } catch {
    /* nothing stored */
  }
};

/** Signs the person in on the server; true when a token was stored. Never throws. */
export const requestUserSession = async (email: string, password: string, onPersonChanged?: () => void): Promise<boolean> => {
  const config = loadSyncConfig();
  if (!config || typeof fetch !== "function") return false;
  try {
    const response = await fetch(`${config.url.trim().replace(/\/+$/, "")}/auth/session`, {
      method: "POST",
      headers: { apikey: config.anonKey.trim(), "x-studio-key": config.studioKey.trim(), "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    if (!response.ok) return false;
    const body = (await response.json()) as Partial<UserSession>;
    if (typeof body.token !== "string" || typeof body.staffId !== "string" || typeof body.expiresAt !== "string") return false;
    const previous = loadUserSession();
    localStorage.setItem(USER_SESSION_KEY, JSON.stringify({ token: body.token, staffId: body.staffId, expiresAt: body.expiresAt }));
    // Another person on this device (a shared zone iPad): re-read everything
    // with their rights, so nothing the previous role could not see is missing.
    if (previous && previous.staffId !== body.staffId) onPersonChanged?.();
    return true;
  } catch {
    return false;
  }
};

/** Renews the token when fewer than 10 days are left, so regular users never sign in again. Never throws. */
export const renewUserSession = async (config: SyncConfig): Promise<void> => {
  const session = loadUserSession();
  if (!session || Date.parse(session.expiresAt) - Date.now() > 10 * 86_400_000 || typeof fetch !== "function") return;
  try {
    const response = await fetch(`${config.url.trim().replace(/\/+$/, "")}/auth/refresh`, {
      method: "POST",
      headers: { apikey: config.anonKey.trim(), "x-studio-key": config.studioKey.trim(), "x-user-token": session.token },
    });
    if (!response.ok) return;
    const body = (await response.json()) as Partial<UserSession>;
    if (typeof body.token !== "string" || typeof body.staffId !== "string" || typeof body.expiresAt !== "string") return;
    localStorage.setItem(USER_SESSION_KEY, JSON.stringify({ token: body.token, staffId: body.staffId, expiresAt: body.expiresAt }));
  } catch {
    /* next round */
  }
};

/** Headers that identify the signed-in person to the server, if known. */
export const userHeaders = (): Record<string, string> => {
  const session = loadUserSession();
  return session ? { "x-user-token": session.token } : {};
};

export const isValidConfig = (config: Partial<SyncConfig> | null | undefined): config is SyncConfig =>
  !!config &&
  typeof config.url === "string" &&
  /^https?:\/\/.+/.test(config.url.trim()) &&
  typeof config.anonKey === "string" &&
  config.anonKey.trim().length > 20 &&
  typeof config.studioKey === "string" &&
  config.studioKey.trim().length >= 32;

/** 40 random characters from a URL-safe alphabet (~238 bits). */
export const generateStudioKey = (): string => {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(40));
  return Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join("");
};

const base64UrlEncode = (text: string): string =>
  btoa(String.fromCharCode(...new TextEncoder().encode(text)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

const base64UrlDecode = (text: string): string => {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((text.length + 3) % 4);
  const binary = atob(padded);
  return new TextDecoder().decode(Uint8Array.from(binary, (char) => char.charCodeAt(0)));
};

/** "UMW1.<base64url json>" — one line a manager sends to a new device. */
export const encodePairingCode = (config: SyncConfig): string =>
  `UMW1.${base64UrlEncode(JSON.stringify({ u: config.url.trim(), k: config.anonKey.trim(), s: config.studioKey.trim() }))}`;

export const decodePairingCode = (code: string): SyncConfig | null => {
  // Tolerates text around the code ("Susieti įrenginį: UMW1.…" from a message).
  const compact = code.replace(/\s+/g, "");
  const at = compact.indexOf("UMW1.");
  if (at < 0) return null;
  const trimmed = compact.slice(at);
  try {
    const json = JSON.parse(base64UrlDecode(trimmed.slice(5))) as { u?: string; k?: string; s?: string };
    const config = { url: json.u ?? "", anonKey: json.k ?? "", studioKey: json.s ?? "" };
    return isValidConfig(config) ? config : null;
  } catch {
    return null;
  }
};

export const deviceID = (): string => {
  try {
    let id = localStorage.getItem(DEVICE_KEY);
    if (!id) {
      id = crypto.randomUUID();
      localStorage.setItem(DEVICE_KEY, id);
    }
    return id;
  } catch {
    return "web";
  }
};

/* -------------------------------------------------------------------------- */
/* Fingerprints                                                               */
/* -------------------------------------------------------------------------- */

/** JSON with sorted keys, so equal records always print the same. */
export const stableStringify = (value: unknown): string => {
  if (value === null || typeof value !== "object") return JSON.stringify(value ?? null);
  if (Array.isArray(value)) return `[${value.map(stableStringify).join(",")}]`;
  const record = value as Record<string, unknown>;
  return `{${Object.keys(record)
    .filter((key) => record[key] !== undefined)
    .sort()
    .map((key) => `${JSON.stringify(key)}:${stableStringify(record[key])}`)
    .join(",")}}`;
};

/** cyrb53 — fast 53-bit string hash; only ever compared on this device. */
export const fingerprint = (value: unknown): string => {
  const text = stableStringify(value);
  let h1 = 0xdeadbeef;
  let h2 = 0x41c6ce57;
  for (let i = 0; i < text.length; i++) {
    const ch = text.charCodeAt(i);
    h1 = Math.imul(h1 ^ ch, 2654435761);
    h2 = Math.imul(h2 ^ ch, 1597334677);
  }
  h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
  h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
  return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(36);
};

const sha256Hex = async (text: string): Promise<string> => {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
};

/* -------------------------------------------------------------------------- */
/* Engine                                                                     */
/* -------------------------------------------------------------------------- */

export class SyncEngine {
  private adapters: SyncAdapter[] = [];
  private state: SyncState = { cursor: 0, initialised: false, fingerprints: {} };
  private running = false;
  private again = false;
  private timer: number | null = null;
  private pushTimer: number | null = null;
  private studioHash = "";
  private listeners = new Set<(status: SyncStatus) => void>();
  status: SyncStatus = { phase: "off", lastSyncAt: null, lastError: null, pending: 0 };

  constructor(private readonly getConfig: () => SyncConfig | null = loadSyncConfig) {}

  register(adapters: SyncAdapter[]): void {
    this.adapters = adapters;
  }

  subscribe(listener: (status: SyncStatus) => void): () => void {
    this.listeners.add(listener);
    listener(this.status);
    return () => this.listeners.delete(listener);
  }

  private setStatus(patch: Partial<SyncStatus>): void {
    this.status = { ...this.status, ...patch };
    this.listeners.forEach((listener) => listener(this.status));
  }

  /** Starts the background loop: pull every few seconds, push soon after edits. */
  start(intervalMs = 5000): void {
    this.stop();
    this.loadState();
    if (!this.getConfig()) {
      this.setStatus({ phase: "off" });
      return;
    }
    this.setStatus({ phase: "idle" });
    void this.sync();
    this.timer = window.setInterval(() => {
      if (document.visibilityState === "visible") void this.sync();
    }, intervalMs);
  }

  stop(): void {
    if (this.timer !== null) window.clearInterval(this.timer);
    if (this.pushTimer !== null) window.clearTimeout(this.pushTimer);
    this.timer = null;
    this.pushTimer = null;
  }

  /** Called after any local edit: syncs shortly, coalescing bursts of edits. */
  schedulePush(delayMs = 700): void {
    if (!this.getConfig()) return;
    if (this.pushTimer !== null) window.clearTimeout(this.pushTimer);
    this.pushTimer = window.setTimeout(() => {
      this.pushTimer = null;
      void this.sync();
    }, delayMs);
  }

  /** Pulls everything again from the start (another person signed in on this device). */
  repull(): void {
    this.state = { ...this.state, cursor: 0 };
    this.saveState();
    void this.sync();
  }

  /** Forgets everything this device knew about the server (e.g. new studio). */
  reset(): void {
    this.state = { cursor: 0, initialised: false, fingerprints: {} };
    this.saveState();
  }

  private loadState(): void {
    try {
      const raw = localStorage.getItem(STATE_KEY);
      this.state = raw ? (JSON.parse(raw) as SyncState) : { cursor: 0, initialised: false, fingerprints: {} };
    } catch {
      this.state = { cursor: 0, initialised: false, fingerprints: {} };
    }
  }

  private saveState(): void {
    try {
      localStorage.setItem(STATE_KEY, JSON.stringify(this.state));
    } catch {
      /* quota: the next run re-derives what it needs */
    }
  }

  /** One full round. Safe to call any time; concurrent calls are merged. */
  async sync(): Promise<void> {
    const config = this.getConfig();
    if (!config) {
      this.setStatus({ phase: "off" });
      return;
    }
    if (this.running) {
      this.again = true;
      return;
    }
    this.running = true;
    this.setStatus({ phase: "syncing" });
    try {
      await renewUserSession(config);
      this.studioHash = await sha256Hex(config.studioKey.trim());
      if (!this.state.initialised) {
        // A new device adopts the studio first, then contributes what it has.
        await this.pull(config);
        this.state.initialised = true;
        this.saveState();
        await this.push(config);
      } else {
        await this.push(config);
        await this.pull(config);
      }
      this.setStatus({ phase: "idle", lastSyncAt: new Date().toISOString(), lastError: null, needsSignIn: false });
    } catch (error) {
      const offline = typeof navigator !== "undefined" && navigator.onLine === false;
      const message = error instanceof Error ? error.message : String(error);
      this.setStatus({
        phase: offline ? "offline" : "error",
        lastError: message,
        needsSignIn: / 401: .*sign in again/.test(message),
      });
    } finally {
      this.running = false;
      if (this.again) {
        this.again = false;
        void this.sync();
      }
    }
  }

  private headers(config: SyncConfig): Record<string, string> {
    return {
      apikey: config.anonKey.trim(),
      Authorization: `Bearer ${config.anonKey.trim()}`,
      "x-studio-key": config.studioKey.trim(),
      "Content-Type": "application/json",
      ...userHeaders(),
    };
  }

  /** A response saying the person's token is no longer valid (left, deactivated, expired). */
  private noteSession(response: Response): void {
    if (response.headers.get("x-user-session") === "invalid") clearUserSession();
  }

  private endpoint(config: SyncConfig): string {
    return `${config.url.trim().replace(/\/+$/, "")}/rest/v1/${TABLE}`;
  }

  private async push(config: SyncConfig): Promise<void> {
    const rows: Array<Record<string, unknown>> = [];
    const accepted: Array<() => void> = [];
    const now = Date.now();
    const device = deviceID();

    for (const adapter of this.adapters) {
      const records = await adapter.list();
      const prefix = `${adapter.collection}/`;
      for (const [id, data] of Object.entries(records)) {
        const key = prefix + id;
        const print = fingerprint(data);
        if (this.state.fingerprints[key] === print) continue;
        rows.push({ studio: this.studioHash, collection: adapter.collection, id, data, deleted: false, client_ts: now, device });
        accepted.push(() => {
          this.state.fingerprints[key] = print;
        });
      }
      for (const key of Object.keys(this.state.fingerprints)) {
        if (!key.startsWith(prefix)) continue;
        const id = key.slice(prefix.length);
        if (id in records) continue;
        rows.push({ studio: this.studioHash, collection: adapter.collection, id, data: null, deleted: true, client_ts: now, device });
        accepted.push(() => {
          delete this.state.fingerprints[key];
        });
      }
    }

    this.setStatus({ pending: rows.length });
    if (!rows.length) return;

    // Batches under ~1 MB (photos travel inside their order).
    let batch: Array<Record<string, unknown>> = [];
    let batchDone: Array<() => void> = [];
    let size = 0;
    const flush = async () => {
      if (!batch.length) return;
      const response = await fetch(`${this.endpoint(config)}?on_conflict=studio,collection,id`, {
        method: "POST",
        headers: { ...this.headers(config), Prefer: "resolution=merge-duplicates,return=minimal" },
        body: JSON.stringify(batch),
      });
      this.noteSession(response);
      if (!response.ok) throw new Error(`Sync push ${response.status}: ${(await response.text()).slice(0, 200)}`);
      batchDone.forEach((done) => done());
      this.saveState();
      batch = [];
      batchDone = [];
      size = 0;
    };
    for (let i = 0; i < rows.length; i++) {
      const length = JSON.stringify(rows[i]).length;
      if (batch.length && size + length > PUSH_BATCH_BYTES) await flush();
      batch.push(rows[i]);
      batchDone.push(accepted[i]);
      size += length;
    }
    await flush();
    this.setStatus({ pending: 0 });
  }

  private async pull(config: SyncConfig): Promise<void> {
    let from = Math.max(0, this.state.cursor - OVERLAP);
    const byCollection = new Map(this.adapters.map((adapter) => [adapter.collection, adapter]));
    for (;;) {
      const query =
        `${this.endpoint(config)}?select=collection,id,data,deleted,client_ts,rev` +
        `&studio=eq.${this.studioHash}&rev=gt.${from}&order=rev.asc&limit=${PAGE}`;
      const response = await fetch(query, { headers: this.headers(config) });
      this.noteSession(response);
      if (!response.ok) throw new Error(`Sync pull ${response.status}: ${(await response.text()).slice(0, 200)}`);
      const rows = (await response.json()) as RemoteRow[];
      if (!rows.length) break;

      const grouped = new Map<string, SyncChange[]>();
      for (const row of rows) {
        if (!byCollection.has(row.collection)) continue;
        const list = grouped.get(row.collection) ?? [];
        list.push({ id: row.id, data: row.deleted ? null : row.data });
        grouped.set(row.collection, list);
      }
      for (const [collection, changes] of grouped) {
        const adapter = byCollection.get(collection)!;
        // Skip what we already hold in exactly that state.
        const fresh = changes.filter((change) => {
          const key = `${collection}/${change.id}`;
          if (change.data === null) return true;
          return this.state.fingerprints[key] !== fingerprint(change.data);
        });
        if (!fresh.length) continue;
        await adapter.apply(fresh);
        // Re-fingerprint from the local re-encoding, so nothing echoes back.
        const local = await adapter.list();
        for (const change of fresh) {
          const key = `${collection}/${change.id}`;
          if (change.data === null || !(change.id in local)) delete this.state.fingerprints[key];
          else this.state.fingerprints[key] = fingerprint(local[change.id]);
        }
      }
      const last = rows[rows.length - 1].rev;
      this.state.cursor = Math.max(this.state.cursor, last);
      from = last;
      this.saveState();
      if (rows.length < PAGE) break;
    }
  }
}

/** Upserts/deletes remote changes into an array of records with an `id`. */
export const mergeById = <T extends { id: string }>(current: T[], changes: SyncChange[]): T[] => {
  const map = new Map(current.map((item) => [item.id, item]));
  for (const change of changes) {
    if (change.data === null) map.delete(change.id);
    else map.set(change.id, change.data as unknown as T);
  }
  return Array.from(map.values());
};

/** Plain-object view of an array keyed by `id`. */
export const keyById = <T extends { id: string }>(items: T[]): Record<string, Record<string, unknown>> => {
  const out: Record<string, Record<string, unknown>> = {};
  for (const item of items) out[item.id] = item as unknown as Record<string, unknown>;
  return out;
};
