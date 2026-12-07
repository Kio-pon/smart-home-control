-- Smart Home Control System, Group 1, final demo: the SQL behind each screen.
-- Run: tool/demo.sh queries   (from the smart_home_control folder)
-- The app sends the reads through PostgREST. These are the same reads as plain SQL.
\set home 1
\set room 1
\set board 1
\set kitchen 2
\pset pager off

\echo '--- Screen 1 Sign in (F1): Supabase Auth checks the password, no table of ours does'
\echo 'The app calls auth.signInWithPassword. Auth stores a bcrypt hash, never the password.'
SELECT a.email, left(a.encrypted_password, 7) AS hash_prefix, a.email_confirmed_at IS NOT NULL AS confirmed
FROM auth.users a
ORDER BY a.email;

\echo '--- Screen 1 Sign in: trigger on_auth_user_created copies each Auth account into users'
SELECT u.user_id = a.id AS same_id, u.email, u.display_name
FROM users u JOIN auth.users a ON a.id = u.user_id
ORDER BY u.email;

\echo '--- Screen 2 Homes (F1): homes this user belongs to'
SELECT h.home_id, h.name, m.access_level
FROM home_members m JOIN homes h USING (home_id) JOIN users u USING (user_id)
WHERE u.email = 'amina@example.com';

\echo '--- Screen 3 Home and members (F2): members with access level'
SELECT u.display_name, u.email, m.access_level
FROM home_members m JOIN users u USING (user_id)
WHERE m.home_id = :home
ORDER BY u.display_name;

\echo '--- Screen 5 Rooms (F3): active rooms with board and appliance counts'
SELECT r.room_id, r.name,
       (SELECT COUNT(*) FROM switchboards b WHERE b.room_id = r.room_id) AS boards,
       (SELECT COUNT(*) FROM appliances a WHERE a.room_id = r.room_id) AS appliances
FROM rooms r
WHERE r.home_id = :home
ORDER BY r.name;

\echo '--- Screen 6 Switchboards (F4): channel count is derived with COUNT'
SELECT b.board_id, b.name, b.hardware_code, r.name AS room, COUNT(s.channel_no) AS channels
FROM switchboards b
JOIN rooms r USING (room_id)
LEFT JOIN switches s USING (board_id)
WHERE r.home_id = :home
GROUP BY b.board_id, b.name, b.hardware_code, r.name
ORDER BY b.name;

\echo '--- Screen 7 Switch setup (F5): switches on one board, with the assigned appliance'
SELECT s.channel_no, s.label, s.is_enabled, s.last_confirmed_state, aa.appliance_id
FROM switches s
LEFT JOIN appliance_assignments aa USING (board_id, channel_no)
WHERE s.board_id = :board
ORDER BY s.channel_no;

\echo '--- Screen 8 Appliances (F6): each appliance with its switch, if any'
SELECT a.appliance_id, a.name, a.type, r.name AS room, b.name AS board, s.label AS switch
FROM appliances a
JOIN rooms r USING (room_id)
LEFT JOIN appliance_assignments aa USING (appliance_id)
LEFT JOIN switches s ON s.board_id = aa.board_id AND s.channel_no = aa.channel_no
LEFT JOIN switchboards b ON b.board_id = s.board_id
WHERE r.home_id = :home
ORDER BY a.name;

\echo '--- Screen 8 Appliances: free, enabled switches in the Kitchen (the only ones offered)'
SELECT s.board_id, s.channel_no, s.label
FROM switches s
JOIN switchboards b USING (board_id)
LEFT JOIN appliance_assignments aa USING (board_id, channel_no)
WHERE b.room_id = :kitchen AND s.is_enabled AND aa.appliance_id IS NULL
ORDER BY s.board_id, s.channel_no;

\echo '--- Screen 9 Room control (F7): panel, body of get_room_panel()'
SELECT b.name AS board, s.channel_no, s.label, s.is_enabled, s.last_confirmed_state,
       ap.name AS appliance, ap.type
FROM switchboards b
JOIN switches s ON s.board_id = b.board_id
LEFT JOIN appliance_assignments aa ON aa.board_id = s.board_id AND aa.channel_no = s.channel_no
LEFT JOIN appliances ap ON ap.appliance_id = aa.appliance_id
WHERE b.room_id = :room
ORDER BY b.name, b.board_id, s.channel_no;

\echo '--- Activity log (F10): newest first, through the activity_log view'
SELECT request_id, actor_name, requested_state, room_name, appliance_name, requested_at
FROM activity_log
WHERE home_id = :home
ORDER BY requested_at DESC, request_id DESC
LIMIT 10;


\echo ''
\echo '=== Part 2. Rules the database itself enforces'
\echo 'Each block runs inside BEGIN ... ROLLBACK, so the demo data never changes.'
\echo 'Every ERROR below is the expected result.'
\set ON_ERROR_STOP off
SET client_min_messages = warning;

\echo ''
\echo '--- Room names are unique among active rooms, ignoring case (partial unique index)'
BEGIN;
INSERT INTO rooms (home_id, name) VALUES (:home, 'kitchen');
ROLLBACK;

\echo ''
\echo '--- Hardware codes must match the printed format (CHECK constraint)'
BEGIN;
INSERT INTO switchboards (room_id, hardware_code, name) VALUES (:room, 'bad code', 'Test Board');
ROLLBACK;

\echo ''
\echo '--- An appliance and its switch must be in the same room (trigger)'
BEGIN;
INSERT INTO appliance_assignments (appliance_id, board_id, channel_no)
SELECT a.appliance_id, 3, 3 FROM appliances a WHERE a.name = 'Toaster';
ROLLBACK;

\echo ''
\echo '--- The final admin of a home cannot be demoted (trigger)'
BEGIN;
UPDATE home_members SET access_level = 'GENERAL'
WHERE home_id = :home AND access_level = 'ADMIN';
ROLLBACK;

\echo ''
\echo '--- Logs are append-only, even for the database owner (trigger)'
BEGIN;
UPDATE control_requests SET requested_state = 'ON'
WHERE request_id = (SELECT min(request_id) FROM control_requests);
ROLLBACK;
BEGIN;
DELETE FROM control_requests WHERE request_id = (SELECT min(request_id) FROM control_requests);
ROLLBACK;


\echo ''
\echo '=== Part 3. Row-level security: one query, three users'
\echo 'Admin and Power see every request in the home. General sees only their own.'
SELECT user_id AS amina_id FROM users WHERE email = 'amina@example.com' \gset
SELECT user_id AS sara_id  FROM users WHERE email = 'sara@example.com'  \gset
SELECT user_id AS omar_id  FROM users WHERE email = 'omar@example.com'  \gset
BEGIN;
SET LOCAL ROLE authenticated;
\o /dev/null
SELECT set_config('request.jwt.claims', json_build_object('sub', :'amina_id')::text, true);
\o
SELECT 'Amina (Admin)' AS signed_in_as, count(*) AS requests_visible
FROM control_requests r JOIN rooms m USING (room_id) WHERE m.home_id = :home;
\o /dev/null
SELECT set_config('request.jwt.claims', json_build_object('sub', :'sara_id')::text, true);
\o
SELECT 'Sara (Power)' AS signed_in_as, count(*) AS requests_visible
FROM control_requests r JOIN rooms m USING (room_id) WHERE m.home_id = :home;
\o /dev/null
SELECT set_config('request.jwt.claims', json_build_object('sub', :'omar_id')::text, true);
\o
SELECT 'Omar (General)' AS signed_in_as, count(*) AS requests_visible
FROM control_requests r JOIN rooms m USING (room_id) WHERE m.home_id = :home;
ROLLBACK;


\echo ''
\echo '=== Part 4. ACID transaction: switch an appliance (F7)'
\echo 'One call locks the switch row, inserts into control_requests, and updates'
\echo 'switches.last_confirmed_state together. All of it commits or none of it does.'
\echo 'Rolled back here so demo data stays clean.'
SELECT appliance_id AS fan_id FROM appliances WHERE name = 'Fan' LIMIT 1 \gset
BEGIN;
SET LOCAL ROLE authenticated;
\o /dev/null
SELECT set_config('request.jwt.claims', json_build_object('sub', :'amina_id')::text, true);
\o
SELECT request_appliance(:fan_id, 'OFF') AS request_id \gset
\echo 'The logged control_requests row (joined to users, rooms, switches, appliances):'
SELECT request_id, actor_name, room_name, board_name, switch_label, appliance_name, requested_state
FROM activity_log
WHERE request_id = :request_id;
ROLLBACK;


\echo ''
\echo '=== Part 5: join paths through the ERD ==='
\set ON_ERROR_STOP on

\echo '--- User -> home_members (access level) -> home: who can do what, where'
\echo 'home_members is the M:N relationship between users and homes. access_level lives on it.'
SELECT u.display_name, u.email, h.name AS home, m.access_level
FROM users u
JOIN home_members m ON m.user_id = u.user_id
JOIN homes h        ON h.home_id = m.home_id
ORDER BY h.name, m.access_level, u.display_name;

\echo '--- User -> rooms: every room each user can control'
\echo 'Admin and Power: every room of the home. General: only rooms in room_access.'
SELECT u.display_name, h.name AS home, r.name AS room, m.access_level
FROM users u
JOIN home_members m ON m.user_id = u.user_id
JOIN homes h        ON h.home_id = m.home_id
JOIN rooms r        ON r.home_id = m.home_id
LEFT JOIN room_access ra ON ra.user_id = u.user_id AND ra.room_id = r.room_id
WHERE m.access_level IN ('ADMIN', 'POWER') OR ra.room_id IS NOT NULL
ORDER BY u.display_name, h.name, r.name;

\echo '--- The same answer with UNION: home-wide roles, plus granted rooms'
SELECT u.display_name, r.name AS room, 'home-wide (' || m.access_level || ')' AS via
FROM users u JOIN home_members m USING (user_id) JOIN rooms r USING (home_id)
WHERE m.access_level IN ('ADMIN', 'POWER')
UNION
SELECT u.display_name, r.name, 'granted room'
FROM users u JOIN room_access ra USING (user_id) JOIN rooms r USING (room_id)
ORDER BY 1, 2;

\echo '--- Users with no home at all (LEFT JOIN, keep the unmatched side)'
SELECT u.display_name, u.email
FROM users u
LEFT JOIN home_members m ON m.user_id = u.user_id
WHERE m.user_id IS NULL;

\echo '--- The whole chain: home -> room -> switchboard -> switch -> assignment -> appliance'
SELECT h.name AS home, r.name AS room, b.hardware_code, s.channel_no, s.label,
       COALESCE(ap.name, '(free)') AS appliance, s.last_confirmed_state AS state
FROM homes h
JOIN rooms r        ON r.home_id = h.home_id
JOIN switchboards b ON b.room_id = r.room_id
JOIN switches s     ON s.board_id = b.board_id
LEFT JOIN appliance_assignments aa ON (aa.board_id, aa.channel_no) = (s.board_id, s.channel_no)
LEFT JOIN appliances ap ON ap.appliance_id = aa.appliance_id
ORDER BY h.name, r.name, b.hardware_code, s.channel_no;

\echo ''
\echo '=== Part 6: reports with GROUP BY and HAVING ==='

\echo '--- Members per access level in each home'
SELECT h.name AS home, m.access_level, COUNT(*) AS members
FROM home_members m JOIN homes h USING (home_id)
GROUP BY h.name, m.access_level
ORDER BY h.name, m.access_level;

\echo '--- Commands per person, split by ON vs OFF'
SELECT u.display_name, COUNT(*) AS requests,
       COUNT(*) FILTER (WHERE r.requested_state = 'ON')  AS turned_on,
       COUNT(*) FILTER (WHERE r.requested_state = 'OFF') AS turned_off
FROM control_requests r
JOIN users u ON u.user_id = r.actor_user_id
GROUP BY u.display_name
ORDER BY requests DESC;

\echo '--- Rooms with more than 2 commands (HAVING filters groups, WHERE filters rows)'
SELECT rm.name AS room, COUNT(r.request_id) AS requests
FROM rooms rm
JOIN control_requests r ON r.room_id = rm.room_id
GROUP BY rm.name
HAVING COUNT(r.request_id) > 2
ORDER BY requests DESC;

\echo '--- Appliances used more than the average appliance (subquery in HAVING)'
SELECT ap.name AS appliance, COUNT(*) AS times_switched
FROM control_requests r
JOIN appliance_assignments aa ON (aa.board_id, aa.channel_no) = (r.board_id, r.channel_no)
JOIN appliances ap ON ap.appliance_id = aa.appliance_id
GROUP BY ap.name
HAVING COUNT(*) > (SELECT AVG(n) FROM (SELECT COUNT(*) AS n FROM control_requests
                                         GROUP BY board_id, channel_no) per_switch)
ORDER BY times_switched DESC;
