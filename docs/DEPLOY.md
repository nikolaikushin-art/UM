# Deploying Unique Motorworks — all apps, synced (start here)

Order matters: the sync server comes first, because every app connects to it.
Total hands-on time ≈ 2–3 hours, plus Apple/Google review (1–3 days).

| # | What | Who | Time |
|---|------|-----|------|
| 1 | Code on GitHub (CI builds and tests everything) | developer | 10 min |
| 2 | Backend on Neon: Postgres + sync Function (`neon deploy`) | developer | 15 min |
| 3 | Browser app on Vercel (`app.uniquemotorworks.lt`) | developer | 15 min |
| 4 | Mac / Windows app (GitHub Actions → `.dmg`, `.exe`) | developer | 10 min |
| 5 | Android → Google Play | studio's Play account | 1 h + review |
| 6 | iPhone / iPad → App Store | studio's Apple account | 1 h + review |
| 7 | Issue the first login, link the devices | developer + manager | 10 min |

## 1. GitHub

```bash
unzip unique-motorworks-apps.zip && cd rork-staff-logo-app-main
git remote add origin git@github.com:<studio-org>/unique-motorworks.git
git push -u origin main
```

GitHub → **Actions** → *CI* must be green: consistency (same price list and Studio
on all platforms), web tests + build, Android tests + APK + AAB, iOS build + tests.
If a job is red, send the log to the developer before going further.

## 2. Backend — Neon (Postgres + sync Function)

**Easiest — from GitHub:** repository *Settings → Secrets and variables → Actions* →
add `NEON_API_KEY` (console.neon.tech → API keys) and `SYNC_APP_KEY`
(`openssl rand -hex 24`) → *Actions → Deploy backend (Neon) → Run workflow*. The job
deploys, runs the live checks and prints the sync API URL in its summary.

**Or from your computer:** `neon login`, then
`./scripts/deploy-backend.sh --manager "Vardas Pavardė" vadovas@uniquemotorworks.lt`
(deploys, tests, issues the first login and prints the Vercel values).

Manual steps, for reference:

Project *Unique Motorworks* (`polished-snow-96642675`), branch `production`; the repo
is already linked (`neon.ts`, `.neon`). From the repository root:

```bash
npm i -g neon@latest && npm ci
neon login                                   # or NEON_API_KEY in the environment
echo "SYNC_APP_KEY=$(openssl rand -hex 24)" >> .env.local
neon deploy --env .env.local
neon functions get sync                      # invocation_url = the sync API URL
SYNC_URL=<invocation_url> SYNC_APP_KEY=<key> npm run test:sync   # must print ALL PASS
```

Keep the URL and `SYNC_APP_KEY` for steps 3 and 7. Details and the data-location note
(project region us-east-2 vs EU): [`SYNC_SETUP.md`](SYNC_SETUP.md).

## 3. Browser app — Vercel

1. vercel.com → *Add New Project* → import the GitHub repository → keep the root
   directory as is (`vercel.json` already configures the build) → **Deploy**.
2. *Settings → Environment Variables* (optional but recommended):
   `VITE_SYNC_URL` (invocation URL) and `VITE_SYNC_APP_KEY` from step 2 → *Redeploy*.
3. *Settings → Domains* → `app.uniquemotorworks.lt` → add the CNAME the screen shows
   at the domain registrar.

No build of any app contains demo data or test accounts.

## 4. Mac / Windows app

GitHub → Actions → **Desktop release** → *Run workflow*. Download the `.dmg` (Mac)
and `.exe` (Windows) from the run's artifacts. For apps without "unknown developer"
warnings add the signing secrets described in `RELEASE_DESKTOP.md`.

## 5. Android — Google Play

`RELEASE_ANDROID.md`: create the upload key once, add it as GitHub secrets
(`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
`ANDROID_KEY_PASSWORD`) so CI produces a signed `.aab`; upload it to *Internal
testing* first, fill **Data safety** exactly as written there, then promote to
Production.

## 6. iPhone / iPad — App Store

`RELEASE_IOS.md`: open `ios-unique-detailing-ops/UniqueDetailingOps.xcodeproj` in
Xcode 26 → Signing → the studio's team → *Product → Archive* → *Distribute* →
App Store Connect. Fill **App Privacy** exactly as written there, paste the review
notes, submit. TestFlight builds behave like the App Store build (no demo data).

## 7. Issue the first login and link the devices

There is no registration in the apps — logins are provided.

1. **Create the studio and the manager login** (developer, once; Node 22+):
   ```bash
   npm run provision -- --url <invocation_url> --app-key <SYNC_APP_KEY> \
     --name "Vardas Pavardė" --email vadovas@uniquemotorworks.lt
   ```
   It prints the **login**, a **temporary password** (changed at first sign-in), the
   **pairing code** `UMW1.…` and the **studio key**. Keep the studio key private
   (password manager); with `--studio-key <key>` the same command adds another
   manager or the App Store / Google Play review login. The studio starts with the
   website price list.
2. **Every device** (fresh install): sign-in screen → **Susieti įrenginį** → paste
   the pairing code → sign in with the provided login. The link disappears once the
   device is linked.
3. The manager adds the rest of the team in **Studija → Komanda** — each person gets
   a login with a temporary password and signs in on any linked device.

Check: change a price on one device — it shows on the others within ~5 seconds.
Offline devices keep working and catch up when the connection returns.

## Before the first real day

- Studija → **Studijos rekvizitai**: legal name, company code, VAT code (printed on
  every invoice).
- Studija → **Paslaugų kainoraštis**: confirm every price with the owner (services
  marked *Kaina derinama* have no published price on the website).
- Studija → **Saugumo centras**: turn on the app lock on shared computers.
