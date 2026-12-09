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

if [ "${1:-}" = "--manager" ]; then
  NAME="${2:?name}"; EMAIL="${3:?email}"
  say "Issuing the first manager login"
  npm run --silent provision -- --url "$SYNC_URL" --app-key "$SYNC_APP_KEY" --name "$NAME" --email "$EMAIL"
fi

say "Done. In Vercel → Settings → Environment Variables add, then Redeploy:"
echo "  VITE_SYNC_URL=$SYNC_URL"
echo "  VITE_SYNC_APP_KEY=(the SYNC_APP_KEY value in $ENV_FILE)"
