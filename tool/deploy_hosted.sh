#!/usr/bin/env bash
# Create the hosted Supabase project, push the schema, seed demo data, and
# write config/hosted.json for the app.
#
#   SUPABASE_ACCESS_TOKEN=sbp_... tool/deploy_hosted.sh
#
# Make the token in the new account: Dashboard > Account > Access Tokens.
# Passing it this way leaves your normal `supabase login` untouched.
# Safe to rerun: it reuses the project and skips seeding when data exists.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAME="${PROJECT_NAME:-smart-home-cs355}"
REGION="${REGION:-ap-south-1}"
SECRETS="$HOME/.config/smart-home-cs355"
PY="$HOME/.cache/smart-home-cs355/venv/bin/python"
cd "$ROOT"

: "${SUPABASE_ACCESS_TOKEN:?set SUPABASE_ACCESS_TOKEN to an access token from the new account}"
export SUPABASE_ACCESS_TOKEN

sb() { supabase "$@" 2> >(grep -v -i -E 'new version|recommend' >&2); }
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1]))" "$1"; }

mkdir -p "$SECRETS" && chmod 700 "$SECRETS"
if [ ! -s "$SECRETS/db-password" ]; then
  (umask 077; python3 -c "import secrets; print('Sh' + secrets.token_hex(16))" >"$SECRETS/db-password")
fi
DB_PASSWORD="$(cat "$SECRETS/db-password")"

REF="$(sb projects list -o json | json "next((p['id'] for p in (d['projects'] if isinstance(d, dict) else d) if p['name'] == '$NAME'), '')")"
if [ -z "$REF" ]; then
  ORG="$(sb orgs list -o json | json "(d['organizations'] if isinstance(d, dict) else d)[0]['id']")"
  echo "Creating $NAME in org $ORG ($REGION)"
  sb projects create "$NAME" --org-id "$ORG" --db-password="$DB_PASSWORD" --region "$REGION" -o json >/dev/null
  REF="$(sb projects list -o json | json "next(p['id'] for p in (d['projects'] if isinstance(d, dict) else d) if p['name'] == '$NAME')")"
fi
echo "Project ref: $REF"

echo -n "Waiting for the project to come up"
for _ in $(seq 1 90); do
  STATUS="$(sb projects list -o json | json "next(p['status'] for p in (d['projects'] if isinstance(d, dict) else d) if p['id'] == '$REF')")"
  [ "$STATUS" = "ACTIVE_HEALTHY" ] && break
  echo -n "."; sleep 10
done
echo " $STATUS"

sb link --project-ref "$REF" --password "$DB_PASSWORD"
sb db push --password "$DB_PASSWORD" --yes

# Demo accounts are provisioned by the seed, so public sign-up stays off.
curl -sf -X PATCH "https://api.supabase.com/v1/projects/$REF/config/auth" \
  -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" -H "Content-Type: application/json" \
  -d '{"disable_signup": true}' >/dev/null && echo "Public sign-up disabled"

KEYS="$(sb projects api-keys --project-ref "$REF" --reveal -o json)"
pick() {  # pick FIELD VALUE -> api_key of the first key whose FIELD equals VALUE
  echo "$KEYS" | python3 -c "
import json, sys
d = json.load(sys.stdin)
if isinstance(d, dict):
    d = next((v for v in d.values() if isinstance(v, list)), [])
print(next((k['api_key'] for k in d if k.get(sys.argv[1]) == sys.argv[2] and k.get('api_key')), ''))
" "$1" "$2"
}
ANON="$(pick name anon)"; [ -n "$ANON" ] || ANON="$(pick type publishable)"
SERVICE="$(pick name service_role)"; [ -n "$SERVICE" ] || SERVICE="$(pick type secret)"
URL="https://$REF.supabase.co"

mkdir -p config
printf '{\n  "SUPABASE_URL": "%s",\n  "SUPABASE_ANON_KEY": "%s"\n}\n' "$URL" "$ANON" >config/hosted.json
echo "Wrote config/hosted.json"

"$PY" -I tool/seed_demo.py --url "$URL" --anon-key "$ANON" --service-key "$SERVICE"
echo "Done. Build with: flutter build apk --release --dart-define-from-file=config/hosted.json"
