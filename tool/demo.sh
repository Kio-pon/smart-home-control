#!/usr/bin/env bash
# One command for the demo: database, app window, and the SQL.
#
#   tool/demo.sh            start the database and open the app
#   tool/demo.sh fresh      same, but wipe and reseed the demo data first
#   tool/demo.sh sql        live log: every button press as the SQL it runs
#   tool/demo.sh queries    run the SQL behind each screen against the live data
#   tool/demo.sh tests      run the 48 database tests (they add rows; run fresh after)
#   tool/demo.sh phone      print the address to type into the phone app
#   tool/demo.sh stop       stop the web server and the database
set -euo pipefail
cd "$(dirname "$0")/.."

STACK=tool/devstack/stack.sh
PORT=8080
URL="http://127.0.0.1:$PORT/"
PIDFILE="$HOME/.cache/smart-home-cs355/web.pid"
QUERIES=tool/final_demo_queries.sql
SQLLOG="$HOME/.cache/smart-home-cs355/logs/sql.log"

serve() {
  if ss -ltn "sport = :$PORT" | grep -q LISTEN; then return; fi
  if [ ! -f build/web/index.html ]; then
    echo "No web build. Run: flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/local.json" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$PIDFILE")"
  nohup python3 -m http.server "$PORT" --bind 127.0.0.1 --directory build/web >/dev/null 2>&1 &
  echo $! > "$PIDFILE"
  sleep 0.5
}

open_app() {
  # A phone-sized window with no browser chrome. Falls back to a normal tab.
  for b in google-chrome chromium chromium-browser brave-browser; do
    if command -v "$b" >/dev/null; then
      nohup "$b" --app="$URL" --window-size=430,920 \
        --user-data-dir="$HOME/.cache/smart-home-cs355/browser" >/dev/null 2>&1 &
      return
    fi
  done
  xdg-open "$URL" >/dev/null 2>&1 &
}

lan_ip() {
  ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1;i<NF;i++) if ($i=="src") print $(i+1)}'
}

case "${1:-start}" in
  start|fresh)
    if [ "${1:-start}" = fresh ]; then $STACK reset; else $STACK start; fi
    serve
    : >"$SQLLOG"
    # The live SQL log opens in its own terminal, to sit beside the app window.
    if command -v konsole >/dev/null; then
      nohup konsole --hide-menubar -p tabtitle="Live SQL" -e bash "$(pwd)/tool/demo.sh" sql >/dev/null 2>&1 &
    fi
    open_app
    echo
    echo "App:      $URL"
    echo "Accounts: amina, sara, omar, bilal @example.com  (password in README)"
    echo "SQL:      tool/demo.sh queries"
    ;;
  sql)
    echo "Live SQL. Press buttons in the app. Ctrl+C to close."
    echo
    tail -n 0 -F "$SQLLOG"
    ;;
  queries)
    # -a prints each statement before its result. PAGER=cat stops the (END) pager.
    PAGER=cat $STACK psql -a -f "$QUERIES"
    ;;
  tests)
    "$HOME/.cache/smart-home-cs355/venv/bin/python" tool/db_tests.py
    ;;
  phone)
    ip=$(lan_ip)
    echo "On the phone's sign-in screen, tap Change next to Server and enter:"
    echo "  ${ip:-<no network>}"
    echo "Phone and laptop must share a network. A laptop hotspot is usually 10.42.0.1."
    ;;
  stop)
    [ -f "$PIDFILE" ] && kill "$(cat "$PIDFILE")" 2>/dev/null || true
    rm -f "$PIDFILE"
    $STACK stop
    ;;
  *)
    sed -n '2,11p' "$0"
    exit 1
    ;;
esac
