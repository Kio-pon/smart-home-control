# Smart Home Control System (CS355 DBMS project), final demo build
updated: 2026-12-06 by claude-code
repo: /media/azyan/New Volume/University/SEM 5/DBMS/smart_home_control  (not a git repo)
demo: Mon 7 Dec 2026, 4:00-5:30 PM class (first 4 groups, Group 1). 15-20 min.
rubric (Canvas announcement 24 Nov): Requirements/UI 10, SQL Queries 20, Working demo 10. No final-submission assignment posted yet.
deliverables: "Projects & ERDs/Smart Home Final/" -> Final_Report_Group_1.pdf (src/main.tex, src/erd.tex), Final_Demo_Queries.sql, Viva_Notes.md

## Done this session (ran and read output, 6 Dec)
- Stack rebuilt: ~/.cache/smart-home-cs355 had been deleted. Venv now pinned to python3.12 (system python is 3.14, pgserver has no 3.14 wheel).
- Snapshot columns removed (tables, guard trigger, activity_log view now joins names, both insert functions, test, query pack).
- Sign-up (GoTrue signup enabled in stack.sh) + "Create an account" on sign-in. delete_my_account() function + "Delete my account" on Homes. Both tested in browser.
- Live SQL log: gateway.py writes every request as SQL to logs/sql.log. `tool/demo.sh sql` tails it. `fresh`/`start` open it in konsole.
- Pills removed: Tag is plain icon + colored text. InputChip filter replaced by text + Show all.
- tool/final_demo_queries.sql replaces interim file. Added Part 5 joins (user->access level->home, user->rooms, full chain) and Part 6 GROUP BY/HAVING.
- Checks: 48/48 db tests, flutter analyze clean, capture_web.py 22 screens pass, query pack 8 expected errors, RLS 9/9/2.

- Per-room access (user asked 6 Dec): table room_access (M:N user-room, composite FKs to home_members CASCADE and rooms(room_id, home_id)). can_use_room() in RLS on rooms and in get_room_panel/request_appliance/room_all_off. set_room_access(). Power can rename_home and rename rooms (save_room with id); create room stays Admin. Member access screen has "Rooms they can control" for General. Seed: Omar -> Living Room, Amina (Garden) -> Patio. 48/48 db tests.

## Open
- ERD now TikZ (src/erd.tex). Differs from submitted ERD_Group_1.pdf (no snapshots).
- Hosted Supabase config (supabase/config.toml) not updated for signup.

## Landmines
- Never pkill -f with the pattern in the command (kills the Bash tool shell).
- Always end with `tool/demo.sh fresh`.
- Do not submit anything to HULMS.
