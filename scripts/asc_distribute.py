"""Add a TestFlight build to every beta group and submit it for Beta App Review."""
import os, sys, time, jwt, requests

APP_ID = "6844975213"
API = "https://api.appstoreconnect.apple.com/v1"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]},
    )


def call(method, path, **kw):
    r = requests.request(method, API + path, headers={"Authorization": f"Bearer {token()}"}, timeout=60, **kw)
    if r.status_code >= 400:
        print(f"{method} {path} -> {r.status_code}: {r.text[:400]}")
    return r


def find_build():
    params = {"filter[app]": APP_ID, "sort": "-uploadedDate", "limit": 1}
    if os.environ.get("BUILD"):
        params["filter[version]"] = os.environ["BUILD"]
    for _ in range(40):  # wait up to ~20 min for processing
        data = call("GET", "/builds", params=params).json().get("data", [])
        if data:
            b = data[0]
            state = b["attributes"].get("processingState")
            print("build", b["attributes"]["version"], state)
            if state == "VALID":
                return b
            if state in ("FAILED", "INVALID"):
                sys.exit("build processing failed")
        time.sleep(30)
    sys.exit("build not processed in time")


build = find_build()
bid = build["id"]

if build["attributes"].get("usesNonExemptEncryption") is None:
    call("PATCH", f"/builds/{bid}", json={"data": {"type": "builds", "id": bid,
         "attributes": {"usesNonExemptEncryption": False}}})

notes = os.environ.get("WHATS_NEW", "").strip()
if notes:
    locs = call("GET", f"/builds/{bid}/betaBuildLocalizations").json().get("data", [])
    if locs:
        for loc in locs:
            call("PATCH", f"/betaBuildLocalizations/{loc['id']}", json={"data": {
                "type": "betaBuildLocalizations", "id": loc["id"], "attributes": {"whatsNew": notes}}})
    else:
        call("POST", "/betaBuildLocalizations", json={"data": {"type": "betaBuildLocalizations",
             "attributes": {"locale": "en-US", "whatsNew": notes},
             "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}})

groups = call("GET", f"/apps/{APP_ID}/betaGroups").json().get("data", [])
failed_groups = []
for g in groups:
    a = g["attributes"]
    if a.get("isInternalGroup") and a.get("hasAccessToAllBuilds"):
        print("internal group", a["name"], "already gets every build")
        continue
    # Right after processing Apple's API can answer 404 for a build it has just
    # listed as VALID. Retry (both directions of the relationship) instead of
    # reporting success while the group never received the build.
    added = False
    for attempt in range(40):  # up to ~20 min: Apple can take that long to link a new build
        r = call("POST", f"/betaGroups/{g['id']}/relationships/builds",
                 json={"data": [{"type": "builds", "id": bid}]})
        if r.status_code < 300:
            added = True
            break
        r = call("POST", f"/builds/{bid}/relationships/betaGroups",
                 json={"data": [{"type": "betaGroups", "id": g["id"]}]})
        if r.status_code < 300:
            added = True
            break
        time.sleep(30)
    print("added to", a["name"], "->", "OK" if added else "FAILED")
    if not added:
        failed_groups.append(a["name"])

r = call("POST", "/betaAppReviewSubmissions", json={"data": {"type": "betaAppReviewSubmissions",
         "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}})
print("beta review submission ->", r.status_code)

detail = call("GET", f"/builds/{bid}/buildBetaDetail").json().get("data", {})
print("external state:", detail.get("attributes", {}).get("externalBuildState"))

if failed_groups:
    sys.exit("build not added to: " + ", ".join(failed_groups))
