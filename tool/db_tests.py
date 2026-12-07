"""Database tests for the Smart Home Control System.

Copies the local database into a scratch database, then checks the rules
promised in the proposal: rejected access, duplicate assignments, transaction
rollback, concurrent requests, retries, missing acknowledgments, and
append-only logs. Each check runs as a real user through the same roles and
JWT claims that PostgREST uses.

    tool/devstack/stack.sh start
    ~/.cache/smart-home-cs355/venv/bin/python tool/db_tests.py
"""
import json
import os
import subprocess
import sys
import threading
import uuid

import psycopg
import pgserver

PG = "host=127.0.0.1 port=54322 user=postgres"
TEST_DB = "smart_home_test"
BIN = os.path.join(os.path.dirname(pgserver.__file__), "pginstall", "bin")

passed, failed = 0, []


def make_test_db():
    with psycopg.connect(PG + " dbname=postgres", autocommit=True) as c:
        c.execute(f"drop database if exists {TEST_DB}")
        c.execute(f"create database {TEST_DB}")
    dump = subprocess.run([f"{BIN}/pg_dump", "-h", "127.0.0.1", "-p", "54322", "-U", "postgres",
                           "postgres"], check=True, capture_output=True).stdout
    subprocess.run([f"{BIN}/psql", "-q", "-h", "127.0.0.1", "-p", "54322", "-U", "postgres",
                    "-v", "ON_ERROR_STOP=1", TEST_DB], input=dump, check=True, capture_output=True)


def connect():
    return psycopg.connect(PG + f" dbname={TEST_DB}", autocommit=True)


su = None
ids = {}


def as_user(conn, who):
    """Switch a connection to the authenticated role with this user's claims."""
    conn.execute("reset role")
    if who is None:
        conn.execute("set role anon")
        conn.execute("select set_config('request.jwt.claims', '', false)")
        return conn
    conn.execute("select set_config('request.jwt.claims', %s, false)",
                 [json.dumps({"sub": str(ids[who]), "role": "authenticated"})])
    conn.execute("set role authenticated")
    return conn


def one(conn, sql, args=()):
    return conn.execute(sql, args).fetchone()[0]


def check(name, fn):
    global passed
    try:
        fn()
        passed += 1
        print(f"  ok    {name}")
    except Exception as e:  # noqa: BLE001 - report every failure and continue
        failed.append(name)
        print(f"  FAIL  {name}: {type(e).__name__}: {e}")


def rejects(conn, sql, args=(), contains=""):
    try:
        conn.execute(sql, args)
    except psycopg.Error as e:
        msg = str(e)
        assert contains.lower() in msg.lower(), f"wrong error: {msg}"
        return msg
    raise AssertionError(f"expected an error from: {sql}")


def token():
    return str(uuid.uuid4())


def main():
    global su
    make_test_db()
    su = connect()
    for row in su.execute("select display_name, user_id from users"):
        ids[row[0].lower()] = row[1]
    home = one(su, "select home_id from homes where name = 'Demo Home'")
    garden = one(su, "select home_id from homes where name = 'Garden Home'")
    room = {n: r for n, r in su.execute("select name, room_id from rooms where home_id = %s", [home])}
    app = {n: a for n, a in su.execute("select name, appliance_id from appliances")}
    board = {n: b for n, b in su.execute("select name, board_id from switchboards")}

    amina, sara, omar, bilal = (as_user(connect(), u) for u in ("amina", "sara", "omar", "bilal"))
    anon = as_user(connect(), None)

    print("Access")
    check("anon cannot read any table",
          lambda: rejects(anon, "select * from homes", contains="permission denied"))
    check("Bilal (no membership) sees no homes or logs",
          lambda: assertz(one(bilal, "select count(*) from homes") == 0
                          and one(bilal, "select count(*) from activity_log") == 0))
    check("Omar sees Demo Home but not Garden Home",
          lambda: assertz([r[0] for r in omar.execute("select name from homes")] == ["Demo Home"]))
    check("General user reads only their own log rows",
          lambda: assertz({r[0] for r in omar.execute("select actor_name from activity_log")} == {"Omar"}))
    check("Power user reads every log row in the home",
          lambda: assertz({r[0] for r in sara.execute(
              "select actor_name from activity_log where home_id = %s", [home])} == {"Amina", "Omar", "Sara"}))
    check("clients cannot write tables directly",
          lambda: rejects(amina, "insert into rooms (home_id, name) values (%s, 'Hack')", [home],
                          "permission denied"))
    check("General user cannot create a room",
          lambda: rejects(omar, "select save_room(%s, null, 'Study')", [home], "General access cannot"))
    check("Power user cannot change members",
          lambda: rejects(sara, "select add_member(%s, 'bilal@example.com', 'GENERAL')", [home],
                          "Power access cannot"))
    check("Power user can create an appliance",
          lambda: assertz(one(sara, "select save_appliance(null, %s, 'Desk Fan', 'FAN', null, null)",
                              [room["Living Room"]]) > 0))
    check("non-member cannot control an appliance",
          lambda: rejects(bilal, "select request_appliance(%s, 'ON', %s)", [app["Lamp"], token()],
                          "not a member"))

    print("Room access and roles")
    check("General user sees only the rooms granted to them",
          lambda: assertz([r[0] for r in omar.execute(
              "select name from rooms where home_id = %s", [home])] == ["Living Room"]))
    check("General user cannot control a room they were not given",
          lambda: rejects(omar, "select request_appliance(%s, 'ON', %s)", [app["Exhaust Fan"], token()],
                          "do not have access to this room"))
    check("General user cannot open another room's panel",
          lambda: rejects(omar, "select * from get_room_panel(%s)", [room["Kitchen"]],
                          "do not have access to this room"))
    check("Power user controls every room without a grant",
          lambda: assertz(one(sara, "select count(*) from get_room_panel(%s)", [room["Kitchen"]]) > 0))

    def power_renames():
        sara.execute("select save_room(%s, %s, 'Cooking Area')", [home, room["Kitchen"]])
        sara.execute("select save_room(%s, %s, 'Kitchen')", [home, room["Kitchen"]])
        sara.execute("select rename_home(%s, 'Demo Home')", [home])
    check("Power user can rename rooms and the home", power_renames)
    check("Power user cannot add a room",
          lambda: rejects(sara, "select save_room(%s, null, 'Study')", [home], "Power access cannot"))
    check("Power user cannot register a switchboard",
          lambda: rejects(sara, "select register_switchboard(%s, 'NEW-01', 'New', 2)",
                          [room["Kitchen"]], "Power access cannot"))
    check("a grant must use a room from the same home",
          lambda: rejects(amina, "select set_room_access(%s, %s, %s)",
                          [home, one(su, "select user_id from users where email = 'omar@example.com'"),
                           [one(su, "select room_id from rooms where name = 'Patio'")]],
                          "Choose rooms from this home"))

    def grant_and_revoke():
        omar_id = one(su, "select user_id from users where email = 'omar@example.com'")
        amina.execute("select set_room_access(%s, %s, %s)", [home, omar_id, [room["Living Room"], room["Kitchen"]]])
        assertz(one(omar, "select count(*) from rooms where home_id = %s", [home]) == 2)
        amina.execute("select set_room_access(%s, %s, %s)", [home, omar_id, [room["Living Room"]]])
        assertz(one(omar, "select count(*) from rooms where home_id = %s", [home]) == 1)
    check("Admin grants and revokes rooms in one call", grant_and_revoke)

    print("Members")
    check("duplicate membership is rejected",
          lambda: rejects(amina, "select add_member(%s, 'omar@example.com', 'POWER')", [home],
                          "already a member"))
    check("unknown email is rejected",
          lambda: rejects(amina, "select add_member(%s, 'nobody@example.com', 'POWER')", [home],
                          "No registered account"))
    check("final admin cannot be demoted",
          lambda: rejects(amina, "select set_member_access(%s, %s, 'POWER')", [home, ids["amina"]],
                          "final admin"))
    check("final admin cannot be removed",
          lambda: rejects(amina, "select remove_member(%s, %s)", [home, ids["amina"]], "final admin"))

    def two_admins_demote_each_other():
        amina.execute("select set_member_access(%s, %s, 'ADMIN')", [home, ids["sara"]])
        a, s = connect(), connect()
        as_user(a, "amina"), as_user(s, "sara")
        a.autocommit = s.autocommit = False
        a.execute("select set_member_access(%s, %s, 'POWER')", [home, ids["sara"]])
        errors = []
        t = threading.Thread(target=lambda: run_catch(
            s, "select set_member_access(%s, %s, 'POWER')", [home, ids["amina"]], errors))
        t.start()
        t.join(0.5)
        assertz(t.is_alive(), "second demotion should wait for the first")
        a.commit()
        t.join(5)
        s.rollback()
        assertz(errors and ("final admin" in errors[0] or "not a member" in errors[0]
                            or "cannot" in errors[0]), errors)
        admins = one(su, "select count(*) from home_members where home_id = %s and access_level = 'ADMIN'",
                     [home])
        assertz(admins == 1, f"{admins} admins left")
        su.execute("update home_members set access_level = 'POWER' where home_id = %s and user_id = %s "
                   "and access_level = 'ADMIN' and exists (select 1 from home_members where home_id = %s "
                   "and user_id = %s and access_level = 'ADMIN')", [home, ids["sara"], home, ids["amina"]])
    check("two admins demoting each other at once leaves one admin", two_admins_demote_each_other)

    print("Rooms and boards")
    check("active room names are unique in a home",
          lambda: rejects(amina, "select save_room(%s, null, 'kitchen')", [home], "already has a room"))
    check("archiving a room with active boards is blocked",
          lambda: rejects(amina, "select archive_room(%s)", [room["Kitchen"]], "Archive the switchboards"))

    def board_rollback():
        before = one(su, "select count(*) from switches")
        rejects(amina, "select register_switchboard(%s, 'DEMO-01', 'Copy', 4)", [room["Kitchen"]],
                "already registered")
        assertz(one(su, "select count(*) from switches") == before, "partial switches left behind")
        bid = one(amina, "select register_switchboard(%s, 'kit-02', 'Island Board', 3)", [room["Kitchen"]])
        assertz(one(su, "select count(*) from switches where board_id = %s", [bid]) == 3)
        assertz(one(su, "select hardware_code from switchboards where board_id = %s", [bid]) == "KIT-02")
        ids["island"] = bid
    check("board registration is all or nothing", board_rollback)
    check("archiving a board with assignments is blocked",
          lambda: rejects(amina, "select archive_switchboard(%s)", [board["Main Board"]], "Unassign"))

    print("Assignments")
    check("a switch takes only one appliance",
          lambda: rejects(amina, "select save_appliance(null, %s, 'Heater', 'OTHER', %s, 1)",
                          [room["Living Room"], board["Main Board"]], "already assigned"))
    check("appliance and switch must share a room",
          lambda: rejects(amina, "select save_appliance(%s, %s, 'Toaster', 'SOCKET', %s, 3)",
                          [app["Toaster"], room["Kitchen"], board["Main Board"]], "same room"))
    check("disabled switch cannot be assigned",
          lambda: rejects(amina, "select save_appliance(%s, %s, 'Desk Fan', 'FAN', %s, 3)",
                          [one(su, "select appliance_id from appliances where name = 'Desk Fan'"),
                           room["Bedroom"], board["Bedside Board"]], "disabled"))

    def reassign():
        amina.execute("select save_appliance(%s, %s, 'Toaster', 'SOCKET', %s, 3)",
                      [app["Toaster"], room["Kitchen"], board["Counter Board"]])
        amina.execute("select save_appliance(%s, %s, 'Toaster', 'SOCKET', %s, 1)",
                      [app["Toaster"], room["Kitchen"], ids["island"]])
        rows = su.execute("select board_id, channel_no from appliance_assignments where appliance_id = %s",
                          [app["Toaster"]]).fetchall()
        assertz(rows == [(ids["island"], 1)], rows)
    check("reassignment moves the appliance in one step", reassign)

    print("Control")
    lamp_req = {}

    def single_request():
        t = token()
        r1 = one(omar, "select request_appliance(%s, 'OFF', %s)", [app["Lamp"], t])
        r2 = one(omar, "select request_appliance(%s, 'OFF', %s)", [app["Lamp"], t])
        assertz(r1 == r2, "retry created a second request")
        assertz(one(su, "select count(*) from switch_actions where request_id = %s", [r1]) == 1)
        assertz(one(su, "select status from switch_actions where request_id = %s", [r1]) == "PENDING")
        lamp_req["id"] = r1
    check("request is idempotent on retry with the same token", single_request)
    check("second command on a pending switch is rejected",
          lambda: rejects(amina, "select request_appliance(%s, 'ON', %s)", [app["Lamp"], token()],
                          "pending command"))
    check("reassigning a switch with a pending command is blocked",
          lambda: rejects(amina, "select unassign_appliance(%s)", [app["Lamp"]], "pending command"))
    def foreign_ack():
        req = one(amina, "select request_appliance(%s, 'ON', %s)", [app["Ceiling Light"], token()])
        act = one(su, "select action_id from switch_actions where request_id = %s", [req])
        rejects(omar, "select controller_ack(%s, 'ON')", [act], "General access cannot")
        one(amina, "select controller_ack(%s, 'ON')", [act])
    check("General user cannot acknowledge another member's command", foreign_ack)

    def ack():
        action = one(su, "select action_id from switch_actions where request_id = %s", [lamp_req["id"]])
        assertz(one(omar, "select controller_ack(%s, 'OFF')", [action]) == "CONFIRMED")
        assertz(one(omar, "select controller_ack(%s, 'ON')", [action]) == "CONFIRMED",
                "a duplicate acknowledgment changed the result")
        st = su.execute("select last_confirmed_state from switches s join appliance_assignments a "
                        "using (board_id, channel_no) where a.appliance_id = %s", [app["Lamp"]]).fetchone()
        assertz(st[0] == "OFF", st)
    check("acknowledgment confirms the action and the switch state together", ack)

    def concurrent_requests():
        a, o = connect(), connect()
        as_user(a, "amina"), as_user(o, "omar")
        a.autocommit = o.autocommit = False
        a.execute("select request_appliance(%s, 'ON', %s)", [app["Fan"], token()])
        errors = []
        t = threading.Thread(target=lambda: run_catch(
            o, "select request_appliance(%s, 'OFF', %s)", [app["Fan"], token()], errors))
        t.start()
        t.join(0.5)
        assertz(t.is_alive(), "second request should wait on the switch lock")
        a.commit()
        t.join(5)
        o.rollback()
        assertz(errors and "pending command" in errors[0], errors)
        assertz(one(su, "select count(*) from switch_actions s join appliance_assignments aa "
                        "using (board_id, channel_no) where aa.appliance_id = %s and s.status = 'PENDING'",
                    [app["Fan"]]) == 1)
    check("two members toggling one switch at once: one wins, one is rejected", concurrent_requests)

    def concurrent_retry():
        t = token()
        a1, a2 = connect(), connect()
        as_user(a1, "amina"), as_user(a2, "amina")
        a1.autocommit = a2.autocommit = False
        r1 = one(a1, "select request_appliance(%s, 'ON', %s)", [app["Exhaust Fan"], t])
        out = []
        th = threading.Thread(target=lambda: out.append(
            one(a2, "select request_appliance(%s, 'ON', %s)", [app["Exhaust Fan"], t])))
        th.start()
        th.join(0.5)
        a1.commit()
        th.join(5)
        a2.commit()
        assertz(out == [r1], f"{out} vs {r1}")
        assertz(one(su, "select count(*) from control_requests where client_token = %s", [t]) == 1)
    check("a retry racing the original request returns the same request", concurrent_retry)

    print("Room all off")

    def eligible(conn, room_id):
        rows = conn.execute("select board_id, channel_no from get_room_panel(%s) "
                            "where appliance_id is not null and is_enabled and pending_action_id is null",
                            [room_id]).fetchall()
        return [r[0] for r in rows], [r[1] for r in rows]

    def stale_review():
        before = one(su, "select count(*) from control_requests")
        b, c = eligible(amina, room["Living Room"])
        rejects(amina, "select room_all_off(%s, %s, %s, %s)",
                [room["Living Room"], b + [board["Main Board"]], c + [2], token()], "changed after your review")
        assertz(one(su, "select count(*) from control_requests") == before, "rolled-back request left rows")
    check("a stale review is rejected and nothing is written", stale_review)

    def all_off():
        b, c = eligible(omar, room["Living Room"])
        req = one(omar, "select room_all_off(%s, %s, %s, %s)", [room["Living Room"], b, c, token()])
        n = one(su, "select count(*) from switch_actions where request_id = %s", [req])
        assertz(n == len(b) and n >= 2, f"{n} actions for {len(b)} eligible")
        fan_excluded = one(su, "select count(*) from switch_actions sa join appliance_assignments aa "
                               "using (board_id, channel_no) where sa.request_id = %s and aa.appliance_id = %s",
                           [req, app["Fan"]])
        assertz(fan_excluded == 0, "pending Fan should be excluded")
        assertz(one(su, "select request_type || '/' || requested_state from control_requests "
                        "where request_id = %s", [req]) == "ROOM_ALL_OFF/OFF")
        actions = [r[0] for r in su.execute(
            "select action_id from switch_actions where request_id = %s order by action_id", [req])]
        one(omar, "select controller_ack(%s, 'OFF')", [actions[0]])
        one(omar, "select controller_ack(%s, 'ON', false)", [actions[1]])
        got = [r[0] for r in su.execute("select status from switch_actions where request_id = %s "
                                        "order by action_id", [req])]
        assertz(got[:2] == ["CONFIRMED", "FAILED"], got)
    check("room all off commits one action per eligible switch with mixed results", all_off)

    def room_retry():
        t = token()
        b, c = eligible(sara, room["Kitchen"])
        s1, s2 = connect(), connect()
        as_user(s1, "sara"), as_user(s2, "sara")
        s1.autocommit = s2.autocommit = False
        args = [room["Kitchen"], b, c, t]
        r1 = one(s1, "select room_all_off(%s, %s, %s, %s)", args)
        out = []
        th = threading.Thread(target=lambda: out.append(one(s2, "select room_all_off(%s, %s, %s, %s)", args)))
        th.start()
        th.join(0.5)
        s1.commit()
        th.join(5)
        s2.commit()
        assertz(out == [r1], f"{out} vs {r1}")
        assertz(one(su, "select count(*) from switch_actions where request_id = %s", [r1]) == len(b))
    check("a room all off retry racing the original returns the same request", room_retry)

    print("Timeouts and history")

    def timeout():
        su.execute("create or replace function public.ack_timeout() returns interval "
                   "language sql immutable as $$ select interval '0 seconds' $$")
        try:
            n = one(amina, "select expire_stale_actions()")
            assertz(n >= 1, "nothing expired")
            assertz(one(su, "select count(*) from switch_actions where status = 'PENDING'") == 0)
            act = one(su, "select action_id from switch_actions where status = 'UNCONFIRMED' limit 1")
            assertz(one(amina, "select controller_ack(%s, 'OFF')", [act]) == "UNCONFIRMED",
                    "late acknowledgment changed the result")
        finally:
            su.execute("create or replace function public.ack_timeout() returns interval "
                       "language sql immutable as $$ select interval '10 seconds' $$")
    check("no acknowledgment becomes Unconfirmed, and late reports are ignored", timeout)

    def joined_names():
        amina.execute("select save_room(%s, %s, 'Lounge')", [home, room["Living Room"]])
        names = {r[0] for r in su.execute("select room_name from activity_log where room_id = %s",
                                          [room["Living Room"]])}
        assertz(names == {"Lounge"}, names)
        amina.execute("select save_room(%s, %s, 'Living Room')", [home, room["Living Room"]])
    check("the log reads current names through joins", joined_names)
    check("a user with switch history cannot delete the account",
          lambda: rejects(omar, "select delete_my_account()", contains="switch history"))
    check("logs cannot be edited, even by the database owner",
          lambda: rejects(su, "update control_requests set requested_state = 'ON'", contains="cannot be edited"))
    check("logs cannot be deleted, even by the database owner",
          lambda: rejects(su, "delete from switch_actions", contains="cannot be edited or deleted"))

    def disabled_switch():
        amina.execute("select update_switch(%s, 4, 'S4', false)", [board["Main Board"]])
        rejects(omar, "select request_appliance(%s, 'ON', %s)", [app["Lamp"], token()], "disabled")
        amina.execute("select update_switch(%s, 4, 'S4', true)", [board["Main Board"]])
    check("a disabled switch rejects new commands", disabled_switch)
    _ = garden

    print(f"\n{passed} passed, {len(failed)} failed")
    with psycopg.connect(PG + " dbname=postgres", autocommit=True) as c:
        for conn in (su, amina, sara, omar, bilal, anon):
            conn.close()
        c.execute(f"drop database if exists {TEST_DB} with (force)")
    sys.exit(1 if failed else 0)


def run_catch(conn, sql, args, errors):
    try:
        conn.execute(sql, args)
    except psycopg.Error as e:
        errors.append(str(e))


def assertz(cond, msg="assertion failed"):
    if not cond:
        raise AssertionError(msg)


if __name__ == "__main__":
    main()
