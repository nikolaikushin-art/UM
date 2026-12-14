"""App Store (not TestFlight) readiness: audit what App Store Connect has, and
fill in what is missing. MODE=audit only reads. MODE=prepare writes metadata,
screenshots and review details for the next version. MODE=submit sends the
version to App Review (manual release) — run only when the owner says so."""
import json, os, sys, time, jwt, requests

APP_ID = "6844975213"
API = "https://api.appstoreconnect.apple.com"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]},
    )


def call(method, path, **kw):
    url = path if path.startswith("http") else API + path
    r = requests.request(method, url, headers={"Authorization": f"Bearer {token()}"}, timeout=90, **kw)
    if r.status_code >= 400:
        print(f"!! {method} {path} -> {r.status_code}: {r.text[:500]}")
    return r


def get(path, **params):
    r = call("GET", path, params=params)
    return r.json() if r.status_code < 400 else {}


def show(title, value):
    print(f"{title:<34} {value}")


def audit():
    app = get(f"/v1/apps/{APP_ID}").get("data", {}).get("attributes", {})
    print("== APP")
    for k in ("name", "bundleId", "sku", "primaryLocale", "contentRightsDeclaration"):
        show(k, app.get(k))

    print("\n== APP INFO (category, age rating, privacy URL)")
    infos = get(f"/v1/apps/{APP_ID}/appInfos", include="primaryCategory,ageRatingDeclaration").get("data", [])
    for info in infos:
        a = info["attributes"]
        show("state", a.get("appStoreState") or a.get("state"))
        cat = info["relationships"].get("primaryCategory", {}).get("data")
        show("primaryCategory", cat["id"] if cat else None)
        for loc in get(f"/v1/appInfos/{info['id']}/appInfoLocalizations").get("data", []):
            la = loc["attributes"]
            show(f"  [{la['locale']}] name/subtitle", f"{la.get('name')} / {la.get('subtitle')}")
            show(f"  [{la['locale']}] privacyPolicyUrl", la.get("privacyPolicyUrl"))
        age = get(f"/v1/appInfos/{info['id']}/ageRatingDeclaration").get("data")
        if age:
            filled = {k: v for k, v in age["attributes"].items() if v not in (None, "NONE", False)}
            show("ageRating answers (non-default)", json.dumps(filled)[:300])
            unanswered = [k for k, v in age["attributes"].items() if v is None]
            show("ageRating unanswered", len(unanswered))

    print("\n== APP STORE VERSIONS")
    versions = get(f"/v1/apps/{APP_ID}/appStoreVersions", limit=5).get("data", [])
    if not versions:
        print("(none — no App Store version created yet)")
    for v in versions:
        a = v["attributes"]
        show(f"version {a.get('versionString')}", f"{a.get('appStoreState') or a.get('appVersionState')} · {a.get('platform')} · release {a.get('releaseType')}")
        b = get(f"/v1/appStoreVersions/{v['id']}/build").get("data")
        show("  build", b["attributes"]["version"] if b else None)
        for loc in get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations").get("data", []):
            la = loc["attributes"]
            show(f"  [{la['locale']}] description", (la.get("description") or "")[:60])
            show(f"  [{la['locale']}] keywords", la.get("keywords"))
            show(f"  [{la['locale']}] supportUrl", la.get("supportUrl"))
            sets = get(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets").get("data", [])
            for s in sets:
                n = len(get(f"/v1/appScreenshotSets/{s['id']}/appScreenshots").get("data", []))
                show(f"    screenshots {s['attributes']['screenshotDisplayType']}", n)
            if not sets:
                show("    screenshots", 0)
        rd = get(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
        if rd:
            ra = rd["attributes"]
            show("  review contact", f"{ra.get('contactFirstName')} {ra.get('contactLastName')} {ra.get('contactEmail')} {ra.get('contactPhone')}")
            show("  demo account", f"required={ra.get('demoAccountRequired')} name={'set' if ra.get('demoAccountName') else None}")
            show("  review notes", (ra.get("notes") or "")[:120])
        else:
            show("  review details", None)

    print("\n== AVAILABILITY / PRICE")
    av = get(f"/v1/apps/{APP_ID}/appAvailabilityV2")
    show("availability", "set" if av.get("data") else None)
    ps = get(f"/v1/apps/{APP_ID}/appPriceSchedule")
    show("price schedule", "set" if ps.get("data") else None)

    print("\n== LATEST BUILDS")
    for b in get("/v1/builds", **{"filter[app]": APP_ID, "sort": "-uploadedDate", "limit": 3}).get("data", []):
        a = b["attributes"]
        show(f"build {a['version']}", f"{a.get('processingState')} · encryption={a.get('usesNonExemptEncryption')} · expired={a.get('expired')}")


mode = os.environ.get("MODE", "audit")
if mode == "audit":
    audit()
else:
    sys.exit(f"unknown MODE {mode}")
