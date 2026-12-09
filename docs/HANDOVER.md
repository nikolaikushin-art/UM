# Unique Motorworks — handover

## What runs where

| Part | Where | Address |
|------|-------|---------|
| Web app (also the Mac/Windows app) | Vercel, project `umw-web` | https://umw-web.vercel.app |
| Backend: database + sync API | Neon, project *Unique Motorworks*, branch `production` | `https://br-withered-thunder-beknq3w4-sync.compute.c-9.us-east-2.aws.neon.tech` |
| Code, CI, backend deploy | GitHub `nikolaikushin-art/UM` | Actions: *CI*, *Deploy backend (Neon)*, *Desktop release* |
| iPhone / iPad | App Store via Xcode | `docs/RELEASE_IOS.md` |
| Android | Google Play | `docs/RELEASE_ANDROID.md` |

## First sign-in

The studio and its first account are created automatically by the backend
(`backend/sync/bootstrap.ts`) — there is no registration in the apps.

- Login: `admin@uniquemotorworks.lt`
- Password: given privately with this handover. It **must be changed at the first
  sign-in**; the new password is saved to the server and works on every device.
- Each new device links once: sign-in screen → **Susieti įrenginį** → paste the
  device pairing code (`UMW1.…`, given privately) → sign in.
- The administrator adds the team in **Studija → Komanda** (each person gets a
  temporary password and sets their own).
- Rename the administrator in **Studija → Paskyra**; set the company details in
  **Studija → Rekvizitai** (printed on invoices).

The pairing code is the key to the studio's data: share it only with the studio's
own devices. Never put it, or any password, into the repository (it is public).

## Secrets

- GitHub → Settings → Secrets → Actions: `NEON_API_KEY`, `SYNC_APP_KEY`.
- Nothing is needed in Vercel.
- Rotate the Neon object-storage keys that were shared in chat (Neon console →
  the project → Object storage); the apps do not use them.

## Data location

The Neon project is in AWS us-east-2 (USA). Under GDPR either sign Neon's DPA and
record the transfer, or move to a Neon project in eu-central-1 (Frankfurt) — see
`docs/SYNC_SETUP.md`.

## Senis — the studio's digital colleague (web, desktop, iOS, Android)

The round button bottom-right opens **Senis**. He runs entirely on the device —
no external AI service, no API keys, no internet needed to answer; nothing is sent
anywhere. Replies are computed from the studio's own data in milliseconds
(measured on web: median ~31 ms, p95 ~48 ms per answer). He understands
Lithuanian (including everyday speech, typos and the forms *Seni, Senuk,
Senukai*), English and Russian.

**What he is (honest description):** a deterministic local engine — shared
vocabulary, rules and the studio's database — not a free-form language model. He
can only say what the data supports; when data is missing he says so, and he never
claims an action that the app did not actually perform.

- **Tone:** detects the way he is asked — casual (short, Lithuanian slang openers,
  never on every reply), work (plain and factual), serious (complaints, damage,
  money, security: facts and timeline only, no jokes, "log the issue" action) and
  urgent (short diagnostics, e.g. why an order cannot be completed).
- **Guard:** scans for no-shows, overruns, stalled cars, cars not picked up, debts,
  unassigned orders, missing prices, missing data, status/checklist mismatches,
  duplicate clients, missed call-backs, low stock, sync off/failing/offline, overdue
  tasks and logged issues. Each issue says what happened, why it matters, who owns
  it, what to do, and whether one tap fixes it. Severity: critical / high / normal /
  low; the button shows the count of critical+high.
- **Memory:** notes ("atsimink, kad …"), decisions ("sutarėm, kad …") with date and
  author, logged issues, and today's conversation per person (last 60 lines). "Ką
  vakar sutarėm?" searches these records — never invents.
- **Tasks and reminders:** "sukurk užduotį Tomui … iki penktadienio", "primink rytoj
  9:00 …", "po 2 val.", "mano užduotys", "atlikta". Reminders are checked every 30 s
  while the app is open; on iOS a real local notification is also scheduled so it
  fires with the app closed. Android and web remind in-app only (no promise of
  background delivery).
- **Operations and analytics:** active orders, waiting cars, unfinished today,
  history / who last handled an order, cars by make ("kas su tuo BMW?" asks which
  one if there are several), workload, where time is lost, material spending (from
  stock receipts — there is no separate expense ledger, he says so), items waiting
  for a manager (there is no separate approval workflow, he says so) and data-driven
  ideas for the next phase.
- **Does (always after a "Confirm" tap):** everything the earlier assistant did —
  bookings, status changes, payments, notes, assigning, invoices, reopening, clients,
  enquiries, stock receipts, supplier e-mails, shifts, sync, language, theme, lock,
  opening any section — plus tasks, logged issues and memory. Every Senis change is
  written to the audit journal ("Senio veiksmas").
- **Focus:** "Ką daryti dabar?" / "nuo ko pradėti?" builds an ordered plan from the
  live data: urgent issues, my due tasks and reminders, cars arriving in the next
  3 hours, cars to hand over, call-backs due today.
- **Several requests in one message:** "Kas negerai ir kas vėluoja?", "ABC123
  pastaba: … ir priskirk Tomui" — each part is answered (and each change still
  needs its own Confirm). Free-text commands (booking, task, note…) are never split.
- **Speaks up on his own:** once per conversation for each critical issue, added
  to an ordinary reply ("Dar vienas dalykas — …"); never during serious/urgent talk.
- **Did you mean:** with typos he does not act; he offers the closest things he can
  do as one-tap chips.
- **Vocabulary:** ~800 phrases across Lithuanian (incl. everyday speech and slang),
  English and Russian; 252 shared test sentences run identically on all platforms.
- **Respects roles:** the same RBAC as the app; a master never sees money.

Senis data is the synced collection `senis` (`kind`: task, reminder, note,
decision, issue, chat). It uses the existing generic sync — no backend change.
Code: `web-unique-detailing-ops/src/lib/senis.ts`, Android `data/SenisCore.kt`,
iOS `ViewModels/SenisCore.swift` — same logic on every platform.

Vocabulary lives in one file, `shared/assistant/lexicon.json`; run
`python3 tools/gen_assistant.py` after editing it. The shared test sentences in
`shared/assistant/cases.json` run on the web (vitest), Android and iOS (generated
Swift tests). Icons: `python3 tools/make_ui_icons.py` regenerates the UM Line icons
for iOS and Android from the web set. CI checks both are up to date.

### Checking the iOS Senis logic without a Mac

`tools/ios-logic-check/run.sh` typechecks the real iOS assistant files
(`AssistantEngine.swift`, `SenisCore.swift`, `AssistantNlu.swift`, models) with
any Swift 6 compiler on Linux and runs the 252 shared phrases, 59 Senis scenarios
(tone A–H, memory, tasks, reminders, guard, roles) and a speed check. CI runs it
in the `ios-logic` job; the full app build and UI still need Xcode (CI `ios` job).

## Publishing the iOS app without a Mac (TestFlight / App Store)

Workflow `.github/workflows/ios-testflight.yml` builds, signs (Apple cloud-managed
certificates) and uploads the app with an **App Store Connect API key** — no Apple ID
login. One-time setup:

1. App Store Connect → Apps → "+" → New App, bundle ID `lt.uniquemotorworks.ops`
   (register the bundle ID under Certificates, IDs & Profiles first if it is not listed).
2. App Store Connect → Users and Access → Integrations → App Store Connect API →
   generate a key with the **Admin** role; download the `.p8` (only once).
3. GitHub → repository → Settings → Secrets and variables → Actions → add
   `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (the file's text).
4. GitHub → Actions → "iOS — upload to App Store Connect (TestFlight)" → Run workflow.

The build appears in TestFlight after Apple's processing. Sending it to App Review
(screenshots, description, privacy answers, the reviewer login) is done once in
App Store Connect.

## Senis' big brain (server AI)

- Known commands and questions are answered on the device (instant, offline).
- When the device engine doesn't understand (`unknown` reply), the app calls
  `POST {sync url}/assistant` (same `apikey` + `x-studio-key` auth as sync).
  Code: `backend/sync/assistant.ts`, clients `web/src/lib/brain.ts`,
  `android/.../data/Brain.kt`, `ios/.../Services/Brain.swift`.
- The server reads the studio's own synced records (allowlisted collections,
  secrets such as password hashes, PINs, tokens, signatures and photos stripped)
  and asks a model through the Neon AI Gateway (`aiGateway: true` in `neon.ts`;
  model `claude-haiku-4-5`, override with env `ASSISTANT_MODEL`).
- Read-only: the model only answers; changes still go through the device
  engine with the user's confirmation. 20 questions/min per studio.
- Needs AI Gateway credits on the Neon account (Billing → AI Gateway credits).
  Without them the endpoint returns 503 and the app keeps its device reply.
- **Free alternative (no AI credits):** run a free open-source model with
  [Ollama](https://github.com/ollama/ollama) (MIT) on a studio computer:
  `ollama pull qwen2.5:7b` (multilingual, handles Lithuanian/Russian/English),
  expose `http://localhost:11434` through a free tunnel (e.g. Cloudflare Tunnel),
  then set on the sync function `ASSISTANT_BASE_URL=https://<tunnel>` and
  `ASSISTANT_MODEL=qwen2.5:7b`. Any OpenAI-compatible server works
  (llama.cpp server, LM Studio). The computer must stay on; answers are slower
  and simpler than a frontier model.
