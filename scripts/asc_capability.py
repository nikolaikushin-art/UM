"""Make sure the app's bundle id has the capabilities its entitlements need
(Associated Domains for passkeys). Idempotent: does nothing when already on."""
import os, sys, time, jwt, requests

BUNDLE = "lt.uniquemotorworks.ops"
API = "https://api.appstoreconnect.apple.com/v1"
NEEDED = ["ASSOCIATED_DOMAINS"]


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]},
    )


def call(method, path, **kw):
    r = requests.request(method, API + path, headers={"Authorization": f"Bearer {token()}"}, timeout=60, **kw)
    if r.status_code >= 400:
        print(f"{method} {path} -> {r.status_code}: {r.text[:300]}")
    return r


bundles = call("GET", "/bundleIds", params={"filter[identifier]": BUNDLE}).json().get("data", [])
bundle = next((b for b in bundles if b["attributes"]["identifier"] == BUNDLE), None)
if not bundle:
    sys.exit(f"bundle id {BUNDLE} not found")
caps = call("GET", f"/bundleIds/{bundle['id']}/bundleIdCapabilities").json().get("data", [])
have = {c["attributes"]["capabilityType"] for c in caps}
for capability in NEEDED:
    if capability in have:
        print(capability, "already enabled")
        continue
    r = call("POST", "/bundleIdCapabilities", json={"data": {
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": capability},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}}},
    }})
    print(capability, "enabled" if r.status_code in (200, 201) else f"failed ({r.status_code})")
