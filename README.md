# Unique Motorworks — staff app (iOS · Android · Desktop)

Start with [`docs/README.md`](docs/README.md). Release guides:
[iOS](docs/RELEASE_IOS.md) · [Android](docs/RELEASE_ANDROID.md) · [Desktop](docs/RELEASE_DESKTOP.md) ·
[Sync](docs/SYNC_SETUP.md) · [Store texts](docs/STORE_LISTING.md) · [Privacy policy](docs/PRIVACY_POLICY.md) · [Languages](docs/I18N.md)

## Deploying

Step by step, in order: [`docs/DEPLOY.md`](docs/DEPLOY.md).

## Quick facts

- Studio: **Unique Motorworks**, Priestočio g. 9, LT-92228 Klaipėda · +370 616 72999 · uniquemotorworks.lt
- Apps: iOS/iPadOS (`ios-unique-detailing-ops`), Android (`android-unique-detailing-ops`),
  browser + Mac/Windows (`web-unique-detailing-ops`, `desktop-unique-motorworks`) — same
  screens, same rules, LT · EN · RU.
- Live sync between all devices: [`docs/SYNC_SETUP.md`](docs/SYNC_SETUP.md) (Neon Postgres + sync Function, `backend/sync`).
- Hosting: `vercel.json` (web app) · CI: `.github/workflows/ci.yml` builds and tests web,
  Android (APK + AAB) and iOS on every push · `desktop-release.yml` builds `.dmg` + `.exe`.
