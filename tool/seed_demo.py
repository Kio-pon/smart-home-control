"""Provision demo accounts and sample data through the public API.

Creates the accounts with the Auth admin API, then signs in as each person and
calls the same database functions the app calls, so seeding also exercises
access checks and transactions. Works against the local stack or a hosted
Supabase project. Standard library only.

    python tool/seed_demo.py --url URL --anon-key KEY --service-key KEY
"""
import argparse
import json
import sys
import urllib.error
import urllib.request
import uuid

PASSWORD = "Demo@1234"
PEOPLE = {
    "amina": "Amina",
    "sara": "Sara",
    "omar": "Omar",
    "bilal": "Bilal",
}


class Api:
    def __init__(self, url, anon_key, service_key):
        self.url, self.anon, self.service = url.rstrip("/"), anon_key, service_key
        self.tokens = {}

    def call(self, method, path, body=None, token=None, key=None):
        key = key or self.anon
        headers = {"apikey": key, "Content-Type": "application/json"}
        # Legacy keys are JWTs and double as the bearer. The newer sb_ keys
        # are not JWTs and only go in the apikey header.
        bearer = token or (key if key.startswith("eyJ") else None)
        if bearer:
            headers["Authorization"] = f"Bearer {bearer}"
        req = urllib.request.Request(
            self.url + path,
            method=method,
            data=None if body is None else json.dumps(body).encode(),
            headers=headers,
        )
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else None
        except urllib.error.HTTPError as e:
            raise RuntimeError(f"{method} {path} -> {e.code}: {e.read().decode()}") from None

    def create_user(self, handle):
        try:
            self.call("POST", "/auth/v1/admin/users", {
                "email": f"{handle}@example.com",
                "password": PASSWORD,
                "email_confirm": True,
                "user_metadata": {"display_name": PEOPLE[handle]},
            }, key=self.service)
            print(f"  account {handle}@example.com")
        except RuntimeError as e:
            if "already" not in str(e):
                raise
            print(f"  account {handle}@example.com exists")

    def sign_in(self, handle):
        if handle not in self.tokens:
            out = self.call("POST", "/auth/v1/token?grant_type=password",
                            {"email": f"{handle}@example.com", "password": PASSWORD})
            self.tokens[handle] = out["access_token"]
        return self.tokens[handle]

    def rpc(self, who, fn, **args):
        return self.call("POST", f"/rest/v1/rpc/{fn}", args, token=self.sign_in(who))

    def get(self, who, path):
        return self.call("GET", f"/rest/v1/{path}", token=self.sign_in(who))


def build_home(api, admin, home_name, layout, members, grants=()):
    """grants: (handle, room name) pairs. A General member uses only granted rooms."""
    home = api.rpc(admin, "create_home", p_name=home_name)
    for handle, level in members:
        api.rpc(admin, "add_member", p_home_id=home, p_email=f"{handle}@example.com",
                p_access_level=level)
    appliances, rooms = {}, {}
    for room_name, board_name, code, labels, items, unassigned in layout:
        room = rooms[room_name] = api.rpc(admin, "save_room", p_home_id=home, p_room_id=None,
                                          p_name=room_name)
        board = api.rpc(admin, "register_switchboard", p_room_id=room, p_hardware_code=code,
                        p_name=board_name, p_switch_count=len(labels))
        for channel, label in enumerate(labels, start=1):
            enabled = label != "Spare"
            if label != f"S{channel}" or not enabled:
                api.rpc(admin, "update_switch", p_board_id=board, p_channel_no=channel,
                        p_label=label, p_is_enabled=enabled)
        for channel, (name, kind) in items.items():
            appliances[name] = api.rpc(admin, "save_appliance", p_appliance_id=None, p_room_id=room,
                                       p_name=name, p_type=kind, p_board_id=board,
                                       p_channel_no=channel)
        for name, kind in unassigned:
            appliances[name] = api.rpc(admin, "save_appliance", p_appliance_id=None, p_room_id=room,
                                       p_name=name, p_type=kind, p_board_id=None, p_channel_no=None)
        print(f"  {home_name} / {room_name}: {board_name} ({code}), {len(labels)} switches")
    for handle in {h for h, _ in grants}:
        user = api.get(admin, f"users?select=user_id&email=eq.{handle}@example.com")[0]["user_id"]
        api.rpc(admin, "set_room_access", p_home_id=home, p_user_id=user,
                p_room_ids=[rooms[r] for h, r in grants if h == handle])
        print(f"  {handle} may use: {', '.join(r for h, r in grants if h == handle)}")
    return home, appliances


def toggle(api, who, appliance, state):
    """Switch an appliance ON or OFF (logs directly in control_requests)."""
    return api.rpc(who, "request_appliance", p_appliance_id=appliance, p_state=state)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--anon-key", required=True)
    ap.add_argument("--service-key", required=True)
    args = ap.parse_args()
    api = Api(args.url, args.anon_key, args.service_key)

    print("Demo accounts (password %s)" % PASSWORD)
    for handle in PEOPLE:
        api.create_user(handle)

    if api.get("amina", "home_members?select=home_id&limit=1"):
        print("Demo data already present. Nothing to do.")
        return

    print("Homes")
    _, a = build_home(api, "amina", "Demo Home", [
        ("Living Room", "Main Board", "DEMO-01", ["S1", "S2", "S3", "S4"],
         {1: ("Ceiling Light", "LIGHT"), 2: ("Fan", "FAN"), 3: ("TV Socket", "SOCKET"),
          4: ("Lamp", "LIGHT")}, []),
        ("Kitchen", "Counter Board", "KIT-01", ["S1", "S2", "S3"],
         {1: ("Exhaust Fan", "FAN"), 2: ("Kettle Socket", "SOCKET")}, [("Toaster", "SOCKET")]),
        ("Bedroom", "Bedside Board", "BED-01", ["S1", "S2", "Spare"],
         {1: ("Air Conditioner", "AC"), 2: ("Bedside Lamp", "LIGHT")}, []),
    ], [("sara", "POWER"), ("omar", "GENERAL")], grants=[("omar", "Living Room")])
    _, g = build_home(api, "sara", "Garden Home", [
        ("Patio", "Patio Board", "GAR-01", ["S1", "S2"],
         {1: ("Patio Lights", "LIGHT"), 2: ("Fountain Pump", "OTHER")}, []),
    ], [("amina", "GENERAL")], grants=[("amina", "Patio")])

    print("Activity")
    toggle(api, "amina", a["Ceiling Light"], "ON")
    toggle(api, "amina", a["Fan"], "ON")
    toggle(api, "amina", a["Lamp"], "ON")
    toggle(api, "omar", a["TV Socket"], "ON")
    toggle(api, "omar", a["TV Socket"], "OFF")
    toggle(api, "sara", a["Exhaust Fan"], "ON")
    toggle(api, "sara", a["Kettle Socket"], "ON")
    toggle(api, "amina", a["Air Conditioner"], "ON")
    toggle(api, "sara", a["Air Conditioner"], "OFF")
    toggle(api, "sara", g["Patio Lights"], "ON")
    print("  %d log rows" % len(api.get("amina", "activity_log?select=request_id")))
    print("Done.")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as e:
        sys.exit(f"seed failed: {e}")
