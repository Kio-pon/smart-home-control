# Smart Home Control System

CS355 Database Systems project, Group 1, Section L6.
Azyan Ahmed (aa10287) and Youshae Bin Mansoor (yj09759).

A Flutter app for Android (and the web, for laptop testing) on PostgreSQL through Supabase.
Residents switch appliances by name. The database records who asked for what, where, when,
and whether the controller confirmed it. The schema follows `ERD_Group_1.pdf` exactly.

## What is where

| Path | Contents |
|---|---|
| `supabase/migrations/` | The database, in order: tables, integrity triggers, row-level security, server functions |
| `lib/` | The Flutter app. `data/repository.dart` holds every database call |
| `tool/demo.sh` | One command for the demo: database, app window, SQL, tests |
| `tool/final_demo_queries.sql` | The SQL behind each screen, rules failing on purpose, row-level security, the transaction, join paths and GROUP BY/HAVING reports. Writes are rolled back |
| `tool/devstack/gateway.py` | Routes app requests to Auth and PostgREST, and writes each one as plain SQL to the live log (`tool/demo.sh sql`) |
| `tool/devstack/stack.sh` | Local stand-in for Supabase: Postgres 16, Supabase Auth, PostgREST. No Docker |
| `tool/seed_demo.py` | Creates the demo accounts and sample homes through the real API |
| `tool/db_tests.py` | 48 database tests: access, rollback, duplicates, concurrency, retries, timeouts |
| `tool/deploy_hosted.sh` | Creates the hosted Supabase project, pushes the schema, seeds, writes `config/hosted.json` |
| `tool/capture_web.py` | Walks every screen in a browser and saves screenshots |

## Demo accounts

Password for all: `Demo@1234`

| Account | Demo Home | Garden Home |
|---|---|---|
| amina@example.com | Admin | General |
| sara@example.com | Power | Admin |
| omar@example.com | General | none |
| bilal@example.com | none (used to show "add member by email") | none |

On the sign-in screen, "Use a demo account" fills the form with one of these (the password is not shown). Build with `--dart-define=DEMO_ACCOUNTS=false` to hide that link.

## Run it on the laptop (local database)

```bash
cd "/media/azyan/New Volume/University/SEM 5/DBMS/smart_home_control"
tool/demo.sh fresh      # clean demo data, serve build/web, open the app and the Live SQL terminal
tool/demo.sh sql        # live log: every button press as the SQL it runs (opens by itself on KDE)
tool/demo.sh queries    # run the SQL file against the live data
tool/demo.sh tests      # 48 database tests (they add rows, so run fresh afterwards)
tool/demo.sh stop
```

`tool/demo.sh` without an argument keeps the current data. It serves the existing
`build/web`. After changing Dart code, rebuild it:

```bash
flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/local.json
```

For hot reload while coding: `flutter run -d chrome --dart-define-from-file=config/local.json`.
The lower-level stack commands are `tool/devstack/stack.sh start|stop|status|reset|psql|migrate|seed`.

## Run it on the phone

The APK reads its server address at runtime. The sign-in screen shows it with a
Change button, so one build works on any network.

1. Start the stack on the laptop (`tool/demo.sh fresh`).
2. Put the phone on the same network. Campus Wi-Fi usually blocks phone-to-laptop
   traffic, so use the laptop's hotspot.
3. `tool/demo.sh phone` prints the address to enter. On the laptop hotspot it is `10.42.0.1`.
4. On the phone: Change, enter the address, Connect, then sign in.

Build the APK with:

```bash
flutter build apk --release --dart-define-from-file=config/lan.json
cd android && ./gradlew --stop    # frees about 3 GB of RAM
```

It lands at `build/app/outputs/flutter-apk/app-release.apk`. `config/lan.json` only sets
the default address. A hosted Supabase project still works the same way:
`SUPABASE_ACCESS_TOKEN=sbp_xxx tool/deploy_hosted.sh`, then build with `config/hosted.json`.

## Fifteen-minute final demo script

Put the app window on the left and the Live SQL terminal on the right. Every tap
prints the SQL it ran, who ran it, and the result.


| Step | Who | Screen | Shows |
|---|---|---|---|
| 0 | New user | Sign in: New here? Create an account | F1. Sign-up. Log shows INSERT INTO auth.users and the trigger's INSERT INTO users. Then Delete my account |
| 1 | Amina | Sign in, Homes | F1. Only homes with a membership row, each with its access level. Log shows home_members JOIN homes |
| 2 | Amina | Setup: Home and members, Member access | F2. Add `bilal@example.com`. Try to demote Amina: "The final admin cannot be removed or demoted" |
| 3 | Amina | Rooms | F3. Add a room. Try a duplicate name. Delete a room with boards: rejected |
| 4 | Amina | Setup: Switchboards, Switch setup | F4, F5. Register `DEMO-02` with 3 switches (one transaction). Disable a switch |
| 5 | Sara | Setup: Appliances | F6. Power user assigns an appliance to a free switch. Only free, enabled switches in that room are offered |
| 6 | Amina | Rooms: Living Room | F7. Tap Fan: switches immediately (updates `switches` + inserts `control_requests` in one ACID transaction) |
| 7 | Amina | Activity | F10. The `activity_log` view joins `control_requests` with users, rooms, switches, and appliances |
| 8 | Omar | Activity, Setup | General access: only his own records, actor filter locked, no setup controls |
| 9 | Terminal | `tool/demo.sh queries` | Parts 5 and 6: join paths through the ERD, GROUP BY and HAVING reports |

## Where each rule lives

| Rule from the ERD | Enforced by |
|---|---|
| Room names unique within a home | unique index `rooms_home_name_uq` |
| Appliance and switch share a room | trigger `appliance_assignments_check` |
| Final admin cannot leave | trigger `home_members_final_admin` (locks the home row) |
| Logs cannot be edited or deleted | trigger `control_requests_append_only` |
| Board and its switches created together | `register_switchboard()` in one transaction |
| Switch toggle + log committed together | `request_appliance()` in one transaction with `FOR UPDATE` lock |
| General users see only their own logs | RLS policy `control_requests_read` |
| General users use only rooms granted to them | table `room_access`, RLS on `rooms`, `can_use_room()` in control functions |
| Power renames, only Admin adds rooms and hardware | `require_access` arrays in `save_room`, `rename_home`, `register_switchboard` |
| Users with switch history cannot be deleted | FK `control_requests.actor_user_id` ON DELETE RESTRICT, caught in `delete_my_account()` |

## SQL behind each screen (for the final report)

| Screen | Reads | Writes (functions in `20261021120300_functions.sql`) |
|---|---|---|
| 1 Sign in / Create account | Supabase Auth | sign-up inserts `auth.users`, trigger `on_auth_user_created` inserts `users`. `delete_my_account` |
| 2 Homes | `home_members` joined to `homes` | `create_home` |
| 3 Home and members | `home_members` joined to `users` | `rename_home` |
| 4 Member access | `room_access` for the member | `add_member`, `set_member_access`, `remove_member`, `set_room_access` |
| 5 Rooms | `rooms` with board and appliance counts | `save_room`, `delete_room` |
| 6 Switchboards | `switchboards` with `COUNT(switches)` | `register_switchboard`, `delete_switchboard` |
| 7 Switch setup | `switches` | `update_switch` |
| 8 Appliance assignment | `appliances` with assignment, free switches | `save_appliance`, `unassign_appliance`, `delete_appliance` |
| 9 Room control | `get_room_panel` | `request_appliance` |
| 10 Activity log | view `activity_log` (security invoker, so RLS applies) | none |

The exact query strings are in `lib/data/repository.dart`.

## Honest limits

- The simulator runs inside the app and acknowledges with the requesting member's session.
  `controller_ack` accepts the request's actor or a home admin. Real hardware would use its own credential.
- A command that waits more than 10 seconds becomes Unconfirmed the next time anyone opens that room,
  its result, or sends a new command there. Nothing sweeps in the background.
