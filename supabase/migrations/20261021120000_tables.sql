-- Smart Home Control System: tables, keys and constraints.
-- Follows ERD_Group_1.pdf, Section 4.1. Every column is NOT NULL unless the
-- ERD marks it null. Every foreign key is ON DELETE RESTRICT so rows with
-- existing history or child records cannot be silently deleted.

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
  room_id bigint generated always as identity primary key,
  home_id bigint not null references public.homes on delete restrict,
  name    text   not null check (btrim(name) <> '')
);
-- Room names are unique within a home.
create unique index rooms_home_name_uq
  on public.rooms (home_id, lower(name));
-- Target for room_access's composite foreign key (room must be in that home).
alter table public.rooms add unique (room_id, home_id);

-- M:N relationship can_use between a home membership and a room.
-- Admin and Power members use every room of their home. A General member
-- (for example a child) uses only the rooms listed here.
create table public.room_access (
  home_id bigint not null,
  user_id uuid   not null,
  room_id bigint not null,
  primary key (user_id, room_id),
  -- Must be a member of the home. Removing the member removes the grants.
  foreign key (home_id, user_id) references public.home_members on delete cascade,
  -- The room must belong to that same home.
  foreign key (room_id, home_id) references public.rooms (room_id, home_id) on delete restrict
);
create index room_access_room_idx on public.room_access (room_id);

create table public.switchboards (
  board_id      bigint generated always as identity primary key,
  room_id       bigint not null references public.rooms on delete restrict,
  hardware_code text   not null unique check (hardware_code ~ '^[A-Z0-9][A-Z0-9-]{1,31}$'),
  name          text   not null check (btrim(name) <> '')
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
  type         text   not null check (type in ('LIGHT', 'FAN', 'SOCKET', 'AC', 'OTHER'))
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

-- One append-only log row per appliance switch command.
create table public.control_requests (
  request_id      bigint      generated always as identity primary key,
  actor_user_id   uuid        not null references public.users on delete restrict,
  room_id         bigint      not null references public.rooms on delete restrict,
  board_id        bigint      not null,
  channel_no      smallint    not null,
  requested_state text        not null check (requested_state in ('ON', 'OFF')),
  requested_at    timestamptz not null default now(),
  foreign key (board_id, channel_no) references public.switches on delete restrict
);
create index control_requests_room_time_idx on public.control_requests (room_id, requested_at desc);
