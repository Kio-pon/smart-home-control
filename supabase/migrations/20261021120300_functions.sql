-- Server functions for every write in the app. Each runs as one transaction,
-- derives the actor from auth.uid(), and rechecks the actor's access level.
-- Errors raised here reach the app as readable messages.

-- Raises unless the caller belongs to the home with one of the given levels.
create function public.require_access(p_home_id bigint, p_levels text[]) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  v_level text;
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '28000';
  end if;
  select access_level into v_level from home_members
   where home_id = p_home_id and user_id = auth.uid();
  if v_level is null then
    raise exception 'You are not a member of this home' using errcode = '42501';
  end if;
  if not v_level = any (p_levels) then
    raise exception '% access cannot do this',
      case v_level when 'ADMIN' then 'Admin' when 'POWER' then 'Power' else 'General' end
      using errcode = '42501';
  end if;
  return v_level;
end $$;

create function public.clean_name(p_value text, p_what text) returns text
language plpgsql immutable as $$
begin
  if p_value is null or btrim(p_value) = '' then
    raise exception '% is required', p_what;
  end if;
  if length(btrim(p_value)) > 60 then
    raise exception '% must be 60 characters or fewer', p_what;
  end if;
  return regexp_replace(btrim(p_value), '\s+', ' ', 'g');
end $$;

------------------------------------------------------------------------------
-- Module 1: homes and members (F2)
------------------------------------------------------------------------------

-- One transaction inserts the home and the creator's ADMIN membership.
create function public.create_home(p_name text) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_home_id bigint;
begin
  if auth.uid() is null then
    raise exception 'Sign in first' using errcode = '28000';
  end if;
  insert into homes (name) values (clean_name(p_name, 'Home name'))
  returning home_id into v_home_id;
  insert into home_members (home_id, user_id, access_level)
  values (v_home_id, auth.uid(), 'ADMIN');
  return v_home_id;
end $$;

create function public.rename_home(p_home_id bigint, p_name text) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(p_home_id, array['ADMIN', 'POWER']);
  update homes set name = clean_name(p_name, 'Home name') where home_id = p_home_id;
end $$;

create function public.add_member(p_home_id bigint, p_email text, p_access_level text)
returns uuid
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_user_id uuid;
begin
  perform require_access(p_home_id, array['ADMIN']);
  if p_access_level not in ('ADMIN', 'POWER', 'GENERAL') then
    raise exception 'Choose an access level';
  end if;
  select user_id into v_user_id from users where email = lower(btrim(p_email));
  if v_user_id is null then
    raise exception 'No registered account uses %', btrim(p_email);
  end if;
  begin
    insert into home_members (home_id, user_id, access_level)
    values (p_home_id, v_user_id, p_access_level);
  exception when unique_violation then
    raise exception '% is already a member of this home', lower(btrim(p_email));
  end;
  return v_user_id;
end $$;

create function public.set_member_access(p_home_id bigint, p_user_id uuid, p_access_level text)
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(p_home_id, array['ADMIN']);
  if p_access_level not in ('ADMIN', 'POWER', 'GENERAL') then
    raise exception 'Choose an access level';
  end if;
  update home_members set access_level = p_access_level
   where home_id = p_home_id and user_id = p_user_id;
  if not found then
    raise exception 'That person is not a member of this home';
  end if;
end $$;

create function public.remove_member(p_home_id bigint, p_user_id uuid) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(p_home_id, array['ADMIN']);
  delete from home_members where home_id = p_home_id and user_id = p_user_id;
  if not found then
    raise exception 'That person is not a member of this home';
  end if;
end $$;

-- Deletes the signed-in account. One transaction: memberships, then the
-- users row, then the login. The final-admin trigger can stop step 1, and the
-- foreign key from control_requests (ON DELETE RESTRICT) stops step 2 for
-- anyone with switch history. Either error rolls back all three steps.
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Sign in first' using errcode = '28000';
  end if;
  delete from home_members where user_id = v_uid;
  begin
    delete from users where user_id = v_uid;
  exception when foreign_key_violation then
    raise exception 'This account has switch history, which the log keeps. Ask an admin to remove you from the home instead';
  end;
  delete from auth.users where id = v_uid;
end $$;

-- Admin picks the rooms a member may use. Replaces the member's list in one
-- transaction. The composite foreign key rejects a room from another home.
create function public.set_room_access(p_home_id bigint, p_user_id uuid, p_room_ids bigint[])
returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(p_home_id, array['ADMIN']);
  if not exists (select 1 from home_members where home_id = p_home_id and user_id = p_user_id) then
    raise exception 'That person is not a member of this home';
  end if;
  delete from room_access where home_id = p_home_id and user_id = p_user_id;
  insert into room_access (home_id, user_id, room_id)
  select p_home_id, p_user_id, r from unnest(coalesce(p_room_ids, '{}')) as r;
exception when foreign_key_violation then
  raise exception 'Choose rooms from this home';
end $$;

------------------------------------------------------------------------------
-- Module 2: rooms, switchboards and switches (F3 to F5)
------------------------------------------------------------------------------

-- Creates a room when p_room_id is null, otherwise renames it.
create function public.save_room(p_home_id bigint, p_room_id bigint, p_name text)
returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_room_id bigint;
begin
  -- Admin adds rooms. Admin and Power rename them.
  perform require_access(p_home_id, case when p_room_id is null then array['ADMIN']
                                         else array['ADMIN', 'POWER'] end);
  begin
    if p_room_id is null then
      insert into rooms (home_id, name) values (p_home_id, clean_name(p_name, 'Room name'))
      returning room_id into v_room_id;
    else
      update rooms set name = clean_name(p_name, 'Room name')
       where room_id = p_room_id and home_id = p_home_id
      returning room_id into v_room_id;
      if v_room_id is null then
        raise exception 'Room not found in this home';
      end if;
    end if;
  exception when unique_violation then
    raise exception 'This home already has a room named %', clean_name(p_name, 'Room name');
  end;
  return v_room_id;
end $$;

create function public.delete_room(p_room_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_room rooms;
begin
  select * into v_room from rooms where room_id = p_room_id for update;
  if not found then
    raise exception 'Room not found';
  end if;
  perform require_access(v_room.home_id, array['ADMIN']);
  if exists (select 1 from switchboards where room_id = p_room_id) then
    raise exception 'Delete the switchboards in % first', v_room.name;
  end if;
  if exists (select 1 from appliances where room_id = p_room_id) then
    raise exception 'Delete the appliances in % first', v_room.name;
  end if;
  begin
    delete from room_access where room_id = p_room_id;
    delete from rooms where room_id = p_room_id;
  exception when foreign_key_violation then
    raise exception 'Cannot delete % because it has activity history', v_room.name;
  end;
end $$;

-- One transaction creates the board and its numbered switches S1..Sn.
-- The count is an input only. It is never stored.
create function public.register_switchboard(
  p_room_id bigint, p_hardware_code text, p_name text, p_switch_count integer
) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_room     rooms;
  v_code     text := upper(btrim(coalesce(p_hardware_code, '')));
  v_board_id bigint;
begin
  select * into v_room from rooms where room_id = p_room_id;
  if not found then
    raise exception 'Choose a room';
  end if;
  perform require_access(v_room.home_id, array['ADMIN']);
  if v_code !~ '^[A-Z0-9][A-Z0-9-]{1,31}$' then
    raise exception 'Hardware code must be 2 to 32 letters, digits or dashes';
  end if;
  if p_switch_count is null or p_switch_count not between 1 and 12 then
    raise exception 'Switch count must be between 1 and 12';
  end if;
  begin
    insert into switchboards (room_id, hardware_code, name)
    values (p_room_id, v_code, clean_name(p_name, 'Board name'))
    returning board_id into v_board_id;
  exception when unique_violation then
    raise exception 'Hardware code % is already registered', v_code;
  end;
  insert into switches (board_id, channel_no, label)
  select v_board_id, n, 'S' || n from generate_series(1, p_switch_count) n;
  return v_board_id;
end $$;

create function public.delete_switchboard(p_board_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_board switchboards;
begin
  select * into v_board from switchboards where board_id = p_board_id for update;
  if not found then
    raise exception 'Switchboard not found';
  end if;
  perform require_access(board_home(p_board_id), array['ADMIN']);
  if exists (select 1 from appliance_assignments where board_id = p_board_id) then
    raise exception 'Unassign the appliances on % first', v_board.name;
  end if;
  begin
    delete from switches where board_id = p_board_id;
    delete from switchboards where board_id = p_board_id;
  exception when foreign_key_violation then
    raise exception 'Cannot delete % because it has activity history', v_board.name;
  end;
end $$;

create function public.update_switch(
  p_board_id bigint, p_channel_no integer, p_label text, p_is_enabled boolean
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(board_home(p_board_id), array['ADMIN']);
  -- Disabling an assigned switch keeps the assignment. The appliance just
  -- cannot be controlled until the switch is enabled again.
  update switches
     set label = clean_name(p_label, 'Switch label'),
         is_enabled = coalesce(p_is_enabled, is_enabled)
   where board_id = p_board_id and channel_no = p_channel_no;
  if not found then
    raise exception 'Switch not found';
  end if;
end $$;

create function public.add_switch(p_board_id bigint, p_label text default null)
returns smallint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_next smallint;
  v_label text;
begin
  perform require_access(board_home(p_board_id), array['ADMIN']);
  perform 1 from switchboards where board_id = p_board_id for update;
  if not found then
    raise exception 'Switchboard not found';
  end if;
  select coalesce(max(channel_no), 0) + 1 into v_next from switches where board_id = p_board_id;
  if v_next > 12 then
    raise exception 'A switchboard can have at most 12 switches';
  end if;
  v_label := coalesce(nullif(btrim(p_label), ''), 'S' || v_next);
  insert into switches (board_id, channel_no, label)
  values (p_board_id, v_next, clean_name(v_label, 'Switch label'));
  return v_next;
end $$;

create function public.delete_switch(p_board_id bigint, p_channel_no integer) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(board_home(p_board_id), array['ADMIN']);
  if exists (
    select 1 from appliance_assignments
     where board_id = p_board_id and channel_no = p_channel_no
  ) then
    raise exception 'Unassign the appliance from this switch first';
  end if;
  begin
    delete from switches where board_id = p_board_id and channel_no = p_channel_no;
    if not found then
      raise exception 'Switch not found';
    end if;
  exception when foreign_key_violation then
    raise exception 'Cannot delete this switch because it has activity history';
  end;
end $$;

------------------------------------------------------------------------------
-- Module 3: appliances and assignment (F6)
------------------------------------------------------------------------------

-- Creates (p_appliance_id null) or edits an appliance, and assigns it to the
-- chosen switch. Reassignment deletes the old row and inserts the new one in
-- this one transaction. A null switch leaves the appliance unassigned.
create function public.save_appliance(
  p_appliance_id bigint, p_room_id bigint, p_name text, p_type text,
  p_board_id bigint, p_channel_no integer
) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_room      rooms;
  v_appliance appliances;
  v_old       appliance_assignments;
  v_id        bigint;
begin
  select * into v_room from rooms where room_id = p_room_id;
  if not found then
    raise exception 'Choose a room';
  end if;
  perform require_access(v_room.home_id, array['ADMIN', 'POWER']);
  if p_type not in ('LIGHT', 'FAN', 'SOCKET', 'AC', 'OTHER') then
    raise exception 'Choose an appliance type';
  end if;
  if (p_board_id is null) <> (p_channel_no is null) then
    raise exception 'Choose a switch';
  end if;

  -- Lock the target switch before the assignment rows.
  if p_board_id is not null then
    perform 1 from switches where board_id = p_board_id and channel_no = p_channel_no for update;
    if not found then
      raise exception 'Switch not found';
    end if;
  end if;

  if p_appliance_id is null then
    insert into appliances (room_id, name, type)
    values (p_room_id, clean_name(p_name, 'Appliance name'), p_type)
    returning appliance_id into v_id;
  else
    select * into v_appliance from appliances where appliance_id = p_appliance_id for update;
    if not found or room_home(v_appliance.room_id) <> v_room.home_id then
      raise exception 'Appliance not found';
    end if;
    v_id := p_appliance_id;

    select * into v_old from appliance_assignments where appliance_id = v_id for update;
    if found and (v_old.board_id, v_old.channel_no) is distinct from (p_board_id, p_channel_no::smallint) then
      delete from appliance_assignments where appliance_id = v_id;
    end if;

    update appliances
       set room_id = p_room_id, name = clean_name(p_name, 'Appliance name'), type = p_type
     where appliance_id = v_id;
  end if;

  if p_board_id is not null and not exists (
    select 1 from appliance_assignments
     where appliance_id = v_id and board_id = p_board_id and channel_no = p_channel_no
  ) then
    begin
      insert into appliance_assignments (appliance_id, board_id, channel_no)
      values (v_id, p_board_id, p_channel_no);
    exception when unique_violation then
      raise exception 'That switch is already assigned to another appliance';
    end;
  end if;
  return v_id;
end $$;

create function public.unassign_appliance(p_appliance_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_appliance appliances;
  v_old       appliance_assignments;
begin
  select * into v_appliance from appliances where appliance_id = p_appliance_id;
  if not found then
    raise exception 'Appliance not found';
  end if;
  perform require_access(room_home(v_appliance.room_id), array['ADMIN', 'POWER']);
  select * into v_old from appliance_assignments where appliance_id = p_appliance_id for update;
  if not found then
    raise exception '% is not assigned to a switch', v_appliance.name;
  end if;
  delete from appliance_assignments where appliance_id = p_appliance_id;
end $$;

create function public.delete_appliance(p_appliance_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_appliance appliances;
begin
  select * into v_appliance from appliances where appliance_id = p_appliance_id for update;
  if not found then
    raise exception 'Appliance not found';
  end if;
  perform require_access(room_home(v_appliance.room_id), array['ADMIN', 'POWER']);
  delete from appliance_assignments where appliance_id = p_appliance_id;
  delete from appliances where appliance_id = p_appliance_id;
end $$;

------------------------------------------------------------------------------
-- Module 4: appliance control and logging
------------------------------------------------------------------------------

-- Every switch on the room's switchboards, joined with its assigned appliance.
create function public.get_room_panel(p_room_id bigint)
returns table (
  board_id bigint, board_name text, hardware_code text, channel_no smallint,
  label text, is_enabled boolean, last_confirmed_state text, last_confirmed_at timestamptz,
  appliance_id bigint, appliance_name text, appliance_type text
)
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  perform require_access(room_home(p_room_id), array['ADMIN', 'POWER', 'GENERAL']);
  if not can_use_room(p_room_id) then
    raise exception 'You do not have access to this room' using errcode = '42501';
  end if;
  return query
  select b.board_id, b.name, b.hardware_code, s.channel_no,
         s.label, s.is_enabled, s.last_confirmed_state, s.last_confirmed_at,
         ap.appliance_id, ap.name, ap.type
    from switchboards b
    join switches s on s.board_id = b.board_id
    left join appliance_assignments aa
           on aa.board_id = s.board_id and aa.channel_no = s.channel_no
    left join appliances ap
           on ap.appliance_id = aa.appliance_id
   where b.room_id = p_room_id
   order by b.name, b.board_id, s.channel_no;
end $$;

-- Switches one appliance ON or OFF and logs the request in one ACID transaction.
create function public.request_appliance(p_appliance_id bigint, p_state text)
returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid        uuid := auth.uid();
  v_appliance  appliances;
  v_assignment appliance_assignments;
  v_switch     switches;
  v_request_id bigint;
begin
  if p_state not in ('ON', 'OFF') then
    raise exception 'State must be ON or OFF';
  end if;

  select * into v_appliance from appliances where appliance_id = p_appliance_id;
  if not found then
    raise exception 'Appliance not found';
  end if;
  perform require_access(room_home(v_appliance.room_id), array['ADMIN', 'POWER', 'GENERAL']);
  if not can_use_room(v_appliance.room_id) then
    raise exception 'You do not have access to this room' using errcode = '42501';
  end if;

  select * into v_assignment from appliance_assignments where appliance_id = p_appliance_id;
  if not found then
    raise exception '% is not assigned to a switch', v_appliance.name;
  end if;

  -- Lock the switch row so concurrent toggles run one at a time.
  select * into v_switch from switches
   where board_id = v_assignment.board_id and channel_no = v_assignment.channel_no
     for update;
  if not v_switch.is_enabled then
    raise exception 'Switch % is disabled', v_switch.label;
  end if;

  insert into control_requests (actor_user_id, room_id, board_id, channel_no, requested_state)
  values (v_uid, v_appliance.room_id, v_switch.board_id, v_switch.channel_no, p_state)
  returning request_id into v_request_id;

  update switches
     set last_confirmed_state = p_state, last_confirmed_at = now()
   where board_id = v_switch.board_id and channel_no = v_switch.channel_no;

  return v_request_id;
end $$;

------------------------------------------------------------------------------
-- Privileges: signed-in users call the app functions. Helpers stay private.
------------------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.create_home(text),
  public.rename_home(bigint, text),
  public.add_member(bigint, text, text),
  public.set_member_access(bigint, uuid, text),
  public.remove_member(bigint, uuid),
  public.delete_my_account(),
  public.set_room_access(bigint, uuid, bigint[]),
  public.save_room(bigint, bigint, text),
  public.delete_room(bigint),
  public.register_switchboard(bigint, text, text, integer),
  public.delete_switchboard(bigint),
  public.update_switch(bigint, integer, text, boolean),
  public.add_switch(bigint, text),
  public.delete_switch(bigint, integer),
  public.save_appliance(bigint, bigint, text, text, bigint, integer),
  public.unassign_appliance(bigint),
  public.delete_appliance(bigint),
  public.get_room_panel(bigint),
  public.request_appliance(bigint, text)
to authenticated;
