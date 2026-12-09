# Unique Motorworks — staff operations app

Internal work tool for **Unique Motorworks** (uniquemotorworks.lt, Lithuania): bookings,
car check-in with photos and signature, work steps with timers, material write-offs,
handover, payments, invoices, stock, shifts, team and GDPR tools — all around one order card.

The same app ships on three platforms, with the same screens, the same rules and the
same texts:

| Folder | Platform | Store / delivery |
|---|---|---|
| `ios-unique-detailing-ops/` | iPhone + iPad (SwiftUI, iOS 17+) | App Store — see `RELEASE_IOS.md` |
| `android-unique-detailing-ops/` | Android phones + tablets (Jetpack Compose, Android 7+) | Google Play — see `RELEASE_ANDROID.md` |
| `web-unique-detailing-ops/` | Desktop browser + installable desktop app (React) | Web hosting / PWA — see `RELEASE_DESKTOP.md` |
| `desktop-unique-motorworks/` | Native Mac / Windows app (Electron shell around the web app) | `.dmg` / `.exe` — see `RELEASE_DESKTOP.md` |

Folder names still contain `unique-detailing-ops` on purpose: renaming Xcode/Gradle
project folders breaks build settings. Everything the user sees says **Unique Motorworks**.

## What changed for the Lithuanian launch

- **Brand**: new Unique Motorworks logo (white/near-black "UNIQUE" + red "MOTORWORKS")
  on every platform, brand red `#F10D43` (dark) / `#D90B3C` (light), black canvas,
  new app icons (iOS, Android adaptive + legacy, web/PWA, desktop).
- **Three languages**: Lithuanian (default), English, Russian. Switch on the sign-in
  screen (LT · EN · RU) or in Studio → Appearance. Every string is written in all three
  languages next to each other in code (`L10n.t(lt, en, ru)`), so none can be missing;
  the full list is in `shared/i18n/catalog.json`.
- **Market**: euro (stored in cents, `12,50 €`), Lithuanian phone numbers (`+370`),
  Lithuanian dates, company code + VAT payer code on the studio profile, VAT (PVM 21 %)
  line on invoices when a VAT code is set, GDPR instead of the Russian data law
  (1-month answer window, State Data Protection Inspectorate, 10-year accounting
  retention), EU SMS gateways (Messente / Infobip), Paysera / Montonio / Stripe named
  as online-payment options. No Russian providers, laws, cities, phone formats or
  currency remain.
- **Price list** (17 items, identical on all platforms, checked against uniquemotorworks.lt on 7 Dec 2026):
  - homepage autumn/winter offers, published **+ PVM** — stored VAT-inclusive, and the price
    list shows the net amount exactly like the site: Žibintų priežiūra 181,50 € (150 € + PVM),
    Kėbulo priežiūra 411,40 € (340 € + PVM), Kėbulo priežiūra TOP 484 € (400 € + PVM),
    Interjero priežiūra TOP 217,80 € (180 € + PVM) — each with the site's work steps;
  - services-page winter packages: Detalus automobilio valymas 110 €, Apsauginės kėbulo
    dangos padengimas 250 €, Cheminis salono valymas 170 €;
  - all ten services of "Atliekamos paslaugos" plus a consultation (car wrapping, Unique
    Wheels) — *Kaina derinama / Price on request* until the studio sets a price.
  Review every price with the studio before launch (the site also shows "monthly
  specials" of 99 € / 250 € / 160 € + PVM for the same three packages).
- **Studio**: Priestočio g. 9, LT-92228 Klaipėda · +370 616 72999 · labas@uniquemotorworks.lt · opens 9:00.
- **Store readiness**: bundle / application IDs `lt.uniquemotorworks.ops`, display name
  "Unique Motorworks", Face ID usage text, iOS privacy manifest, Android release signing
  via `keystore.properties`.

## Data and sync between devices

Every app is **local-first** — it works fully offline on its own encrypted copy (iOS
file protection + Keychain, Android app storage, browser storage on desktop) — and
**syncs in real time** between all studio devices once the manager turns on
*Studio → Sync between devices*:

- the backend on **Neon**: Postgres + the `sync` Function (`backend/sync`, one table,
  every query scoped to sha256 of the studio key, last-write-wins) — `neon deploy`;
- logins are provided (`npm run provision`, then Studija → Komanda); each device links
  once with the **pairing code** (`UMW1.…`): sign-in screen → *Susieti įrenginį* →
  paste → sign in;
- orders, photos, signatures, clients, cars, leads, price list, payments, stock,
  shifts, staff, permissions, studio details, GDPR records and passwords (only as
  PBKDF2 hashes) travel within seconds; offline edits are sent when the connection
  returns.

Step by step: [`SYNC_SETUP.md`](SYNC_SETUP.md).

## Accounts

No build contains demo data or test accounts, and there is no registration. Logins are
issued: the first manager with `npm run provision` (see `SYNC_SETUP.md`), everyone else
by the manager in Studija → Komanda.
