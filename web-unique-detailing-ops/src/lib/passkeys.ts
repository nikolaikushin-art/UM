/**
 * Passkeys (WebAuthn): sign in with Face ID / Touch ID / Windows Hello instead
 * of a password. The password stays as the fallback.
 *
 * Same model as the studio's passwords: the public key of each passkey is a
 * synced record (collection `passkeys`), and a sign-in is verified on the
 * device against it — a fresh random challenge, the relying party, the user
 * verification flag and the ES256 signature over authenticatorData ‖
 * SHA-256(clientDataJSON). No private key ever leaves the authenticator.
 *
 * The relying party is the web app's domain (umw-web.vercel.app), so a passkey
 * made on the iPhone app works in the browser and the other way round (the iOS
 * app is associated with that domain through apple-app-site-association).
 */

export const PASSKEY_RP_ID = "umw-web.vercel.app";

export interface PasskeyRecord {
  /** Credential id, base64url. */
  id: string;
  email: string;
  /** P-256 public key coordinates, base64url (from the COSE / SPKI key). */
  x: string;
  y: string;
  /** COSE algorithm: -7 = ES256. */
  alg: number;
  deviceName: string;
  createdAt: string;
  lastUsedAt: string | null;
}

/* ------------------------------------------------------------------ bytes */

export const toBase64Url = (bytes: ArrayBuffer | Uint8Array): string => {
  const view = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  let binary = "";
  for (const byte of view) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

export const fromBase64Url = (text: string): Uint8Array => {
  const padded = text.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((text.length + 3) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
};

/** TypeScript's DOM types want ArrayBuffer-backed views; ours always are. */
const buf = (bytes: Uint8Array): BufferSource => bytes as unknown as BufferSource;

const randomChallenge = (): Uint8Array => crypto.getRandomValues(new Uint8Array(32));

const sha256 = async (data: Uint8Array): Promise<Uint8Array> => new Uint8Array(await crypto.subtle.digest("SHA-256", buf(data)));

const equalBytes = (a: Uint8Array, b: Uint8Array): boolean => a.length === b.length && a.every((value, index) => value === b[index]);

/** DER ECDSA signature → raw r‖s (64 bytes), which WebCrypto expects. */
export const derToRaw = (der: Uint8Array): Uint8Array => {
  if (der[0] !== 0x30) throw new Error("bad signature");
  let offset = 2;
  const read = () => {
    if (der[offset] !== 0x02) throw new Error("bad signature");
    const length = der[offset + 1];
    let value = der.slice(offset + 2, offset + 2 + length);
    offset += 2 + length;
    while (value.length > 32 && value[0] === 0) value = value.slice(1);
    const padded = new Uint8Array(32);
    padded.set(value, 32 - value.length);
    return padded;
  };
  const r = read();
  const s = read();
  const raw = new Uint8Array(64);
  raw.set(r, 0);
  raw.set(s, 32);
  return raw;
};

/* ------------------------------------------------------------------ support */

/** Passkeys need a secure page on the app's own domain (not the desktop file:// app). */
export const passkeysSupported = (): boolean =>
  typeof window !== "undefined" &&
  window.isSecureContext &&
  typeof window.PublicKeyCredential !== "undefined" &&
  (location.hostname === PASSKEY_RP_ID || location.hostname === "localhost");

const rpId = (): string => (location.hostname === "localhost" ? "localhost" : PASSKEY_RP_ID);

/* ------------------------------------------------------------- registration */

/** Creates a passkey for the signed-in person; returns the record to store. */
export async function createPasskey(email: string, displayName: string, userID: string, deviceName: string): Promise<PasskeyRecord> {
  const credential = (await navigator.credentials.create({
    publicKey: {
      rp: { id: rpId(), name: "Unique Motorworks" },
      user: { id: buf(new TextEncoder().encode(userID)), name: email, displayName },
      challenge: buf(randomChallenge()),
      pubKeyCredParams: [{ type: "public-key", alg: -7 }],
      authenticatorSelection: { residentKey: "required", userVerification: "required" },
      timeout: 120_000,
      attestation: "none",
    },
  })) as PublicKeyCredential | null;
  if (!credential) throw new Error("cancelled");
  const response = credential.response as AuthenticatorAttestationResponse;
  if (response.getPublicKeyAlgorithm() !== -7) throw new Error("unsupported key");
  const spki = response.getPublicKey();
  if (!spki) throw new Error("no public key");
  const key = await crypto.subtle.importKey("spki", spki, { name: "ECDSA", namedCurve: "P-256" }, true, ["verify"]);
  const jwk = await crypto.subtle.exportKey("jwk", key);
  return {
    id: toBase64Url(credential.rawId),
    email: email.toLowerCase(),
    x: jwk.x!,
    y: jwk.y!,
    alg: -7,
    deviceName,
    createdAt: new Date().toISOString(),
    lastUsedAt: null,
  };
}

/* ------------------------------------------------------------------ sign-in */

/**
 * Asks the browser for any passkey of this site and verifies the assertion
 * against the stored public keys. Returns the matching record, or throws.
 */
export async function signInWithPasskey(records: PasskeyRecord[]): Promise<PasskeyRecord> {
  const challenge = randomChallenge();
  const credential = (await navigator.credentials.get({
    publicKey: { challenge: buf(challenge), rpId: rpId(), userVerification: "required", timeout: 120_000 },
  })) as PublicKeyCredential | null;
  if (!credential) throw new Error("cancelled");
  const record = records.find((entry) => entry.id === toBase64Url(credential.rawId));
  if (!record) throw new Error("unknown passkey");
  const response = credential.response as AuthenticatorAssertionResponse;
  await verifyAssertion(record, {
    challenge,
    origin: location.origin,
    rpId: rpId(),
    authenticatorData: new Uint8Array(response.authenticatorData),
    clientDataJSON: new Uint8Array(response.clientDataJSON),
    signature: new Uint8Array(response.signature),
  });
  return record;
}

export interface Assertion {
  challenge: Uint8Array;
  /** Expected origin; null skips the check (native apps report their own). */
  origin: string | null;
  rpId: string;
  authenticatorData: Uint8Array;
  clientDataJSON: Uint8Array;
  signature: Uint8Array;
}

/** Full WebAuthn assertion check (§7.2) for an ES256 passkey. */
export async function verifyAssertion(record: PasskeyRecord, assertion: Assertion): Promise<void> {
  const client = JSON.parse(new TextDecoder().decode(assertion.clientDataJSON)) as { type: string; challenge: string; origin: string };
  if (client.type !== "webauthn.get") throw new Error("wrong type");
  if (client.challenge !== toBase64Url(assertion.challenge)) throw new Error("wrong challenge");
  if (assertion.origin && client.origin !== assertion.origin) throw new Error("wrong origin");
  const data = assertion.authenticatorData;
  if (data.length < 37) throw new Error("short authenticator data");
  if (!equalBytes(data.slice(0, 32), await sha256(new TextEncoder().encode(assertion.rpId)))) throw new Error("wrong relying party");
  const flags = data[32];
  if (!(flags & 0x01)) throw new Error("user not present");
  if (!(flags & 0x04)) throw new Error("user not verified");
  const key = await crypto.subtle.importKey(
    "jwk",
    { kty: "EC", crv: "P-256", x: record.x, y: record.y, ext: true },
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["verify"],
  );
  const signed = new Uint8Array(data.length + 32);
  signed.set(data, 0);
  signed.set(await sha256(assertion.clientDataJSON), data.length);
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, buf(derToRaw(assertion.signature)), buf(signed));
  if (!ok) throw new Error("bad signature");
}
