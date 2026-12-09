/**
 * Local persistence. The studio is local-first: state lives in the browser and
 * survives a reload, exactly as the iOS build persists to Application Support.
 * Local storage is the source of truth; the optional studio sync (sync.ts) mirrors it.
 */

const PREFIX = "umw.";

export const loadValue = <T>(key: string): T | null => {
  try {
    const raw = localStorage.getItem(PREFIX + key);
    if (raw === null) return null;
    return JSON.parse(raw) as T;
  } catch (error) {
    // A corrupted entry must never take the app down — it falls back to seed.
    console.warn(`[storage] could not read "${key}"`, error);
    return null;
  }
};

export const saveValue = <T>(key: string, value: T): void => {
  try {
    localStorage.setItem(PREFIX + key, JSON.stringify(value));
  } catch (error) {
    console.warn(`[storage] could not write "${key}"`, error);
  }
};

export const removeValue = (key: string): void => {
  try {
    localStorage.removeItem(PREFIX + key);
  } catch (error) {
    console.warn(`[storage] could not remove "${key}"`, error);
  }
};

/**
 * Password verification without ever storing the password.
 *
 * Mirrors the iOS PBKDF2 credential store using SubtleCrypto: a per-account
 * random salt plus 150k rounds of PBKDF2-SHA256. A password can never be read
 * back, only verified — a manager issues a starting password and never learns
 * the one the person ends up using.
 */
const ROUNDS = 150_000;

const toHex = (buffer: ArrayBuffer): string =>
  Array.from(new Uint8Array(buffer))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");

const fromHex = (hex: string): Uint8Array =>
  new Uint8Array((hex.match(/.{1,2}/g) ?? []).map((byte) => parseInt(byte, 16)));

const fromBase64 = (text: string): Uint8Array => Uint8Array.from(atob(text), (char) => char.charCodeAt(0));
const toBase64 = (bytes: Uint8Array): string => btoa(String.fromCharCode(...bytes));

/**
 * PBKDF2-HMAC-SHA256 over the NFC-normalised password — byte-for-byte the
 * same derivation as the iOS and Android apps, so a password set on one device
 * signs in on every other synced device.
 */
const derive = async (password: string, salt: Uint8Array, iterations = ROUNDS): Promise<Uint8Array> => {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(password.normalize("NFC")),
    "PBKDF2",
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt: salt as BufferSource, iterations, hash: "SHA-256" },
    key,
    256,
  );
  return new Uint8Array(bits);
};

interface StoredCredential {
  /** Hex (legacy) or base64 salt. */
  salt: string;
  /** Hex (legacy) or base64 derived key. */
  hash: string;
  /** True while the person still uses a password a manager issued for them. */
  isTemporary: boolean;
  iterations?: number;
  encoding?: "hex" | "base64";
  updatedAt?: string;
}

/** The cross-platform credential record that travels through sync. */
export interface CredentialWire {
  email: string;
  algorithm: "pbkdf2-sha256";
  iterations: number;
  salt: string;
  hash: string;
  mustChangePassword: boolean;
  updatedAt: string;
}

type CredentialMap = Record<string, StoredCredential>;

const CREDENTIALS_KEY = "credentials";

const normalise = (email: string): string => email.trim().toLowerCase();

const bytesOf = (record: StoredCredential, field: "salt" | "hash"): Uint8Array =>
  record.encoding === "base64" ? fromBase64(record[field]) : fromHex(record[field]);

const constantTimeEquals = (a: Uint8Array, b: Uint8Array): boolean => {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
};

const listeners = new Set<() => void>();
const changed = () => listeners.forEach((listener) => listener());

export const credentials = {
  /** Notified whenever credentials change (locally or from sync). */
  subscribe(listener: () => void): () => void {
    listeners.add(listener);
    return () => listeners.delete(listener);
  },

  isEmpty(): boolean {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY);
    return map === null || Object.keys(map).length === 0;
  },

  async set(email: string, password: string, isTemporary = false): Promise<void> {
    const salt = crypto.getRandomValues(new Uint8Array(16));
    const hash = await derive(password, salt);
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    map[normalise(email)] = {
      salt: toBase64(salt),
      hash: toBase64(hash),
      isTemporary,
      iterations: ROUNDS,
      encoding: "base64",
      updatedAt: new Date().toISOString(),
    };
    saveValue(CREDENTIALS_KEY, map);
    changed();
  },

  /**
   * Verifies a password. Returns false both when the password is wrong and when
   * the address does not exist — a sign-in form must not double as a staff
   * directory.
   */
  async verify(email: string, password: string): Promise<boolean> {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    const record = map[normalise(email)];
    if (!record) return false;
    const hash = await derive(password, bytesOf(record, "salt"), record.iterations ?? ROUNDS);
    return constantTimeEquals(hash, bytesOf(record, "hash"));
  },

  isTemporary(email: string): boolean {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    return map[normalise(email)]?.isTemporary ?? false;
  },

  /** Forgets every password on this device (joining another studio). */
  clear(): void {
    saveValue(CREDENTIALS_KEY, {});
    changed();
  },

  remove(email: string): void {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    delete map[normalise(email)];
    saveValue(CREDENTIALS_KEY, map);
    changed();
  },

  has(email: string): boolean {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    return map[normalise(email)] !== undefined;
  },

  /** Every credential in the shared wire format, keyed by e-mail. */
  exportWire(): Record<string, CredentialWire> {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    const out: Record<string, CredentialWire> = {};
    for (const [email, record] of Object.entries(map)) {
      out[email] = {
        email,
        algorithm: "pbkdf2-sha256",
        iterations: record.iterations ?? ROUNDS,
        salt: toBase64(bytesOf(record, "salt")),
        hash: toBase64(bytesOf(record, "hash")),
        mustChangePassword: record.isTemporary,
        updatedAt: record.updatedAt ?? "1970-01-01T00:00:00.000Z",
      };
    }
    return out;
  },

  /** Applies credentials that arrived from another device. */
  importWire(changes: Array<{ id: string; data: CredentialWire | null }>): void {
    const map = loadValue<CredentialMap>(CREDENTIALS_KEY) ?? {};
    for (const change of changes) {
      const email = normalise(change.id);
      if (!change.data) {
        delete map[email];
        continue;
      }
      if (change.data.algorithm !== "pbkdf2-sha256") continue;
      map[email] = {
        salt: change.data.salt,
        hash: change.data.hash,
        isTemporary: change.data.mustChangePassword,
        iterations: change.data.iterations,
        encoding: "base64",
        updatedAt: change.data.updatedAt,
      };
    }
    saveValue(CREDENTIALS_KEY, map);
    changed();
  },
};
