import { describe, expect, it } from "vitest";
import { derToRaw, fromBase64Url, toBase64Url, verifyAssertion, type PasskeyRecord } from "./passkeys";

const rawToDer = (raw: Uint8Array): Uint8Array => {
  const part = (bytes: Uint8Array) => {
    let value = bytes;
    while (value.length > 1 && value[0] === 0) value = value.slice(1);
    if (value[0] & 0x80) value = Uint8Array.from([0, ...value]);
    return Uint8Array.from([0x02, value.length, ...value]);
  };
  const r = part(raw.slice(0, 32));
  const s = part(raw.slice(32));
  return Uint8Array.from([0x30, r.length + s.length, ...r, ...s]);
};

async function authenticator(rpId: string, flags = 0x05) {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
  const jwk = await crypto.subtle.exportKey("jwk", pair.publicKey);
  const record: PasskeyRecord = { id: "cred", email: "a@b.lt", x: jwk.x!, y: jwk.y!, alg: -7, deviceName: "t", createdAt: "", lastUsedAt: null };
  const sign = async (challenge: Uint8Array, origin: string) => {
    const rpHash = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(rpId)));
    const authenticatorData = Uint8Array.from([...rpHash, flags, 0, 0, 0, 1]);
    const clientDataJSON = new TextEncoder().encode(JSON.stringify({ type: "webauthn.get", challenge: toBase64Url(challenge), origin }));
    const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", clientDataJSON));
    const raw = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, pair.privateKey, Uint8Array.from([...authenticatorData, ...hash])));
    return { authenticatorData, clientDataJSON, signature: rawToDer(raw) };
  };
  return { record, sign };
}

describe("passkey verification", () => {
  const challenge = crypto.getRandomValues(new Uint8Array(32));
  const base = { challenge, origin: "https://umw-web.vercel.app", rpId: "umw-web.vercel.app" };

  it("accepts a genuine assertion", async () => {
    const { record, sign } = await authenticator("umw-web.vercel.app");
    await expect(verifyAssertion(record, { ...base, ...(await sign(challenge, base.origin)) })).resolves.toBeUndefined();
  });

  it("refuses a replayed challenge, another site, a tampered signature and no user verification", async () => {
    const { record, sign } = await authenticator("umw-web.vercel.app");
    const other = crypto.getRandomValues(new Uint8Array(32));
    await expect(verifyAssertion(record, { ...base, ...(await sign(other, base.origin)) })).rejects.toThrow("wrong challenge");
    await expect(verifyAssertion(record, { ...base, ...(await sign(challenge, "https://evil.example")) })).rejects.toThrow("wrong origin");
    const evil = await authenticator("evil.example");
    await expect(verifyAssertion(evil.record, { ...base, ...(await evil.sign(challenge, base.origin)) })).rejects.toThrow("wrong relying party");
    const good = await sign(challenge, base.origin);
    const tampered = good.authenticatorData.slice();
    tampered[36] ^= 1;
    await expect(verifyAssertion(record, { ...base, ...good, authenticatorData: tampered })).rejects.toThrow("bad signature");
    const noUV = await authenticator("umw-web.vercel.app", 0x01);
    await expect(verifyAssertion(noUV.record, { ...base, ...(await noUV.sign(challenge, base.origin)) })).rejects.toThrow("user not verified");
  });

  it("round-trips base64url and DER", () => {
    const bytes = Uint8Array.from([0, 255, 62, 63, 1]);
    expect(Array.from(fromBase64Url(toBase64Url(bytes)))).toEqual(Array.from(bytes));
    const raw = crypto.getRandomValues(new Uint8Array(64));
    expect(Array.from(derToRaw(rawToDer(raw)))).toEqual(Array.from(raw));
  });
});
