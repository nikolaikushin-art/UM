# Sync between devices — the backend (Neon)

All studio devices — iPhone, iPad, Android, browser, Mac / Windows app — share one live
studio: orders, photos, signatures, clients, cars, leads, prices, payments, stock,
shifts, staff, permissions, studio details, GDPR records and passwords (as PBKDF2
hashes only). Each device keeps working offline and sends its changes when the
connection returns.

## How it is built

```
iOS / Android / web / desktop ──HTTPS──▶ Neon Function "sync" ──▶ Neon Postgres
        (same protocol)                 backend/sync/index.ts      table sync_records
```

- **Neon Postgres** (project *Unique Motorworks*, branch `production`): one table,
  `sync_records` — schema as code in `backend/sync/migration.ts`, applied
  automatically and idempotently by the Function.
- **Neon Function `sync`** (`backend/sync/index.ts`, declared in `neon.ts`):
  `GET/POST /rest/v1/sync_records` and `GET /health`. It derives the studio from
  `sha256(x-studio-key)` and scopes every query to it; rows naming another studio are
  refused. The `apikey` header must equal `SYNC_APP_KEY`. Last write wins by device
  clock; an older offline edit loses but every device re-pulls the winner.
- **Apps** reach it through the pairing code `UMW1.…` = {Function URL, app key,
  studio key}. Nothing else is configured on devices.

## Deploy (developer, once)

```bash
npm i -g neon@latest
neon login                                  # or: export NEON_API_KEY=… (headless)
echo "SYNC_APP_KEY=$(openssl rand -hex 24)" >> .env.local
neon deploy --env .env.local                # Postgres + the sync Function
neon functions get sync                     # → invocation_url (the sync API URL)
curl <invocation_url>/health                # {"ok":true,…}
SYNC_URL=<invocation_url> SYNC_APP_KEY=<key> npm run test:sync   # 17 checks, all PASS
```

`.env.local` is git-ignored — keep `SYNC_APP_KEY` there and in the password manager.

## Issue logins and link devices

There is no registration in the apps. Create the studio and the first manager login:

```bash
npm run provision -- --url <invocation_url> --app-key <SYNC_APP_KEY> \
  --name "Vardas Pavardė" --email vadovas@uniquemotorworks.lt
```

It prints the login, a temporary password (changed at first sign-in), the **pairing
code** and the **studio key** (keep it private; with `--studio-key` the same command
adds another login, `--role manager|reception|master`). The studio starts with the
website price list.

Each device: sign-in screen → **Susieti įrenginį** → paste the pairing code → sign in.
The manager adds everyone else in **Studija → Komanda**.

## Web build (optional)

Vercel → Environment Variables: `VITE_SYNC_URL` = invocation URL, `VITE_SYNC_APP_KEY`
= app key. They only pre-fill the manual form in Studija → Sinchronizavimas; devices
still link with the pairing code.

## Data location

The Neon project is in **AWS us-east-2 (USA)**. For a Lithuanian studio under GDPR the
recommended setup is a Neon project in **AWS eu-central-1 (Frankfurt)** — Functions
are available there too: create the project in that region, run `neon init` against
it and deploy the same code. If the US project is kept, sign Neon's DPA and record the
transfer basis in the privacy policy.

## Local development and tests

```bash
DATABASE_URL=postgres://… SYNC_APP_KEY=local-test-app-key-0123456789abcdef npm run dev:sync
SYNC_URL=http://127.0.0.1:54331 SYNC_APP_KEY=local-test-app-key-0123456789abcdef npm run test:sync
```

`backend/dev-server.ts` runs the exact Function handler on plain Node; CI runs the
same tests against Postgres 17 on every push.
