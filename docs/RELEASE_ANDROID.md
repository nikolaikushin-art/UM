# Android — Google Play release

Requirements: Android Studio (Ladybug or newer, JDK 17+), a Google Play Console
account (25 USD one-time) in the name of the studio's company.

## 1. Open and run

Open the `android-unique-detailing-ops/` folder in Android Studio, let Gradle sync,
run on a phone or emulator. Debug builds contain Lithuanian demo data and test accounts.

## 2. Create the upload key (once — keep it safe)

```bash
keytool -genkeypair -v -keystore unique-motorworks-upload.jks \
  -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

Create `android-unique-detailing-ops/keystore.properties` (it is git-ignored):

```
storeFile=/absolute/path/unique-motorworks-upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Without this file the release build is signed with the debug key — fine for testing,
rejected by Google Play.

## 3. Build the bundle

```bash
cd android-unique-detailing-ops
./gradlew bundleRelease
# → app/build/outputs/bundle/release/app-release.aab
```

Increase `versionCode` (and `versionName`) in `app/build.gradle.kts` for every upload.
Application ID: `lt.uniquemotorworks.ops`.

## 4. Play Console

- **Create app**: name *Unique Motorworks*, default language *Lithuanian – lt-LT*,
  App, Free.
- **Store listing**: texts in `STORE_LISTING.md` (add English and Russian
  translations), icon 512×512 = `docs/assets/play-icon-512.png`, feature graphic
  1024×500 = `docs/assets/play-feature-1024x500.png`, phone + tablet screenshots.
- **Privacy policy**: same URL as for iOS (`PRIVACY_POLICY.md` published on the site).
- **Data safety**: *Data collected* = **Personal info** (Name, Email address, Phone
  number, User IDs), **Photos and videos** (Photos), **App activity → Other
  user-generated content** — purpose *App functionality*, **not shared** with third
  parties, collection *optional* (only when the studio turns on sync); *Data is
  encrypted in transit*: **Yes** (HTTPS); *Users can request deletion*: **Yes** (Studio
  → Account → Delete account, and the Requests section). No ads, no analytics SDKs.
- **App access**: "All or some functionality is restricted" → add instructions: staff-only
  app, no registration; on the sign-in screen tap *Link this device*, paste the pairing
  code, then sign in with the review login (create it with `tools/provision-studio.ts
  --studio-key <studio key>`, paste the code, e-mail and password into Play Console).
- **Content rating**: questionnaire → Business/productivity, no objectionable content.
- **Target audience**: 18+.
- **Distribution for staff only** (recommended): Testing → *Internal testing* (up to
  100 testers by e-mail, no review wait), or publish as a *private app* through
  Managed Google Play if the studio uses Google Workspace.
