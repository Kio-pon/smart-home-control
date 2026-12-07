# Smart Home Control System: viva notes (Group 1)

Plain answers to what the instructor is likely to ask. Read top to bottom once.

## 1. The project in two lines

People in a home switch appliances (lights, fans, sockets) by name from an app.
The database records who asked, what each switch did, and who is allowed to do what.

## 2. ERD basics, in this project's words

| Term | Meaning | Example here |
|---|---|---|
| Entity | A thing we store rows about | User, Home, Room, Switchboard, Switch, Appliance, Control Request |
| Attribute | A fact about an entity | Room.name, Switch.label |
| Key (underlined) | Attribute that identifies one row | room_id, board_id |
| Relationship (diamond) | How two entities connect | Home has_room Room |
| Cardinality 1:N | One on the left, many on the right | One home has many rooms |
| M:N | Many on both sides | A user is in many homes, a home has many users (member_of) |
| Total participation (double line) | Every row must take part | Every room belongs to a home (home_id NOT NULL) |
| Weak entity (double box) | Has no key of its own, borrows its owner's | Switch = board_id + channel_no. Channel 1 exists on every board |
| Identifying relationship (double diamond) | Links a weak entity to its owner | has_switch |
| Relationship attribute | Belongs to the pair, not one side | access_level on member_of |
| Derived attribute | Calculated, never stored | channel_count = COUNT of a board's switches |

## 3. Why access_level is on member_of (the question you got stuck on)

Amina is ADMIN of Demo Home but GENERAL in Garden Home.
So the level is not a fact about Amina, and not a fact about the home.
It is a fact about the pair (Amina, Demo Home). That makes it an attribute of the
M:N relationship. In tables it lives in `home_members(home_id, user_id, access_level)`.

## 4. How you get from a user to a home, and to a room

User to home, with the access level:

```sql
SELECT u.display_name, h.name AS home, m.access_level
FROM users u
JOIN home_members m ON m.user_id = u.user_id
JOIN homes h        ON h.home_id = m.home_id;
```

User to rooms depends on the level:

- Admin and Power use every room of their home: user -> home_members -> home -> rooms.
- General (for example a child) uses only rooms the Admin ticks. These are rows in
  `room_access(home_id, user_id, room_id)`, the M:N relationship `can_use` between User and Room.

```sql
SELECT u.display_name, r.name AS room, m.access_level
FROM users u
JOIN home_members m ON m.user_id = u.user_id
JOIN rooms r        ON r.home_id = m.home_id
LEFT JOIN room_access ra ON ra.user_id = u.user_id AND ra.room_id = r.room_id
WHERE m.access_level IN ('ADMIN', 'POWER') OR ra.room_id IS NOT NULL;
```

What each level can do:

| Level | Control appliances | Rename home and rooms | Appliances | Add rooms, switchboards, switches | Members and room grants | Sees whose log |
|---|---|---|---|---|---|---|
| ADMIN | every room | yes | yes | yes | yes | everyone in the home |
| POWER | every room | yes | yes | no | no | everyone in the home |
| GENERAL | granted rooms only | no | no | no | no | only their own |

How the database enforces the General rule, three layers:
1. `room_access` has a composite foreign key `(home_id, user_id) -> home_members`. You cannot grant a room to a non-member. Removing the member deletes the grants (ON DELETE CASCADE).
2. A second composite foreign key `(room_id, home_id) -> rooms(room_id, home_id)`. The room must be in that same home.
3. RLS on `rooms` uses `can_use_room(room_id)`, so a General user's Rooms screen lists only their rooms. Every control function also calls `can_use_room` and raises "You do not have access to this room".

Why a separate table and not a column on users? One child can have several rooms, and one room several children. That is M:N, so it needs its own table.

## 5. The "loop" in the ERD

Control Request connects to Room directly (`room_id`) and also connects to Switch (`board_id, channel_no` → Switchboard → Room).
`can_use` (`room_access`: User to Room) and `member_of` + `has_room` (User to Home to Room) is another cycle, kept consistent by composite foreign keys on `room_access`.

We keep `room_id` on `control_requests` on purpose:
1. The activity log filters by room, and the RLS visibility rule checks the room's home in one join.
2. Boards never move to another room, so both paths always give the same room.

## 6. Snapshots: what they were and why they are gone

The interim design copied names (room name, appliance name, user name) into the
log rows at the moment of the request. The idea was that renaming a room later
would not change old history.

We removed them. Each name is now stored once, and the log reads it through
joins (see the `activity_log` view). Trade-off: rename "Living Room" to "Lounge"
and old log rows also show "Lounge". The test `the log reads current names through joins` checks this.

## 7. ERD to tables (mapping)

| ERD piece | Table rule | Result |
|---|---|---|
| Strong entity | own table, own key | rooms(room_id, ...) |
| 1:N | foreign key on the N side | rooms.home_id -> homes |
| M:N | new table, key = both keys | home_members(home_id, user_id) |
| Weak entity | owner key + partial key | switches(board_id, channel_no) |
| 1:1 | separate table, unique on both sides | appliance_assignments |
| Derived attribute | not stored | COUNT(switches) |

## 8. Normalisation, short

- 1NF: every column holds one value. No lists in a cell.
- 2NF: no column depends on only part of a composite key. In `switches`, label depends on (board_id, channel_no) together.
- 3NF: no column depends on another non-key column. That is why the appliance's switch went to its own table, and why snapshots were removed.

## 9. The ACID transaction (Switching an appliance / Registering a switchboard)

Two clean atomic transactions:
1. **`request_appliance(appliance_id, state)`**: checks room access, locks the switch row with `SELECT ... FOR UPDATE` (so concurrent toggles wait), inserts 1 row into `control_requests`, and updates `switches.last_confirmed_state` + `last_confirmed_at` together.
2. **`register_switchboard(room_id, code, name, count)`**: inserts 1 row into `switchboards` and `N` rows into `switches` together.

Any error = `ROLLBACK` of everything. ACID: atomic (all or nothing), consistent (rules hold), isolated (`FOR UPDATE` locks), durable (committed rows survive).

## 10. Constraints and where they live

| Rule | How |
|---|---|
| Room names unique within a home | unique index `(home_id, lower(name))` |
| Appliance and switch in same room | trigger |
| Last admin cannot leave | trigger |
| Log cannot be edited or deleted | trigger (`control_requests_append_only`) |
| Hardware code format | CHECK constraint |
| Cannot delete a user with history | foreign key ON DELETE RESTRICT |
| General sees only own log | Row-Level Security policy |
| General controls only granted rooms | RLS on rooms + `can_use_room()` in control functions |
| Room grant stays in the member's home | composite foreign keys on `room_access` |

## 11. What the live SQL terminal shows

Every tap prints:
- what was pressed and who is signed in,
- the SQL (reads as SELECT with JOINs, writes as `SELECT function(...)`),
- one line on what that function does inside its transaction,
- the result: rows returned, OK, or the error.

Reads come from the app as web requests (PostgREST). The terminal translates
them back into the SQL they mean. Writes are database functions, so the
function name and arguments are exactly what ran.

## 12. Demo order (15 minutes)

1. `tool/demo.sh fresh`. App left, Live SQL right.
2. Create account (new user), show INSERT + trigger. Delete my account.
3. Amina: Homes (JOIN home_members, homes). Members: add bilal, try demoting Amina (error). Open Omar: tick Bedroom under "Rooms they can control", Save (set_room_access).
4. Rooms: add, duplicate name (error), delete a room with boards (error).
5. Switchboards: register DEMO-02 with 3 switches (one transaction).
6. Sara: assign an appliance to a free switch.
7. Room control: tap Fan (switches immediately in one ACID transaction).
8. Activity log: view the logged request (joined through `activity_log` view).
9. Omar: Rooms shows only his rooms. Sees only his own log, no setup.
   Sara (Power): rename a room works. No "add room" form, no Delete.
10. Terminal: `tool/demo.sh queries`, scroll to Parts 5 and 6 (joins, GROUP BY, HAVING).

Before you leave: `tool/demo.sh fresh` once, so the data is clean.
