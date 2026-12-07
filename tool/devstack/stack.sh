#!/usr/bin/env bash
# Local stand-in for a Supabase project, without Docker:
#   Postgres 16 :54322   Supabase Auth :54332   PostgREST :54333
#   gateway     :54321   (same URL layout as Supabase: /auth/v1, /rest/v1)
#
# Usage: tool/devstack/stack.sh setup|start|stop|reset|migrate|seed|status|psql|keys
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CACHE="${SMART_HOME_CACHE:-$HOME/.cache/smart-home-cs355}"
PGDATA="$CACHE/pgdata"
LOGS="$CACHE/logs"
RUN="$CACHE/run"
PY="$CACHE/venv/bin/python"
PG_PORT=54322 GW_PORT=54321 AUTH_PORT=54332 REST_PORT=54333
JWT_SECRET="super-secret-jwt-token-with-at-least-32-characters-long"
POSTGREST_VERSION=v16.5
AUTH_VERSION=v2.197.0

pgbin() { echo "$("$PY" -c 'import pgserver,os;print(os.path.dirname(pgserver.__file__))')/pginstall/bin"; }
psql_su() { "$(pgbin)/psql" -h 127.0.0.1 -p $PG_PORT -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }

jwt() {  # jwt ROLE -> HS256 token signed with the local secret
  "$PY" - "$1" "$JWT_SECRET" <<'EOF'
import base64, hashlib, hmac, json, sys
b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=")
head = b64(json.dumps({"alg": "HS256", "typ": "JWT"}).encode())
body = b64(json.dumps({"iss": "supabase-demo", "role": sys.argv[1], "exp": 1983812996}).encode())
sig = b64(hmac.new(sys.argv[2].encode(), head + b"." + body, hashlib.sha256).digest())
print((head + b"." + body + b"." + sig).decode())
EOF
}

setup() {
  mkdir -p "$CACHE/bin" "$LOGS" "$RUN"
  [ -x "$PY" ] || { python3.12 -m venv "$CACHE/venv" && "$CACHE/venv/bin/pip" install -q pgserver "psycopg[binary]"; }
  if [ ! -x "$CACHE/bin/postgrest" ]; then
    local d; d="$(mktemp -d)"
    gh release download $POSTGREST_VERSION -R PostgREST/postgrest -p "postgrest-$POSTGREST_VERSION-linux-static-x86-64.tar.xz" -D "$d"
    tar -xJf "$d"/*.tar.xz -C "$CACHE/bin" postgrest && rm -rf "$d"
  fi
  if [ ! -x "$CACHE/bin/auth" ]; then
    local d; d="$(mktemp -d)"
    gh release download $AUTH_VERSION -R supabase/auth -p "auth-$AUTH_VERSION-amd64.tar.xz" -D "$d"
    tar -xJf "$d"/*.tar.xz -C "$d" && mv "$d/auth" "$CACHE/bin/" && rm -rf "$CACHE/auth-migrations" \
      && mv "$d/migrations" "$CACHE/auth-migrations" && rm -rf "$d"
  fi
}

auth_env() {  # exports Supabase Auth settings; call inside a subshell
  export GOTRUE_API_HOST=127.0.0.1 PORT=$AUTH_PORT \
    API_EXTERNAL_URL="http://localhost:$GW_PORT/auth/v1" \
    GOTRUE_SITE_URL="http://localhost:8080" \
    GOTRUE_DB_DRIVER=postgres \
    DATABASE_URL="postgres://supabase_auth_admin:postgres@127.0.0.1:$PG_PORT/postgres?sslmode=disable" \
    GOTRUE_DB_MIGRATIONS_PATH="$CACHE/auth-migrations" \
    GOTRUE_JWT_SECRET="$JWT_SECRET" GOTRUE_JWT_EXP=3600 GOTRUE_JWT_AUD=authenticated \
    GOTRUE_JWT_DEFAULT_GROUP_NAME=authenticated GOTRUE_JWT_ADMIN_ROLES=service_role \
    GOTRUE_DISABLE_SIGNUP=false GOTRUE_EXTERNAL_EMAIL_ENABLED=true GOTRUE_MAILER_AUTOCONFIRM=true \
    GOTRUE_LOG_LEVEL=warn
}

migrate() {
  for f in "$ROOT"/supabase/migrations/*.sql; do
    local v; v="$(basename "$f" .sql)"
    if [ -z "$(psql_su -tA -c "select 1 from devstack.applied_migrations where version = '$v'")" ]; then
      echo "applying $v"
      psql_su -1 -f "$f" -c "insert into devstack.applied_migrations (version) values ('$v')"
    fi
  done
  psql_su -c "notify pgrst, 'reload schema'"
}

running() { [ -f "$RUN/$1.pid" ] && kill -0 "$(cat "$RUN/$1.pid")" 2>/dev/null; }

spawn() {  # spawn NAME CMD... : start in background, remember the pid
  local name=$1; shift
  running "$name" && return 0
  nohup "$@" >"$LOGS/$name.log" 2>&1 &
  echo $! >"$RUN/$name.pid"
}

wait_http() {
  for _ in $(seq 1 50); do curl -s -o /dev/null "$1" && return 0; sleep 0.2; done
  echo "timed out waiting for $1" >&2; return 1
}

write_config() {
  mkdir -p "$ROOT/config"
  printf '{\n  "SUPABASE_URL": "http://localhost:%s",\n  "SUPABASE_ANON_KEY": "%s"\n}\n' \
    $GW_PORT "$(jwt anon)" >"$ROOT/config/local.json"
  local ip; ip="$(hostname -I | awk '{print $1}')"
  printf '{\n  "SUPABASE_URL": "http://%s:%s",\n  "SUPABASE_ANON_KEY": "%s"\n}\n' \
    "$ip" $GW_PORT "$(jwt anon)" >"$ROOT/config/lan.json"
}

start() {
  setup
  local fresh=0
  if [ ! -f "$PGDATA/PG_VERSION" ]; then
    fresh=1
    "$(pgbin)/initdb" -D "$PGDATA" -U postgres --auth=trust -E UTF8 --locale=C.UTF-8 >"$LOGS/initdb.log"
  fi
  if ! "$(pgbin)/pg_ctl" -D "$PGDATA" status >/dev/null 2>&1; then
    "$(pgbin)/pg_ctl" -D "$PGDATA" -l "$LOGS/postgres.log" -w \
      -o "-p $PG_PORT -k $RUN -c listen_addresses=127.0.0.1 -c timezone=UTC" start >/dev/null
  fi
  if [ $fresh = 1 ]; then
    psql_su -f "$ROOT/tool/devstack/bootstrap.sql"
    (auth_env; "$CACHE/bin/auth" migrate) >"$LOGS/auth-migrate.log" 2>&1
  fi
  migrate
  (auth_env; spawn auth "$CACHE/bin/auth" serve)
  spawn postgrest env PGRST_DB_URI="postgres://authenticator:postgres@127.0.0.1:$PG_PORT/postgres" \
    PGRST_DB_SCHEMAS=public PGRST_DB_ANON_ROLE=anon PGRST_JWT_SECRET="$JWT_SECRET" \
    PGRST_SERVER_HOST=127.0.0.1 PGRST_SERVER_PORT=$REST_PORT PGRST_LOG_LEVEL=warn \
    "$CACHE/bin/postgrest"
  spawn gateway "$PY" "$ROOT/tool/devstack/gateway.py" $GW_PORT $AUTH_PORT $REST_PORT "$LOGS/sql.log"
  wait_http "http://127.0.0.1:$AUTH_PORT/health"
  wait_http "http://127.0.0.1:$REST_PORT/"
  wait_http "http://127.0.0.1:$GW_PORT/auth/v1/health"
  write_config
  [ $fresh = 1 ] && seed
  status
}

seed() {
  "$PY" -I "$ROOT/tool/seed_demo.py" --url "http://localhost:$GW_PORT" \
    --anon-key "$(jwt anon)" --service-key "$(jwt service_role)"
}

stop() {
  for n in gateway postgrest auth; do
    running $n && kill "$(cat "$RUN/$n.pid")" && rm -f "$RUN/$n.pid"
  done
  "$(pgbin)/pg_ctl" -D "$PGDATA" status >/dev/null 2>&1 && "$(pgbin)/pg_ctl" -D "$PGDATA" -m fast stop >/dev/null
  echo "stopped"
}

status() {
  for n in auth postgrest gateway; do running $n && echo "$n: up" || echo "$n: down"; done
  "$(pgbin)/pg_ctl" -D "$PGDATA" status >/dev/null 2>&1 && echo "postgres: up" || echo "postgres: down"
  echo "API: http://localhost:$GW_PORT   (LAN: http://$(hostname -I | awk '{print $1}'):$GW_PORT)"
}

case "${1:-}" in
  setup) setup ;;
  start) start ;;
  stop) stop ;;
  reset) stop || true; rm -rf "$PGDATA"; start ;;
  migrate) migrate ;;
  seed) seed ;;
  status) status ;;
  psql) shift; psql_su "$@" ;;
  keys) echo "anon:         $(jwt anon)"; echo "service_role: $(jwt service_role)" ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac
