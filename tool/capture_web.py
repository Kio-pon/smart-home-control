"""Walk through every screen of the web build and save screenshots.

Doubles as an end-to-end check: it signs in as the demo Admin, opens every
setup screen, toggles one appliance, runs Room All Off with one switch set to
"No reply", opens the activity log, then repeats the key screens as the
General user and in dark mode.

    tool/devstack/stack.sh start
    flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/local.json
    python3 -m http.server 8080 --directory build/web &
    python3 tool/capture_web.py .impeccable/review
"""
import os
import re
import sys

from playwright.sync_api import sync_playwright

URL = os.environ.get("APP_URL", "http://127.0.0.1:8080/")
OUT = sys.argv[1] if len(sys.argv) > 1 else ".impeccable/review"
os.makedirs(OUT, exist_ok=True)
PHONE = {"width": 412, "height": 915}


def start(browser, scheme="light", size=PHONE, sim=None):
    ctx = browser.new_context(viewport=size, device_scale_factor=2, color_scheme=scheme)
    if sim:
        # The simulator keeps its settings in shared_preferences (localStorage on web).
        script = "".join(f"localStorage.setItem('flutter.sim.sw.{k}', JSON.stringify('{v}'));" for k, v in sim.items())
        ctx.add_init_script(script)
    pg = ctx.new_page()
    pg.goto(URL)
    pg.wait_for_selector("flt-semantics-placeholder", state="attached", timeout=30000)
    pg.wait_for_timeout(1500)
    pg.locator("flt-semantics-placeholder").dispatch_event("click")
    pg.wait_for_timeout(600)
    return ctx, pg


def tap(pg, name, role="button", nth=0):
    try:
        loc = pg.get_by_role(role, name=re.compile(name))
        if loc.count() == 0 and role == "button":
            # Tiles with an on/off state are exposed as switches.
            loc = pg.get_by_role("switch", name=re.compile(name))
        loc.nth(nth).click(timeout=8000)
    except Exception:
        print(pg.locator("body").aria_snapshot()[:3000])
        raise
    pg.wait_for_timeout(700)


def tab(pg, name):
    loc = pg.get_by_role("tab", name=re.compile(name))
    if loc.count() == 0:
        loc = pg.get_by_role("button", name=re.compile(name))
    loc.last.click()
    pg.wait_for_timeout(900)


def back(pg):
    # Covered routes can keep a Back button in the tree; click the visible one.
    loc = pg.get_by_role("button", name=re.compile(r"^Back( Back)?$"))
    for i in reversed(range(loc.count())):
        if loc.nth(i).is_visible():
            loc.nth(i).click(timeout=8000, force=True)
            pg.wait_for_timeout(700)
            return
    raise RuntimeError("no visible Back button")


def shot(pg, name, wait=900):
    pg.wait_for_timeout(wait)
    pg.screenshot(path=f"{OUT}/{name}.png")
    print("saved", name)


def sign_in(pg, who):
    tap(pg, "^Use a demo account$")
    tap(pg, f"^{who}")
    tap(pg, "^Sign in$")
    pg.wait_for_timeout(2500)


def main():
    with sync_playwright() as p:
        b = p.chromium.launch()

        ctx, pg = start(b, sim={"DEMO-01/4": "drop"})
        shot(pg, "01_sign_in")
        sign_in(pg, "Amina")
        shot(pg, "02_homes")
        tap(pg, "^Demo Home")
        shot(pg, "05_rooms")
        tab(pg, "Setup")
        shot(pg, "03_home_members")
        tap(pg, "^Omar")
        shot(pg, "04_member_access")
        back(pg)
        tap(pg, "^Switchboards$")
        shot(pg, "06_switchboards")
        tap(pg, "^Bedside Board")
        shot(pg, "07_switch_setup")
        back(pg)
        back(pg)
        tap(pg, "^Appliances$")
        shot(pg, "08_appliances")
        back(pg)
        tap(pg, "^Controller simulator")
        shot(pg, "13_simulator", wait=1500)
        back(pg)

        tab(pg, "Rooms")
        tap(pg, "^Living Room")
        shot(pg, "09_room_control", wait=1500)
        tap(pg, "^S2, Fan")
        shot(pg, "09b_room_control_pending", wait=150)
        shot(pg, "09c_room_control_confirmed", wait=2600)
        tap(pg, "Turn all off")
        shot(pg, "10_review_room_action", wait=1200)
        tap(pg, "^Confirm all off")
        shot(pg, "11a_action_result_pending", wait=300)
        shot(pg, "11b_action_result", wait=12500)
        tap(pg, "^View activity")
        shot(pg, "12_activity_log", wait=1500)
        tap(pg, "Lamp · OFF")
        shot(pg, "12b_activity_record", wait=600)
        tab(pg, "Homes")
        tap(pg, "^Sign out")
        ctx.close()

        ctx, pg = start(b)
        sign_in(pg, "Omar")
        shot(pg, "14_general_rooms")
        tab(pg, "Setup")
        shot(pg, "15_general_setup")
        tab(pg, "Activity")
        shot(pg, "16_general_activity", wait=1500)
        ctx.close()

        ctx, pg = start(b, scheme="dark")
        sign_in(pg, "Amina")
        tap(pg, "^Demo Home")
        tap(pg, "^Living Room")
        shot(pg, "17_dark_room_control", wait=1500)
        ctx.close()

        ctx, pg = start(b, size={"width": 360, "height": 740})
        sign_in(pg, "Amina")
        tap(pg, "^Demo Home")
        tap(pg, "^Kitchen")
        shot(pg, "18_small_room_control", wait=1500)
        ctx.close()
        b.close()


if __name__ == "__main__":
    main()
