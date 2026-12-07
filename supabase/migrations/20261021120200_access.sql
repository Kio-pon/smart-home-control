-- Row-level security. Members read their homes' data. Clients never write
-- tables directly. Every write goes through a function in the next migration,
-- which rechecks access on the server.

-- Helpers. SECURITY DEFINER lets policies read home_members without
-- recursing into home_members' own policy.
create function public.my_access(p_home_id bigint) returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select access_level from public.home_members
   where home_id = p_home_id and user_id = auth.uid()
$$;

create function public.room_home(p_room_id bigint) returns bigint
language sql stable security definer set search_path = public, pg_temp as $$
  select home_id from public.rooms where room_id = p_room_id
$$;

create function public.board_home(p_board_id bigint) returns bigint
language sql stable security definer set search_path = public, pg_temp as $$
  select r.home_id from public.switchboards b join public.rooms r using (room_id)
   where b.board_id = p_board_id
$$;

-- Admin and Power use every room of their home. General uses granted rooms.
create function public.can_use_room(p_room_id bigint) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select case my_access(room_home(p_room_id))
           when 'ADMIN' then true
           when 'POWER' then true
           when 'GENERAL' then exists (select 1 from room_access
                                        where room_id = p_room_id and user_id = auth.uid())
           else false
         end
$$;

create function public.shares_home(p_user_id uuid) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from public.home_members mine
      join public.home_members theirs using (home_id)
     where mine.user_id = auth.uid() and theirs.user_id = p_user_id
  )
$$;

alter table public.users                 enable row level security;
alter table public.homes                 enable row level security;
alter table public.home_members          enable row level security;
alter table public.rooms                 enable row level security;
alter table public.room_access           enable row level security;
alter table public.switchboards          enable row level security;
alter table public.switches              enable row level security;
alter table public.appliances            enable row level security;
alter table public.appliance_assignments enable row level security;
alter table public.control_requests      enable row level security;

create policy users_read on public.users for select to authenticated
  using (user_id = auth.uid() or public.shares_home(user_id));

create policy homes_read on public.homes for select to authenticated
  using (public.my_access(home_id) is not null);

create policy home_members_read on public.home_members for select to authenticated
  using (public.my_access(home_id) is not null);

-- A General member sees only the rooms granted to them.
create policy rooms_read on public.rooms for select to authenticated
  using (public.can_use_room(room_id));

create policy room_access_read on public.room_access for select to authenticated
  using (public.my_access(home_id) is not null);

create policy switchboards_read on public.switchboards for select to authenticated
  using (public.my_access(public.room_home(room_id)) is not null);

create policy switches_read on public.switches for select to authenticated
  using (public.my_access(public.board_home(board_id)) is not null);

create policy appliances_read on public.appliances for select to authenticated
  using (public.my_access(public.room_home(room_id)) is not null);

create policy appliance_assignments_read on public.appliance_assignments for select to authenticated
  using (public.my_access(public.board_home(board_id)) is not null);

-- Admin and Power users read every request in the home.
-- General users read only their own.
create policy control_requests_read on public.control_requests for select to authenticated
  using (
    public.my_access(public.room_home(room_id)) in ('ADMIN', 'POWER')
    or (actor_user_id = auth.uid() and public.my_access(public.room_home(room_id)) is not null)
  );

-- One row per control request, joined to current names. security_invoker makes
-- the view apply the caller's row-level security.
create view public.activity_log with (security_invoker = true) as
select r.request_id,
       rm.home_id,
       r.room_id,
       r.actor_user_id,
       coalesce(u.display_name, 'Former member') as actor_name,
       r.requested_at,
       r.requested_state,
       rm.name        as room_name,
       r.board_id,
       r.channel_no,
       b.name         as board_name,
       s.label        as switch_label,
       coalesce(ap.name, 'Unassigned') as appliance_name
  from public.control_requests r
  left join public.users u       on u.user_id = r.actor_user_id
  join public.rooms rm           on rm.room_id = r.room_id
  join public.switches s         on (s.board_id, s.channel_no) = (r.board_id, r.channel_no)
  join public.switchboards b     on b.board_id = r.board_id
  left join public.appliance_assignments aa on (aa.board_id, aa.channel_no) = (r.board_id, r.channel_no)
  left join public.appliances ap on ap.appliance_id = aa.appliance_id;

-- Privileges. Reads only for signed-in users. anon gets nothing.
revoke all on all tables in schema public from anon, authenticated;
grant select on all tables in schema public to authenticated;
grant all on all tables in schema public to service_role;

revoke execute on all functions in schema public from public, anon;
grant execute on function public.my_access(bigint), public.room_home(bigint),
  public.board_home(bigint), public.shares_home(uuid), public.can_use_room(bigint) to authenticated;
