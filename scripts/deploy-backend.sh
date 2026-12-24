#!/usr/bin/env bash
# One command: deploy the Neon backend (Postgres + sync Function), prove it
# works, and (optionally) issue the first manager login.
#
#   ./scripts/deploy-backend.sh                       # deploy + test
#   ./scripts/deploy-backend.sh --manager "Vardas Pavardė" vadovas@uniquemotorworks.lt
#
# Needs Node 22+, and Neon access: `neon login` once, or NEON_API_KEY set.
# Secrets stay in .env.local (git-ignored). Nothing secret is committed.
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT_ID="${NEON_PROJECT_ID:-polished-snow-96642675}"
BRANCH="${NEON_BRANCH:-production}"
ENV_FILE="${ENV_FILE:-.env.local}"

say() { printf '\n\033[1m%s\033[0m\n' "$*"; }

command -v neon >/dev/null 2>&1 || { say "Installing the Neon CLI"; npm i -g neon@latest; }
[ -d node_modules/pg ] || { say "Installing backend dependencies"; npm ci --no-audit --no-fund; }

if ! neon me >/dev/null 2>&1; then
  echo "Not signed in to Neon. Run: neon login   (or set NEON_API_KEY), then run this again." >&2
  exit 1
fi

touch "$ENV_FILE"
if ! grep -q '^SYNC_APP_KEY=.\{24,\}' "$ENV_FILE"; then
  say "Generating SYNC_APP_KEY in $ENV_FILE"
  echo "SYNC_APP_KEY=$(node -e 'console.log(require("crypto").randomBytes(24).toString("hex"))')" >> "$ENV_FILE"
fi
SYNC_APP_KEY="$(grep '^SYNC_APP_KEY=' "$ENV_FILE" | tail -1 | cut -d= -f2-)"
export SYNC_APP_KEY

# neon.ts reads SYNC_REQUIRE_USER from this process: keep it off for the first
# deploy, because the end-to-end checks below run without a sign-in.
STRICT="${STRICT_AFTER_CHECKS:-${SYNC_REQUIRE_USER:-}}"
unset SYNC_REQUIRE_USER

say "Deploying neon.ts to project $PROJECT_ID, branch $BRANCH"
neon deploy --project-id "$PROJECT_ID" --branch "$BRANCH" --env "$ENV_FILE" --wait

SYNC_URL="$(neon functions get sync --project-id "$PROJECT_ID" --branch "$BRANCH" -o json \
  | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const f=(o)=>{if(o&&typeof o==="object"){if(typeof o.invocation_url==="string")return o.invocation_url;for(const v of Object.values(o)){const r=f(v);if(r)return r}}};const u=f(JSON.parse(s));if(!u)process.exit(1);console.log(u.replace(/\/+$/,""))})')"
export SYNC_URL
say "Sync API: $SYNC_URL"

say "Waiting for the function to answer"
for i in $(seq 1 30); do
  if curl -fsS "$SYNC_URL/health" >/dev/null 2>&1; then break; fi
  sleep 4
done
curl -fsS "$SYNC_URL/health"; echo

say "End-to-end checks against the live API"
npm run --silent test:sync

# Client pages, read-only (never books on the live studio): the studio card
# lists services and the availability endpoint answers.
say "Checking the public client pages API"
STUDIO_JSON="$(curl -fsS "$SYNC_URL/public/studio")"
echo "$STUDIO_JSON" | grep -q '"services":\[{' || { echo "public studio card has no services" >&2; exit 1; }
FIRST_SERVICE="$(echo "$STUDIO_JSON" | sed -n 's/.*"services":\[{"id":"\([^"]*\)".*/\1/p')"
curl -fsS "$SYNC_URL/public/availability?service=$FIRST_SERVICE&date=$(date -u -d '+3 days' +%F)" | grep -q '"slots":' \
  || { echo "public availability does not answer" >&2; exit 1; }

# Strict mode (SYNC_REQUIRE_USER=1): only signed-in people sync. The checks
# above run without a sign-in, so strict mode is switched on after them.
if [ "$STRICT" = "1" ]; then
  say "Switching strict mode on (sign-in required)"
  grep -v '^SYNC_REQUIRE_USER=' "$ENV_FILE" > "$ENV_FILE.tmp" || true
  echo "SYNC_REQUIRE_USER=1" >> "$ENV_FILE.tmp"
  SYNC_REQUIRE_USER=1 neon deploy --project-id "$PROJECT_ID" --branch "$BRANCH" --env "$ENV_FILE.tmp" --wait
  rm -f "$ENV_FILE.tmp"
  # A fresh deploy takes a moment to replace the running instance: wait until
  # /health reports strict mode, then prove a studio key alone is refused.
  CHECK_KEY="strict-check-strict-check-strict-check-0001"
  CHECK_HASH="$(printf '%s' "$CHECK_KEY" | sha256sum | cut -d' ' -f1)"
  CODE=""
  for i in $(seq 1 36); do
    if curl -fsS "$SYNC_URL/health" 2>/dev/null | grep -q '"signInRequired":true'; then
      CODE="$(curl -s -o /dev/null -w '%{http_code}' "$SYNC_URL/rest/v1/sync_records?studio=eq.$CHECK_HASH&rev=gt.0&limit=1" \
        -H "apikey: $SYNC_APP_KEY" -H "x-studio-key: $CHECK_KEY")"
      [ "$CODE" = "401" ] && break
    fi
    sleep 5
  done
  # Without strict mode this answers 200; with it, 401 "sign in again".
  [ "$CODE" = "401" ] || { echo "Strict mode check failed: HTTP ${CODE:-none} (expected 401)" >&2; exit 1; }
  say "Strict mode on: a studio key alone is refused"
fi

if [ "${1:-}" = "--manager" ]; then
  NAME="${2:?name}"; EMAIL="${3:?email}"
  say "Issuing the first manager login"
  npm run --silent provision -- --url "$SYNC_URL" --app-key "$SYNC_APP_KEY" --name "$NAME" --email "$EMAIL"
fi

say "Done. In Vercel → Settings → Environment Variables add, then Redeploy:"
echo "  VITE_SYNC_URL=$SYNC_URL"
echo "  VITE_SYNC_APP_KEY=(the SYNC_APP_KEY value in $ENV_FILE)"
