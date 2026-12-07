-- Smart Home Control System: tables, keys and constraints.
-- Follows ERD_Group_1.pdf, Section 4.1. Every column is NOT NULL unless the
-- ERD marks it null. Every foreign key is ON DELETE RESTRICT, because setup
-- rows are archived instead of deleted.

-- users mirrors auth.users. Supabase Auth keeps the password.
create table public.users (
  user_id      uuid primary key references auth.users (id) on delete restrict,
  email        text not null unique,
  display_name text not null check (btrim(display_name) <> '')
);

create table public.homes (
  home_id bigint generated always as identity primary key,
  name    text not null check (btrim(name) <> '')
);

-- M:N relationship member_of with its attribute access_level.
create table public.home_members (
  home_id      bigint not null references public.homes on delete restrict,
  user_id      uuid   not null references public.users on delete restrict,
  access_level text   not null check (access_level in ('ADMIN', 'POWER', 'GENERAL')),
  primary key (home_id, user_id)
);
create index home_members_user_idx on public.home_members (user_id);

create table public.rooms (
  room_id     bigint generated always as identity primary key,
  home_id     bigint not null references public.homes on delete restrict,
  name        text   not null check (btrim(name) <> ''),
  archived_at timestamptz
);
-- Room names are unique among the home's active rooms only.
create unique index rooms_active_name_uq
  on public.rooms (home_id, lower(name)) where archived_at is null;

create table public.switchboards (
  board_id      bigint generated always as identity primary key,
  room_id       bigint not null references public.rooms on delete restrict,
  hardware_code text   not null unique check (hardware_code ~ '^[A-Z0-9][A-Z0-9-]{1,31}$'),
  name          text   not null check (btrim(name) <> ''),
  archived_at   timestamptz
);
create index switchboards_room_idx on public.switchboards (room_id);

-- Weak entity: identified by its board and channel number.
-- channel_count is derived: SELECT board_id, COUNT(*) FROM switches GROUP BY board_id.
create table public.switches (
  board_id             bigint   not null references public.switchboards on delete restrict,
  channel_no           smallint not null check (channel_no >= 1),
  label                text     not null check (btrim(label) <> ''),
  is_enabled           boolean  not null default true,
  last_confirmed_state text     check (last_confirmed_state in ('ON', 'OFF')),
  last_confirmed_at    timestamptz,
  primary key (board_id, channel_no),
  check ((last_confirmed_state is null) = (last_confirmed_at is null))
);

create table public.appliances (
  appliance_id bigint generated always as identity primary key,
  room_id      bigint not null references public.rooms on delete restrict,
  name         text   not null check (btrim(name) <> ''),
  type         text   not null check (type in ('LIGHT', 'FAN', 'SOCKET', 'AC', 'OTHER')),
  archived_at  timestamptz
);
create index appliances_room_idx on public.appliances (room_id);

-- 1:1 relationship assigned_to. Each side appears at most once.
create table public.appliance_assignments (
  appliance_id bigint      primary key references public.appliances on delete restrict,
  board_id     bigint      not null,
  channel_no   smallint    not null,
  assigned_at  timestamptz not null default now(),
  foreign key (board_id, channel_no) references public.switches on delete restrict,
  unique (board_id, channel_no)
);

create table public.control_requests (
  request_id          bigint generated always as identity primary key,
  actor_user_id       uuid   not null references public.users on delete restrict,
  room_id             bigint not null references public.rooms on delete restrict,
  request_type        text   not null check (request_type in ('SINGLE', 'ROOM_ALL_OFF')),
  requested_state     text   not null check (requested_state in ('ON', 'OFF')),
  client_token        uuid   not null,
  requested_at        timestamptz not null default now(),
  actor_name_snapshot text   not null,
  room_name_snapshot  text   not null,
  check (request_type = 'SINGLE' or requested_state = 'OFF'),
  -- A network retry with the same token cannot create a second request.
  unique (actor_user_id, client_token)
);
create index control_requests_room_time_idx on public.control_requests (room_id, requested_at desc);

create table public.switch_actions (
  action_id               bigint generated always as identity primary key,
  request_id              bigint   not null references public.control_requests on delete restrict,
  board_id                bigint   not null,
  channel_no              smallint not null,
  status                  text     not null default 'PENDING'
                          check (status in ('PENDING', 'CONFIRMED', 'FAILED', 'UNCONFIRMED')),
  reported_state          text     check (reported_state in ('ON', 'OFF')),
  reported_at             timestamptz,
  board_name_snapshot     text     not null,
  switch_label_snapshot   text     not null,
  appliance_name_snapshot text     not null,
  foreign key (board_id, channel_no) references public.switches on delete restrict,
  unique (request_id, board_id, channel_no),
  check (status <> 'CONFIRMED' or reported_at is not null)
);
-- Only one unresolved command per switch.
create unique index switch_actions_one_pending_uq
  on public.switch_actions (board_id, channel_no) where status = 'PENDING';
create index switch_actions_request_idx on public.switch_actions (request_id);
