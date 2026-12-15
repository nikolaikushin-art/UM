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
        print(f"!! {method} {path} -> {r.status_code}: {r.text[:4000]}")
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


# --------------------------------------------------------------- prepare

SUPPORT_URL = "https://umw-web.vercel.app/support.html"
PRIVACY_URL = "https://umw-web.vercel.app/privacy.html"
MARKETING_URL = "https://uniquemotorworks.lt"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TEXT = {
    "en-GB": {
        "subtitle": "Studio staff workspace",
        "keywords": "detailing,studio,booking,schedule,car wash,staff,orders,invoices,workshop,cash,stock",
        "promo": "Bookings by zone and bay, payments with offers and discounts, end-of-day cash closing — on every device of the studio.",
        "description": """Unique Motorworks Staff is the internal workspace of the Unique Motorworks car detailing studio in Klaipėda, Lithuania. It is for the studio's employees only: accounts are created by the studio manager and there is no public sign-up.

What the team does with it:
• Today — the day's bookings, money taken, who is on shift and what needs attention
• Orders and schedule — bookings by zone and bay (wash, detailing, wrapping) in day, week, month and list views; vehicle check-in with damage notes and photos; step-by-step job checklists; handover
• Clients and vehicles — history, balances, call-back requests
• Payments — cash, card and transfer, refunds, invoices, special offers and discounts with role limits, and the end-of-day cash closing
• Stock — materials, write-offs and low-stock alerts
• Team — shifts, roles and access
• Senis — a built-in assistant for quick questions and commands in Lithuanian, English and Russian
• Security — Face ID or a personal quick-unlock code, passkeys, an audit journal and GDPR data requests

All the studio's devices — iPhone, iPad, Android phones and computers — stay in sync.""",
    },
    "ru": {
        "subtitle": "Рабочее место студии",
        "keywords": "детейлинг,студия,запись,график,мойка,сотрудники,заказы,счета,касса,склад,автосервис",
        "promo": "Записи по зонам и боксам, оплаты с акциями и скидками, закрытие кассы — на всех устройствах студии.",
        "description": """Unique Motorworks Staff — внутреннее рабочее приложение студии детейлинга Unique Motorworks (Клайпеда, Литва). Только для сотрудников студии: учётные записи создаёт руководитель, публичной регистрации нет.

Что делает команда:
• Сегодня — записи на день, полученные деньги, кто на смене и что требует внимания
• Заказы и график — записи по зонам и боксам (мойка, детейлинг, оклейка) по дням, неделям, месяцам и списком; приёмка автомобиля с отметками повреждений и фото; пошаговые чек-листы работ; выдача
• Клиенты и автомобили — история, долги, заявки на обратный звонок
• Оплаты — наличные, карта и перевод, возвраты, счета, акции и скидки с ограничениями по ролям, закрытие кассы в конце дня
• Склад — материалы, списания и уведомления о нехватке
• Команда — смены, роли и доступ
• Сенис — встроенный помощник для быстрых вопросов и команд на литовском, английском и русском
• Безопасность — Face ID или личный код, passkeys, журнал действий и запросы по GDPR

Все устройства студии — iPhone, iPad, Android и компьютеры — синхронизированы.""",
    },
}
SHOT_LANG = {"en-GB": "en", "ru": "ru"}
SHOT_TYPES = {"iphone": "APP_IPHONE_67", "ipad": "APP_IPAD_PRO_3GEN_129"}


def body(type_, attrs=None, rels=None, id_=None):
    data = {"type": type_}
    if id_:
        data["id"] = id_
    if attrs:
        data["attributes"] = attrs
    if rels:
        data["relationships"] = rels
    return {"data": data}


def ok(r, what):
    print(("ok  " if r.status_code < 400 else "ERR ") + what)
    return r.status_code < 400


def prepare_app_info():
    ok(call("PATCH", f"/v1/apps/{APP_ID}", json=body("apps", {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}, id_=APP_ID)), "content rights")
    info = next(i for i in get(f"/v1/apps/{APP_ID}/appInfos").get("data", []) if (i["attributes"].get("appStoreState") or i["attributes"].get("state")) != "READY_FOR_SALE")
    ok(call("PATCH", f"/v1/appInfos/{info['id']}", json=body("appInfos", rels={
        "primaryCategory": {"data": {"type": "appCategories", "id": "BUSINESS"}},
        "secondaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}},
    }, id_=info["id"])), "categories Business / Productivity")
    locs = {l["attributes"]["locale"]: l for l in get(f"/v1/appInfos/{info['id']}/appInfoLocalizations").get("data", [])}
    for locale, text in TEXT.items():
        attrs = {"subtitle": text["subtitle"], "privacyPolicyUrl": PRIVACY_URL}
        if locale in locs:
            ok(call("PATCH", f"/v1/appInfoLocalizations/{locs[locale]['id']}", json=body("appInfoLocalizations", attrs, id_=locs[locale]["id"])), f"app info [{locale}]")
        else:
            attrs.update({"locale": locale, "name": "Unique Motorworks"})
            ok(call("POST", "/v1/appInfoLocalizations", json=body("appInfoLocalizations", attrs, {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}})), f"app info [{locale}] created")
    answer_age_rating(info["id"])


BOOL_HINT = {"advertising", "gambling", "lootBox", "messagingAndChat", "parentalControls", "ageAssurance",
             "unrestrictedWebAccess", "userGeneratedContent", "healthOrWellnessTopics", "socialMedia",
             "socialMediaAgeRestricted", "sharedLocation", "datingAndRelationships"}
AGE_SKIP = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride",
            "developerAgeRatingInfoUrl", "gracRatingClassificationNumber"}


def answer_age_rating(info_id):
    """A business tool: every content question is "none" / "no". Apple wants
    them all in one request; the types are learned from its error replies."""
    age = get(f"/v1/appInfos/{info_id}/ageRatingDeclaration").get("data")
    if not age:
        print("ERR no age rating declaration")
        return
    answers = {k: (False if k in BOOL_HINT else "NONE") for k, v in age["attributes"].items() if k not in AGE_SKIP}
    for _ in range(40):
        r = requests.patch(f"{API}/v1/ageRatingDeclarations/{age['id']}", headers={"Authorization": f"Bearer {token()}"}, timeout=60,
                           json=body("ageRatingDeclarations", answers, id_=age["id"]))
        if r.status_code < 400:
            print("ok  age rating answered (all none)")
            return
        changed = False
        for err in r.json().get("errors", []):
            field = err.get("source", {}).get("pointer", "").rsplit("/", 1)[-1]
            detail = err.get("detail", "")
            if not field:
                continue
            if "Expected a BOOLEAN" in detail:
                answers[field] = False; changed = True
            elif "Expected a STRING" in detail or "Expected a ENUM" in detail or "Expected an ENUM" in detail:
                answers[field] = "NONE"; changed = True
            elif "must provide a value" in detail and field not in answers:
                answers[field] = False if field in BOOL_HINT else "NONE"; changed = True
            elif "not a valid" in detail or "invalid" in detail.lower():
                answers.pop(field, None); changed = True
        if not changed:
            print("ERR age rating:", r.text[:600])
            return
    print("ERR age rating: gave up")


def latest_build():
    builds = get("/v1/builds", **{"filter[app]": APP_ID, "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": 1, "include": "preReleaseVersion"})
    b = builds["data"][0]
    version = next((i["attributes"]["version"] for i in builds.get("included", []) if i["type"] == "preReleaseVersions"), None)
    return b, version


def editable_version():
    versions = [v for v in get(f"/v1/apps/{APP_ID}/appStoreVersions").get("data", [])
                if v["attributes"].get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")]
    return versions[0]


def prepare_version():
    build, short_version = latest_build()
    print(f"build {build['attributes']['version']} (marketing version {short_version})")
    version = editable_version()
    vid = version["id"]
    attrs = {"releaseType": "MANUAL", "copyright": "2026 UAB „Estetika automobiliui“"}
    if short_version and version["attributes"]["versionString"] != short_version:
        attrs["versionString"] = short_version
    ok(call("PATCH", f"/v1/appStoreVersions/{vid}", json=body("appStoreVersions", attrs, id_=vid)), f"version {short_version}: manual release, copyright")
    ok(call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", json={"data": {"type": "builds", "id": build["id"]}}), "build attached")

    locs = {l["attributes"]["locale"]: l for l in get(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", [])}
    for locale, text in TEXT.items():
        attrs = {"description": text["description"], "keywords": text["keywords"], "promotionalText": text["promo"],
                 "supportUrl": SUPPORT_URL, "marketingUrl": MARKETING_URL}
        if locale in locs:
            lid = locs[locale]["id"]
            ok(call("PATCH", f"/v1/appStoreVersionLocalizations/{lid}", json=body("appStoreVersionLocalizations", attrs, id_=lid)), f"store text [{locale}]")
        else:
            attrs["locale"] = locale
            r = call("POST", "/v1/appStoreVersionLocalizations", json=body("appStoreVersionLocalizations", attrs, {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}))
            if not ok(r, f"store text [{locale}] created"):
                continue
            locs[locale] = r.json()["data"]
        upload_screenshots(locs[locale]["id"], locale)
    return vid


def upload_screenshots(loc_id, locale):
    import glob, hashlib
    sets = {s["attributes"]["screenshotDisplayType"]: s for s in get(f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets").get("data", [])}
    for device, display in SHOT_TYPES.items():
        files = sorted(glob.glob(os.path.join(ROOT, "docs/appstore/screenshots", device, SHOT_LANG[locale], "*.png")))
        if not files:
            continue
        if display in sets:
            set_id = sets[display]["id"]
            for old in get(f"/v1/appScreenshotSets/{set_id}/appScreenshots").get("data", []):
                call("DELETE", f"/v1/appScreenshots/{old['id']}")
        else:
            r = call("POST", "/v1/appScreenshotSets", json=body("appScreenshotSets", {"screenshotDisplayType": display},
                     {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}))
            if not ok(r, f"screenshot set {display} [{locale}]"):
                continue
            set_id = r.json()["data"]["id"]
        done = 0
        for path in files:
            data = open(path, "rb").read()
            r = call("POST", "/v1/appScreenshots", json=body("appScreenshots", {"fileName": os.path.basename(path), "fileSize": len(data)},
                     {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}))
            if r.status_code >= 400:
                continue
            shot = r.json()["data"]
            for op in shot["attributes"]["uploadOperations"]:
                chunk = data[op["offset"]: op["offset"] + op["length"]]
                requests.request(op["method"], op["url"], data=chunk, headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])}, timeout=120)
            r = call("PATCH", f"/v1/appScreenshots/{shot['id']}", json=body("appScreenshots", {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}, id_=shot["id"]))
            done += r.status_code < 400
        print(f"ok  screenshots {display} [{locale}]: {done}/{len(files)}")


def prepare_review(vid):
    """Reviewer login for the separate demonstration studio; never printed."""
    path = os.environ.get("REVIEW_FILE", "")
    if not path or not os.path.exists(path):
        print("ERR no review studio file — demo login not set")
        return
    review = json.load(open(path))
    notes = f"""This is an internal staff app of the Unique Motorworks car detailing studio (Klaipėda, Lithuania). Accounts are created by the studio manager; there is no public sign-up. We intend UNLISTED distribution (link only) for the studio's employees, who use their own iPhones and iPads.

The demo login opens a separate demonstration studio with invented clients and orders (no real customer data).

How to sign in:
1. On the sign-in screen tap "Link this device" (Lithuanian: "Susieti įrenginį"). The language can be switched to English at the bottom (EN).
2. Paste this device pairing code and continue:
{review['pairing']}
3. Sign in with the e-mail and password from the demo account fields.
4. Accept or decline the personal-data notice. After sign-in the app offers an optional 6-digit quick-unlock code ("Not now" skips it).

Account deletion: staff accounts are created and closed by the employer (Studio → Staff and access → Close access). Staff can request a copy or deletion of their data in Studio → Data requests. Contact: labas@uniquemotorworks.lt, +370 616 72999."""
    attrs = {
        "contactFirstName": os.environ.get("REVIEW_CONTACT_FIRST", "Unique"),
        "contactLastName": os.environ.get("REVIEW_CONTACT_LAST", "Motorworks"),
        "contactEmail": os.environ.get("REVIEW_CONTACT_EMAIL", "labas@uniquemotorworks.lt"),
        "contactPhone": os.environ.get("REVIEW_CONTACT_PHONE", "+37061672999"),
        "demoAccountRequired": True,
        "demoAccountName": review["email"],
        "demoAccountPassword": review["password"],
        "notes": notes,
    }
    existing = get(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    if existing:
        ok(call("PATCH", f"/v1/appStoreReviewDetails/{existing['id']}", json=body("appStoreReviewDetails", attrs, id_=existing["id"])), "review details (demo login, notes)")
    else:
        ok(call("POST", "/v1/appStoreReviewDetails", json=body("appStoreReviewDetails", attrs, {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}})), "review details (demo login, notes)")


def prepare_availability():
    territories = []
    url = "/v1/territories?limit=200"
    while url:
        page = call("GET", url).json()
        territories += [t["id"] for t in page.get("data", [])]
        url = page.get("links", {}).get("next")
    # The studio does not operate in China mainland (its AI-content rules need a
    # state security assessment), so it is never offered there.
    territories = [t for t in territories if t != "CHN"]
    lid = lambda t: "${" + t + "}"
    included = [{"type": "territoryAvailabilities", "id": lid(t), "attributes": {"available": True},
                 "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in territories]
    payload = {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": False},
                        "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}},
                                          "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": lid(t)} for t in territories]}}},
               "included": included}
    r = call("POST", "/v2/appAvailabilities", json=payload)
    if r.status_code == 409:
        print("ok  availability already set")
    else:
        ok(r, f"availability: {len(territories)} territories")


def prepare():
    prepare_app_info()
    vid = prepare_version()
    prepare_review(vid)
    prepare_availability()
    print("\n--- after prepare ---")
    audit()


def set_free_price():
    """Free app: the USD price point of 0.00 as the base for every territory."""
    points = get(f"/v1/apps/{APP_ID}/appPricePoints", **{"filter[territory]": "USA", "limit": 200}).get("data", [])
    free = next((p for p in points if float(p["attributes"].get("customerPrice") or 0) == 0), None)
    if not free:
        print("ERR no free price point found")
        return
    payload = {"data": {"type": "appPriceSchedules",
                        "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}},
                                          "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                                          "manualPrices": {"data": [{"type": "appPrices", "id": "${price}"}]}}},
               "included": [{"type": "appPrices", "id": "${price}", "attributes": {"startDate": None},
                             "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]}
    ok(call("POST", "/v1/appPriceSchedules", json=payload), "price: free (all territories)")


def submit():
    """Sends the prepared version to App Review (manual release afterwards)."""
    set_free_price()
    version = editable_version()
    vid = version["id"]
    # Always review the newest processed build.
    build, short_version = latest_build()
    print(f"newest processed build {build['attributes']['version']} ({short_version})")
    ok(call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", json={"data": {"type": "builds", "id": build["id"]}}), "newest build attached")
    existing = [s for s in get(f"/v1/apps/{APP_ID}/reviewSubmissions", **{"filter[platform]": "IOS"}).get("data", [])
                if s["attributes"].get("state") in ("READY_FOR_REVIEW",)]
    if existing:
        sub_id = existing[0]["id"]
    else:
        r = call("POST", "/v1/reviewSubmissions", json=body("reviewSubmissions", {"platform": "IOS"},
                 {"app": {"data": {"type": "apps", "id": APP_ID}}}))
        if not ok(r, "review submission created"):
            return
        sub_id = r.json()["data"]["id"]
    r = call("POST", "/v1/reviewSubmissionItems", json=body("reviewSubmissionItems", rels={
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}))
    ok(r, f"version {version['attributes']['versionString']} added to the submission")
    r = call("PATCH", f"/v1/reviewSubmissions/{sub_id}", json=body("reviewSubmissions", {"submitted": True}, id_=sub_id))
    if ok(r, "SUBMITTED FOR APP REVIEW"):
        state = get(f"/v1/reviewSubmissions/{sub_id}").get("data", {}).get("attributes", {}).get("state")
        print("submission state:", state)


def withdraw():
    """Removes the version from App Review (it returns to the developer, keeps
    all metadata) so a newer build can be attached and submitted again."""
    subs = get(f"/v1/apps/{APP_ID}/reviewSubmissions", **{"filter[platform]": "IOS"}).get("data", [])
    waiting = [s for s in subs if s["attributes"].get("state") in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES")]
    if not waiting:
        print("nothing waiting for review")
    for sub in waiting:
        ok(call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", json=body("reviewSubmissions", {"canceled": True}, id_=sub["id"])),
           f"submission {sub['id']} ({sub['attributes'].get('state')}) withdrawn")
    for _ in range(40):
        states = [v["attributes"].get("appStoreState") for v in get(f"/v1/apps/{APP_ID}/appStoreVersions").get("data", [])]
        print("version states:", states)
        if not any(st in ("WAITING_FOR_REVIEW", "IN_REVIEW") for st in states):
            return
        time.sleep(15)
    sys.exit("version still in review after withdrawing")


mode = os.environ.get("MODE", "audit")
if mode == "audit":
    audit()
elif mode == "prepare":
    prepare()
elif mode == "submit":
    submit()
elif mode == "withdraw":
    withdraw()
elif mode == "age":
    info = next(i for i in get(f"/v1/apps/{APP_ID}/appInfos").get("data", []) if (i["attributes"].get("appStoreState") or i["attributes"].get("state")) != "READY_FOR_SALE")
    answer_age_rating(info["id"])
else:
    sys.exit(f"unknown MODE {mode}")
