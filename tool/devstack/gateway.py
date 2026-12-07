"""Local stand-in for the Supabase API gateway.

Routes /auth/v1/* to Supabase Auth and /rest/v1/* to PostgREST, and adds the
CORS headers the Flutter web build needs. Standard library only.

    python gateway.py PORT AUTH_PORT REST_PORT [SQL_LOG]

With SQL_LOG, every app request is written as the full SQL it runs (with full
JOINs, INSERTs, UPDATEs, and DELETEs) so `tool/demo.sh sql` shows each button
press live in plain SQL.
"""
import base64
import http.client
import json
import sys
import threading
import time
from urllib.parse import parse_qsl, unquote, urlsplit
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT, AUTH_PORT, REST_PORT = (int(a) for a in sys.argv[1:4])
SQL_LOG = sys.argv[4] if len(sys.argv) > 4 else None
ROUTES = {"/auth/v1": AUTH_PORT, "/rest/v1": REST_PORT}
HOP_BY_HOP = {"connection", "keep-alive", "transfer-encoding", "upgrade", "host", "content-length"}
CORS = {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD",
    "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, "
    "prefer, accept-profile, content-profile, range, x-supabase-api-version, x-retry-count",
    "Access-Control-Expose-Headers": "content-range, x-supabase-api-version, x-total-count",
    "Access-Control-Max-Age": "86400",
}


class Gateway(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s %s\n" % (self.command, self.path))

    def do_OPTIONS(self):
        self.send_response(204)
        for k, v in CORS.items():
            self.send_header(k, v)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def forward(self):
        prefix = next((p for p in ROUTES if self.path.startswith(p)), None)
        if prefix is None:
            body = b'{"message":"no route"}'
            self.send_response(404)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            for k, v in CORS.items():
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)
            return
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP_BY_HOP}
        upstream = http.client.HTTPConnection("127.0.0.1", ROUTES[prefix], timeout=30)
        upstream.request(self.command, self.path[len(prefix):] or "/", body, headers)
        resp = upstream.getresponse()
        data = resp.read()
        self.send_response(resp.status, resp.reason)
        for k, v in resp.getheaders():
            if k.lower() not in HOP_BY_HOP and not k.lower().startswith("access-control-"):
                self.send_header(k, v)
        for k, v in CORS.items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)
        upstream.close()
        if SQL_LOG:
            try:
                log_sql(self.command, self.path, self.headers, body, resp.status, data)
            except Exception as e:
                write(f"{DIM}{self.command} {self.path}  (not translated: {e}){RESET}")

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = forward


# ---- Live SQL log ---------------------------------------------------------

DIM, BOLD, RESET = "\033[2m", "\033[1m", "\033[0m"
CYAN, GREEN, RED, YELLOW = "\033[36m", "\033[32m", "\033[31m", "\033[33m"

KEYS = {
    frozenset(("home_members", "homes")): ["home_id"],
    frozenset(("home_members", "users")): ["user_id"],
    frozenset(("rooms", "switchboards")): ["room_id"],
    frozenset(("rooms", "appliances")): ["room_id"],
    frozenset(("switchboards", "switches")): ["board_id"],
    frozenset(("switches", "appliance_assignments")): ["board_id", "channel_no"],
    frozenset(("appliances", "appliance_assignments")): ["appliance_id"],
}

POLLED = {"get_room_panel"}
_seen: dict[str, float] = {}
_last_write: float = 0.0
_lock = threading.Lock()


def write(text: str) -> None:
    with _lock, open(SQL_LOG, "a") as f:
        f.write(text + "\n")


def who(headers) -> str:
    try:
        payload = headers.get("Authorization", "").split(" ")[1].split(".")[1]
        claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
        return claims.get("email") or "not signed in"
    except Exception:
        return "not signed in"


def lit(v) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, list):
        return "ARRAY[" + ", ".join(lit(x) for x in v) + "]"
    v = str(v)
    return v if v.lstrip("-").isdigit() else "'" + v.replace("'", "''") + "'"


def split_top(s: str) -> list[str]:
    out, depth, cur = [], 0, ""
    for ch in s:
        if ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
            continue
        depth += ch == "("
        depth -= ch == ")"
        cur += ch
    return out + [cur.strip()] if cur.strip() else out


def cond(where: str, op_val: str) -> str:
    op, _, val = op_val.partition(".")
    if op == "is":
        return f"{where} IS {val.upper()}"
    if op == "in":
        return f"{where} IN ({', '.join(lit(x) for x in val.strip('()').split(','))})"
    sym = {"eq": "=", "neq": "<>", "gt": ">", "gte": ">=", "lt": "<", "lte": "<="}[op]
    return f"{where} {sym} {lit(val)}"


def activity_log_sql(query: str) -> str:
    """Expand the activity_log view into its full SELECT with all JOINs."""
    params = parse_qsl(query, keep_blank_values=True)
    col_map = {
        "home_id": "rm.home_id",
        "room_id": "r.room_id",
        "actor_user_id": "r.actor_user_id",
        "requested_state": "r.requested_state",
        "request_id": "r.request_id",
        "requested_at": "r.requested_at",
    }
    where = []
    limit = None
    for k, v in params:
        if k == "limit":
            limit = v
        elif k not in ("select", "order", "offset"):
            where.append(cond(col_map.get(k, f"r.{k}"), v))
    lines = [
        "SELECT r.request_id, u.display_name AS actor, rm.name AS room,",
        "       b.name AS board, s.label AS switch, ap.name AS appliance,",
        "       r.requested_state, r.requested_at",
        "  FROM control_requests r",
        "  LEFT JOIN users u ON u.user_id = r.actor_user_id",
        "  JOIN rooms rm ON rm.room_id = r.room_id",
        "  JOIN switches s ON s.board_id = r.board_id AND s.channel_no = r.channel_no",
        "  JOIN switchboards b ON b.board_id = r.board_id",
        "  LEFT JOIN appliance_assignments aa ON aa.board_id = r.board_id AND aa.channel_no = r.channel_no",
        "  LEFT JOIN appliances ap ON ap.appliance_id = aa.appliance_id",
    ]
    if where:
        lines.append("  WHERE " + "\n    AND ".join(where))
    lines.append("  ORDER BY r.requested_at DESC, r.request_id DESC")
    if limit:
        lines.append(f"  LIMIT {limit}")
    return "\n".join(lines) + ";"


def select_sql(table: str, query: str) -> str:
    if table == "activity_log":
        return activity_log_sql(query)
    params = parse_qsl(query, keep_blank_values=True)
    q = dict(params)
    filters: dict[str, list[str]] = {}
    for k, v in params:
        if k not in ("select", "order", "limit", "offset"):
            t, _, c = k.rpartition(".")
            filters.setdefault(t or table, []).append(cond(f"{t or table}.{c}", v))
    cols, joins = [], []

    def walk(parent: str, items: list[str]) -> None:
        for item in items:
            if "(" not in item:
                cols.append(f"{parent}.{item}" if item != "*" else f"{parent}.*")
                continue
            name, inner = item.split("(", 1)
            inner = inner[:-1]
            name = name.split(":")[-1]
            kind = "JOIN" if name.endswith("!inner") else "LEFT JOIN"
            name = name.split("!")[0]
            on = " AND ".join(f"{name}.{k} = {parent}.{k}" for k in KEYS[frozenset((parent, name))])
            if inner.strip() == "count":
                extra = "".join(f" AND {c}" for c in filters.pop(name, []))
                cols.append(f"(SELECT count(*) FROM {name} WHERE {on}{extra}) AS {name}_count")
                continue
            extra = "" if kind == "JOIN" else "".join(f" AND {c}" for c in filters.pop(name, []))
            joins.append(f"  {kind} {name} ON {on}{extra}")
            walk(name, split_top(inner))

    walk(table, split_top(q.get("select", "*")))
    sep = ",\n       " if len(", ".join(cols)) > 70 else ", "
    sql = [f"SELECT {sep.join(cols)}", f"  FROM {table}", *joins]
    where = [c for cs in filters.values() for c in cs]
    if where:
        sql.append("  WHERE " + "\n    AND ".join(where))
    if "order" in q:
        parts = []
        for o in q["order"].split(","):
            col, *mods = o.split(".")
            parts.append(" ".join([f"{table}.{col}"] + [m.upper() for m in mods if not m.startswith("nulls")]))
        sql.append("  ORDER BY " + ", ".join(parts))
    if "limit" in q:
        sql.append(f"  LIMIT {q['limit']}")
    return "\n".join(sql) + ";"


def describe_read(table: str, query: str) -> tuple[str, str]:
    """Return a simple title and plain note for a GET read."""
    q = unquote(query)
    if table == "users":
        return ("Load user profile", "Gets the logged in user's name and email from users.")
    if table == "home_members":
        if "homes(" in q:
            return ("Load my homes", "Joins home_members and homes to show the homes you belong to.")
        if "users(" in q:
            return ("Load home members", "Joins home_members and users to list everyone in this home and their role.")
        return ("Check home membership", "Reads your role from home_members.")
    if table == "room_access":
        return ("Load room permissions", "Checks room_access to see which rooms a General user can use.")
    if table == "rooms":
        return ("Load rooms", "Gets all rooms in this home with their switchboard and appliance counts.")
    if table == "switchboards":
        return ("Load switchboards", "Joins switchboards with rooms and counts how many switches each board has.")
    if table == "switches":
        return ("Load switches", "Gets all switches on the board and checks which ones have an appliance.")
    if table == "appliances":
        return ("Load appliances", "Joins appliances with rooms, assignments, switches, and switchboards.")
    if table == "activity_log":
        return ("Load activity log", "Joins control_requests with users, rooms, switches, boards, and appliances.")
    return (f"Read {table}", f"Reads rows from {table}.")


def expand_rpc(fn: str, args: dict) -> tuple[str, str, str]:
    """Return (title, simple note, full SQL) for each database function."""
    a = args
    if fn == "get_room_panel":
        rid = lit(a.get("p_room_id"))
        sql = (
            "SELECT b.board_id, b.name AS board_name, b.hardware_code,\n"
            "       s.channel_no, s.label, s.is_enabled, s.last_confirmed_state,\n"
            "       ap.appliance_id, ap.name AS appliance_name, ap.type\n"
            "  FROM switchboards b\n"
            "  JOIN switches s ON s.board_id = b.board_id\n"
            "  LEFT JOIN appliance_assignments aa\n"
            "    ON aa.board_id = s.board_id AND aa.channel_no = s.channel_no\n"
            "  LEFT JOIN appliances ap ON ap.appliance_id = aa.appliance_id\n"
            f"  WHERE b.room_id = {rid}\n"
            "  ORDER BY b.name, b.board_id, s.channel_no;"
        )
        return ("Load room appliances", "Joins switchboards, switches, assignments, and appliances for this room.", sql)

    if fn == "request_appliance":
        aid = lit(a.get("p_appliance_id"))
        st = lit(a.get("p_state"))
        sql = (
            "SELECT ap.room_id, aa.board_id, aa.channel_no, s.is_enabled\n"
            "  FROM appliances ap\n"
            "  JOIN appliance_assignments aa ON aa.appliance_id = ap.appliance_id\n"
            "  JOIN switches s ON s.board_id = aa.board_id AND s.channel_no = aa.channel_no\n"
            f"  WHERE ap.appliance_id = {aid};\n\n"
            "INSERT INTO control_requests (actor_user_id, room_id, board_id, channel_no, requested_state)\n"
            f"  VALUES (current_user_id, room_id, board_id, channel_no, {st});\n\n"
            f"UPDATE switches SET last_confirmed_state = {st}, last_confirmed_at = now()\n"
            "  WHERE board_id = board_id AND channel_no = channel_no;"
        )
        return ("Turn appliance ON / OFF", "Finds the switch, saves the log in control_requests, and updates the switch state.", sql)

    if fn == "create_home":
        name = lit(a.get("p_name"))
        sql = (
            f"INSERT INTO homes (name) VALUES ({name}) RETURNING home_id;\n"
            "INSERT INTO home_members (home_id, user_id, access_level)\n"
            "  VALUES (new_home_id, current_user_id, 'ADMIN');"
        )
        return ("Create home", "Adds a new home and makes you its Admin.", sql)

    if fn == "rename_home":
        sql = f"UPDATE homes SET name = {lit(a.get('p_name'))} WHERE home_id = {lit(a.get('p_home_id'))};"
        return ("Rename home", "Updates the home name in homes.", sql)

    if fn == "add_member":
        sql = (
            f"SELECT user_id FROM users WHERE email = {lit(a.get('p_email'))};\n"
            "INSERT INTO home_members (home_id, user_id, access_level)\n"
            f"  VALUES ({lit(a.get('p_home_id'))}, found_user_id, {lit(a.get('p_access_level'))});"
        )
        return ("Add member", "Looks up the user by email and adds them to home_members.", sql)

    if fn == "set_member_access":
        sql = (
            f"UPDATE home_members SET access_level = {lit(a.get('p_access_level'))}\n"
            f"  WHERE home_id = {lit(a.get('p_home_id'))} AND user_id = {lit(a.get('p_user_id'))};"
        )
        return ("Change member role", "Updates the member's role. Trigger stops demoting the last Admin.", sql)

    if fn == "remove_member":
        sql = (
            "DELETE FROM home_members\n"
            f"  WHERE home_id = {lit(a.get('p_home_id'))} AND user_id = {lit(a.get('p_user_id'))};"
        )
        return ("Remove member", "Removes the member from home_members. Trigger stops removing the last Admin.", sql)

    if fn == "set_room_access":
        sql = (
            "DELETE FROM room_access\n"
            f"  WHERE home_id = {lit(a.get('p_home_id'))} AND user_id = {lit(a.get('p_user_id'))};\n"
            "INSERT INTO room_access (home_id, user_id, room_id)\n"
            f"  VALUES ({lit(a.get('p_home_id'))}, {lit(a.get('p_user_id'))}, each room in {lit(a.get('p_room_ids'))});"
        )
        return ("Save room permissions", "Replaces which rooms this General member is allowed to use.", sql)

    if fn == "save_room":
        if a.get("p_room_id") is None:
            sql = f"INSERT INTO rooms (home_id, name) VALUES ({lit(a.get('p_home_id'))}, {lit(a.get('p_name'))});"
            return ("Add room", "Adds a new room to this home. Duplicate names in the same home are blocked.", sql)
        sql = (
            f"UPDATE rooms SET name = {lit(a.get('p_name'))}\n"
            f"  WHERE room_id = {lit(a.get('p_room_id'))} AND home_id = {lit(a.get('p_home_id'))};"
        )
        return ("Rename room", "Updates the room name.", sql)

    if fn == "delete_room":
        rid = lit(a.get("p_room_id"))
        sql = (
            f"DELETE FROM room_access WHERE room_id = {rid};\n"
            f"DELETE FROM rooms WHERE room_id = {rid};"
        )
        return ("Delete room", "Deletes the room if it has no boards, appliances, or past logs.", sql)

    if fn == "register_switchboard":
        n = lit(a.get("p_switch_count"))
        sql = (
            "INSERT INTO switchboards (room_id, hardware_code, name)\n"
            f"  VALUES ({lit(a.get('p_room_id'))}, {lit(a.get('p_hardware_code'))}, {lit(a.get('p_name'))}) RETURNING board_id;\n"
            "INSERT INTO switches (board_id, channel_no, label)\n"
            f"  SELECT new_board_id, n, 'S' || n FROM generate_series(1, {n}) AS n;"
        )
        return ("Add switchboard and switches", "Creates the switchboard and all its switch channels together.", sql)

    if fn == "delete_switchboard":
        bid = lit(a.get("p_board_id"))
        sql = (
            f"DELETE FROM switches WHERE board_id = {bid};\n"
            f"DELETE FROM switchboards WHERE board_id = {bid};"
        )
        return ("Delete switchboard", "Deletes the board and its switches if no appliances or logs depend on it.", sql)

    if fn == "update_switch":
        sql = (
            f"UPDATE switches SET label = {lit(a.get('p_label'))}, is_enabled = {lit(a.get('p_is_enabled'))}\n"
            f"  WHERE board_id = {lit(a.get('p_board_id'))} AND channel_no = {lit(a.get('p_channel_no'))};"
        )
        return ("Update switch", "Changes the switch label or enables / disables it.", sql)

    if fn == "add_switch":
        bid = lit(a.get("p_board_id"))
        sql = (
            f"SELECT COALESCE(MAX(channel_no), 0) + 1 AS next_channel FROM switches WHERE board_id = {bid};\n"
            f"INSERT INTO switches (board_id, channel_no, label)\n"
            f"  VALUES ({bid}, next_channel, 'S' || next_channel);"
        )
        return ("Add switch", "Adds the next switch channel to this switchboard.", sql)

    if fn == "delete_switch":
        sql = (
            "DELETE FROM switches\n"
            f"  WHERE board_id = {lit(a.get('p_board_id'))} AND channel_no = {lit(a.get('p_channel_no'))};"
        )
        return ("Delete switch", "Deletes the switch if it has no appliance or past logs.", sql)

    if fn == "save_appliance":
        if a.get("p_appliance_id") is None:
            sql = (
                "INSERT INTO appliances (room_id, name, type)\n"
                f"  VALUES ({lit(a.get('p_room_id'))}, {lit(a.get('p_name'))}, {lit(a.get('p_type'))}) RETURNING appliance_id;"
            )
            if a.get("p_board_id") is not None:
                sql += (
                    "\nINSERT INTO appliance_assignments (appliance_id, board_id, channel_no)\n"
                    f"  VALUES (new_appliance_id, {lit(a.get('p_board_id'))}, {lit(a.get('p_channel_no'))});"
                )
            return ("Add appliance", "Saves the new appliance and links it to the chosen switch in the same room.", sql)
        sql = (
            f"UPDATE appliances SET room_id = {lit(a.get('p_room_id'))}, name = {lit(a.get('p_name'))}, type = {lit(a.get('p_type'))}\n"
            f"  WHERE appliance_id = {lit(a.get('p_appliance_id'))};"
        )
        if a.get("p_board_id") is not None:
            sql += (
                f"\nDELETE FROM appliance_assignments WHERE appliance_id = {lit(a.get('p_appliance_id'))};\n"
                "INSERT INTO appliance_assignments (appliance_id, board_id, channel_no)\n"
                f"  VALUES ({lit(a.get('p_appliance_id'))}, {lit(a.get('p_board_id'))}, {lit(a.get('p_channel_no'))});"
            )
        return ("Update appliance", "Updates the appliance details and its switch assignment.", sql)

    if fn == "unassign_appliance":
        sql = f"DELETE FROM appliance_assignments WHERE appliance_id = {lit(a.get('p_appliance_id'))};"
        return ("Unassign appliance", "Unlinks the appliance so the switch becomes free.", sql)

    if fn == "delete_appliance":
        aid = lit(a.get("p_appliance_id"))
        sql = (
            f"DELETE FROM appliance_assignments WHERE appliance_id = {aid};\n"
            f"DELETE FROM appliances WHERE appliance_id = {aid};"
        )
        return ("Delete appliance", "Unlinks the switch and deletes the appliance.", sql)

    if fn == "delete_my_account":
        sql = (
            "DELETE FROM home_members WHERE user_id = current_user_id;\n"
            "DELETE FROM users WHERE user_id = current_user_id;\n"
            "DELETE FROM auth.users WHERE id = current_user_id;"
        )
        return ("Delete account", "Removes the user if they have no past switch history.", sql)

    sql = f"SELECT {fn}(" + ", ".join(f"{k} => {lit(v)}" for k, v in a.items()) + ");"
    return (f"Run {fn}", f"Calls database function {fn}.", sql)


def _flatten(row: dict) -> dict[str, str]:
    out: dict[str, str] = {}
    for k, v in row.items():
        if isinstance(v, dict):
            for sk, sv in v.items():
                out[f"{k}.{sk}" if sk in out else sk] = _short(sv)
        elif isinstance(v, list):
            if v and isinstance(v[0], dict) and list(v[0].keys()) == ["count"]:
                out[f"{k}_count"] = str(v[0]["count"])
            elif len(v) == 1 and isinstance(v[0], dict):
                for sk, sv in v[0].items():
                    if not isinstance(sv, (dict, list)):
                        out[sk] = _short(sv)
            else:
                out[k] = f"[{len(v)}]"
        else:
            out[k] = _short(v)
    return out


def _short(v) -> str:
    if v is None:
        return "NULL"
    s = str(v)
    # Shorten long timestamps / UUIDs so the table fits cleanly on one screen.
    if len(s) == 36 and s.count("-") == 4:
        return s[:8] + "..."
    if len(s) > 22:
        return s[:19] + "..."
    return s


def format_table(rows: list) -> str:
    if not rows or len(rows) > 6 or not isinstance(rows[0], dict):
        return ""
    flat = [_flatten(r) for r in rows]
    cols = list(flat[0].keys())[:6]
    widths = {c: max(len(c), *(len(r.get(c, "")) for r in flat)) for c in cols}
    header = "  | ".join(c.ljust(widths[c]) for c in cols)
    sep = "--+-".join("-" * widths[c] for c in cols)
    body = ["  | ".join(r.get(c, "").ljust(widths[c]) for c in cols) for r in flat]
    return "\n".join(["  " + header, "  " + sep, *("  " + line for line in body)])


def outcome(status: int, data: bytes, kind: str) -> str:
    try:
        body = json.loads(data or b"null")
    except ValueError:
        body = None
    if status >= 400:
        msg = body.get("message") or body.get("msg") or body.get("error_description") if isinstance(body, dict) else data[:120]
        return f"{RED}ERROR  {msg}{RESET}"
    if kind == "auth":
        return f"{GREEN}OK{RESET}"
    if kind == "read" and isinstance(body, dict):
        body = [body]
    if isinstance(body, list):
        summary = f"{GREEN}{len(body)} row{'s' * (len(body) != 1)}{RESET}"
        tbl = format_table(body)
        return summary + (f"\n\n{tbl}" if tbl else "")
    return f"{GREEN}OK{RESET}" + ("" if body is None else f"  returned {json.dumps(body)[:80]}")


def log_sql(method, path, headers, body, status, data) -> None:
    url = urlsplit(path)
    stamp = time.strftime("%H:%M:%S")
    user = who(headers)
    note = ""
    is_read = False
    if url.path.startswith("/auth/v1/"):
        q = dict(parse_qsl(url.query))
        args = json.loads(body or b"{}")
        if url.path == "/auth/v1/token" and q.get("grant_type") == "password":
            user, label = args.get("email", "?"), "Sign in"
            note = "Checks the email and password hash in auth.users."
            sql = (
                f"SELECT id, encrypted_password FROM auth.users\n"
                f"  WHERE email = {lit(args.get('email'))};"
            )
        elif url.path == "/auth/v1/signup":
            user, label = args.get("email", "?"), "Create account"
            name = (args.get("data") or {}).get("display_name")
            note = "Saves login in auth.users, then trigger copies the user into users."
            sql = (
                f"INSERT INTO auth.users (email, encrypted_password)\n"
                f"  VALUES ({lit(args.get('email'))}, <hashed>);\n"
                f"INSERT INTO users (user_id, email, display_name)\n"
                f"  VALUES (new.id, {lit(args.get('email'))}, {lit(name)});"
            )
        elif url.path == "/auth/v1/logout":
            label = "Sign out"
            note = "Signs the user out."
            sql = "-- signed out"
        else:
            return
    elif url.path.startswith("/rest/v1/rpc/"):
        fn = url.path.rsplit("/", 1)[1]
        args = json.loads(body or b"{}") or {}
        label, note, sql = expand_rpc(fn, args)
        if fn in POLLED:
            is_read = True
    elif url.path.startswith("/rest/v1/") and method == "GET":
        table = url.path.rsplit("/", 1)[1]
        label, note = describe_read(table, url.query)
        is_read = True
        sql = select_sql(table, url.query)
    else:
        return
    global _last_write
    now = time.time()
    if is_read:
        # Skip automatic background tab refreshes right after a write, and
        # skip repeated reads of the exact same screen query within 8 seconds.
        last = _seen.get(sql, 0.0)
        _seen[sql] = now
        if last > 0 and (now - _last_write < 1.5 or now - last < 8):
            return
    else:
        _last_write = now
    indented_sql = "\n".join("  " + line if line else "" for line in sql.splitlines())
    divider = f"{DIM}{'-' * 68}{RESET}"
    lines = [
        divider,
        f"{DIM}{stamp}{RESET}   {BOLD}{label}{RESET}   {CYAN}({user}){RESET}",
    ]
    if note:
        lines.extend(["", f"  {YELLOW}-- {note}{RESET}"])
    lines.extend(["", indented_sql])
    kind = "auth" if url.path.startswith("/auth/") else ("read" if method == "GET" else "rpc")
    lines.extend(["", f"  Result: {outcome(status, data, kind)}", ""])
    write("\n".join(lines) + "\n")


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", PORT), Gateway).serve_forever()
