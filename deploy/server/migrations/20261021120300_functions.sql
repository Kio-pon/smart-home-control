-- Server functions for every write in the app. Each runs as one transaction,
-- derives the actor from auth.uid(), and rechecks the actor's access level.
-- Errors raised here reach the app as readable messages.

-- Seconds a command may wait for a controller acknowledgment.
create function public.ack_timeout() returns interval
language sql immutable as $$ select interval '10 seconds' $$;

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

-- Marks commands that outlived the timeout as UNCONFIRMED. No acknowledgment
-- is never treated as success. Optional filters narrow the sweep to a room.
create function public.expire_stale_actions(p_room_id bigint default null) returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_count integer;
begin
  update switch_actions a
     set status = 'UNCONFIRMED'
    from control_requests r
   where r.request_id = a.request_id
     and a.status = 'PENDING'
     and r.requested_at < now() - ack_timeout()
     and (p_room_id is null or r.room_id = p_room_id)
     and my_access(room_home(r.room_id)) is not null;
  get diagnostics v_count = row_count;
  return v_count;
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
  perform require_access(p_home_id, array['ADMIN']);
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
  perform require_access(p_home_id, array['ADMIN']);
  begin
    if p_room_id is null then
      insert into rooms (home_id, name) values (p_home_id, clean_name(p_name, 'Room name'))
      returning room_id into v_room_id;
    else
      update rooms set name = clean_name(p_name, 'Room name')
       where room_id = p_room_id and home_id = p_home_id and archived_at is null
      returning room_id into v_room_id;
      if v_room_id is null then
        raise exception 'That room is archived or belongs to another home';
      end if;
    end if;
  exception when unique_violation then
    raise exception 'This home already has a room named %', clean_name(p_name, 'Room name');
  end;
  return v_room_id;
end $$;

create function public.archive_room(p_room_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_room rooms;
begin
  select * into v_room from rooms where room_id = p_room_id for update;
  if not found then
    raise exception 'Room not found';
  end if;
  perform require_access(v_room.home_id, array['ADMIN']);
  if v_room.archived_at is not null then
    raise exception '% is already archived', v_room.name;
  end if;
  if exists (select 1 from switchboards where room_id = p_room_id and archived_at is null) then
    raise exception 'Archive the switchboards in % first', v_room.name;
  end if;
  if exists (select 1 from appliances where room_id = p_room_id and archived_at is null) then
    raise exception 'Archive the appliances in % first', v_room.name;
  end if;
  update rooms set archived_at = now() where room_id = p_room_id;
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
  if v_room.archived_at is not null then
    raise exception '% is archived', v_room.name;
  end if;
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

create function public.archive_switchboard(p_board_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_board switchboards;
begin
  select * into v_board from switchboards where board_id = p_board_id for update;
  if not found then
    raise exception 'Switchboard not found';
  end if;
  perform require_access(board_home(p_board_id), array['ADMIN']);
  if v_board.archived_at is not null then
    raise exception '% is already archived', v_board.name;
  end if;
  perform expire_stale_actions(v_board.room_id);
  if exists (select 1 from appliance_assignments where board_id = p_board_id) then
    raise exception 'Unassign the appliances on % first', v_board.name;
  end if;
  if exists (select 1 from switch_actions where board_id = p_board_id and status = 'PENDING') then
    raise exception '% has a pending command. Try again when it resolves', v_board.name;
  end if;
  update switchboards set archived_at = now() where board_id = p_board_id;
end $$;

create function public.update_switch(
  p_board_id bigint, p_channel_no integer, p_label text, p_is_enabled boolean
) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform require_access(board_home(p_board_id), array['ADMIN']);
  if exists (select 1 from switchboards where board_id = p_board_id and archived_at is not null) then
    raise exception 'This switchboard is archived';
  end if;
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

------------------------------------------------------------------------------
-- Module 3: appliances and assignment (F6)
------------------------------------------------------------------------------

create function public.has_pending(p_board_id bigint, p_channel_no integer) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (
    select 1 from switch_actions
     where board_id = p_board_id and channel_no = p_channel_no and status = 'PENDING'
  )
$$;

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
  if v_room.archived_at is not null then
    raise exception '% is archived', v_room.name;
  end if;
  if p_type not in ('LIGHT', 'FAN', 'SOCKET', 'AC', 'OTHER') then
    raise exception 'Choose an appliance type';
  end if;
  if (p_board_id is null) <> (p_channel_no is null) then
    raise exception 'Choose a switch';
  end if;
  perform expire_stale_actions(p_room_id);

  -- Lock the target switch before the assignment rows (same order as control).
  if p_board_id is not null then
    perform 1 from switches where board_id = p_board_id and channel_no = p_channel_no for update;
    if not found then
      raise exception 'Switch not found';
    end if;
    if has_pending(p_board_id, p_channel_no) then
      raise exception 'That switch has a pending command. Try again when it resolves';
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
    if v_appliance.archived_at is not null then
      raise exception '% is archived', v_appliance.name;
    end if;
    v_id := p_appliance_id;

    select * into v_old from appliance_assignments where appliance_id = v_id for update;
    if found and (v_old.board_id, v_old.channel_no) is distinct from (p_board_id, p_channel_no::smallint) then
      if has_pending(v_old.board_id, v_old.channel_no) then
        raise exception '% has a pending command. Try again when it resolves', v_appliance.name;
      end if;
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
  perform expire_stale_actions(v_appliance.room_id);
  select * into v_old from appliance_assignments where appliance_id = p_appliance_id for update;
  if not found then
    raise exception '% is not assigned to a switch', v_appliance.name;
  end if;
  if has_pending(v_old.board_id, v_old.channel_no) then
    raise exception '% has a pending command. Try again when it resolves', v_appliance.name;
  end if;
  delete from appliance_assignments where appliance_id = p_appliance_id;
end $$;

create function public.archive_appliance(p_appliance_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_appliance appliances;
  v_old       appliance_assignments;
begin
  select * into v_appliance from appliances where appliance_id = p_appliance_id for update;
  if not found then
    raise exception 'Appliance not found';
  end if;
  perform require_access(room_home(v_appliance.room_id), array['ADMIN', 'POWER']);
  if v_appliance.archived_at is not null then
    raise exception '% is already archived', v_appliance.name;
  end if;
  perform expire_stale_actions(v_appliance.room_id);
  select * into v_old from appliance_assignments where appliance_id = p_appliance_id for update;
  if found then
    if has_pending(v_old.board_id, v_old.channel_no) then
      raise exception '% has a pending command. Try again when it resolves', v_appliance.name;
    end if;
    delete from appliance_assignments where appliance_id = p_appliance_id;
  end if;
  update appliances set archived_at = now() where appliance_id = p_appliance_id;
end $$;

------------------------------------------------------------------------------
-- Module 4: control and acknowledgments (F7 to F9)
------------------------------------------------------------------------------

-- Every switch on the room's active boards, with its appliance and any
-- pending command. Any member may read it, so a General user still sees that
-- another member's command is pending. Sweeps timed-out commands first.
create function public.get_room_panel(p_room_id bigint)
returns table (
  board_id bigint, board_name text, hardware_code text, channel_no smallint,
  label text, is_enabled boolean, last_confirmed_state text, last_confirmed_at timestamptz,
  appliance_id bigint, appliance_name text, appliance_type text,
  pending_action_id bigint, pending_state text, pending_since timestamptz
)
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  perform require_access(room_home(p_room_id), array['ADMIN', 'POWER', 'GENERAL']);
  perform expire_stale_actions(p_room_id);
  return query
  select b.board_id, b.name, b.hardware_code, s.channel_no,
         s.label, s.is_enabled, s.last_confirmed_state, s.last_confirmed_at,
         ap.appliance_id, ap.name, ap.type,
         pa.action_id, pr.requested_state, pr.requested_at
    from switchboards b
    join switches s on s.board_id = b.board_id
    left join appliance_assignments aa
           on aa.board_id = s.board_id and aa.channel_no = s.channel_no
    left join appliances ap
           on ap.appliance_id = aa.appliance_id and ap.archived_at is null
    left join switch_actions pa
           on pa.board_id = s.board_id and pa.channel_no = s.channel_no and pa.status = 'PENDING'
    left join control_requests pr on pr.request_id = pa.request_id
   where b.room_id = p_room_id and b.archived_at is null
   order by b.name, b.board_id, s.channel_no;
end $$;

-- F7. One request of type SINGLE and one PENDING action, in one transaction.
-- Calling again with the same client token returns the original request.
create function public.request_appliance(p_appliance_id bigint, p_state text, p_client_token uuid)
returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid        uuid := auth.uid();
  v_request_id bigint;
  v_appliance  appliances;
  v_assignment appliance_assignments;
  v_switch     switches;
  v_board      switchboards;
  v_room       rooms;
begin
  if p_state not in ('ON', 'OFF') then
    raise exception 'State must be ON or OFF';
  end if;
  if p_client_token is null then
    raise exception 'A client token is required';
  end if;
  select request_id into v_request_id from control_requests
   where actor_user_id = v_uid and client_token = p_client_token;
  if found then
    return v_request_id;
  end if;

  select * into v_appliance from appliances where appliance_id = p_appliance_id;
  if not found then
    raise exception 'Appliance not found';
  end if;
  perform require_access(room_home(v_appliance.room_id), array['ADMIN', 'POWER', 'GENERAL']);
  if v_appliance.archived_at is not null then
    raise exception '% is archived', v_appliance.name;
  end if;

  select * into v_assignment from appliance_assignments where appliance_id = p_appliance_id;
  if not found then
    raise exception '% is not assigned to a switch', v_appliance.name;
  end if;
  -- Lock the switch, then recheck the assignment under the lock.
  select * into v_switch from switches
   where board_id = v_assignment.board_id and channel_no = v_assignment.channel_no
     for update;
  perform 1 from appliance_assignments
   where appliance_id = p_appliance_id
     and board_id = v_switch.board_id and channel_no = v_switch.channel_no
     for update;
  if not found then
    raise exception '% was reassigned. Refresh and try again', v_appliance.name;
  end if;
  -- A retry that waited on the lock sees the original request now.
  select request_id into v_request_id from control_requests
   where actor_user_id = v_uid and client_token = p_client_token;
  if found then
    return v_request_id;
  end if;
  if not v_switch.is_enabled then
    raise exception 'Switch % is disabled', v_switch.label;
  end if;
  select * into v_board from switchboards where board_id = v_switch.board_id;
  if v_board.archived_at is not null then
    raise exception '% is archived', v_board.name;
  end if;

  perform expire_stale_actions(v_appliance.room_id);
  if has_pending(v_switch.board_id, v_switch.channel_no) then
    raise exception '% already has a pending command', v_appliance.name;
  end if;

  select * into v_room from rooms where room_id = v_appliance.room_id;
  insert into control_requests (actor_user_id, room_id, request_type, requested_state,
                                client_token, actor_name_snapshot, room_name_snapshot)
  values (v_uid, v_room.room_id, 'SINGLE', p_state, p_client_token,
          (select display_name from users where user_id = v_uid), v_room.name)
  on conflict (actor_user_id, client_token) do nothing
  returning request_id into v_request_id;
  if v_request_id is null then
    -- A concurrent retry with this token committed first.
    select request_id into v_request_id from control_requests
     where actor_user_id = v_uid and client_token = p_client_token;
    return v_request_id;
  end if;

  insert into switch_actions (request_id, board_id, channel_no, board_name_snapshot,
                              switch_label_snapshot, appliance_name_snapshot)
  values (v_request_id, v_switch.board_id, v_switch.channel_no, v_board.name,
          v_switch.label, v_appliance.name);
  return v_request_id;
end $$;

-- F8. The complex transaction. The app sends the switches the user reviewed.
-- The server locks the room's switches and assignments, recomputes the
-- eligible set, rejects a stale review, and commits one ROOM_ALL_OFF request
-- with one PENDING action per switch. Any failure rolls back every row.
create function public.room_all_off(
  p_room_id bigint, p_board_ids bigint[], p_channel_nos integer[], p_client_token uuid
) returns bigint
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_uid        uuid := auth.uid();
  v_room       rooms;
  v_request_id bigint;
  v_eligible   integer;
begin
  if p_client_token is null then
    raise exception 'A client token is required';
  end if;
  select request_id into v_request_id from control_requests
   where actor_user_id = v_uid and client_token = p_client_token;
  if found then
    return v_request_id;
  end if;

  select * into v_room from rooms where room_id = p_room_id;
  if not found then
    raise exception 'Room not found';
  end if;
  perform require_access(v_room.home_id, array['ADMIN', 'POWER', 'GENERAL']);
  if v_room.archived_at is not null then
    raise exception '% is archived', v_room.name;
  end if;
  if coalesce(cardinality(p_board_ids), 0) = 0
     or cardinality(p_board_ids) <> cardinality(p_channel_nos) then
    raise exception 'Review the room before confirming';
  end if;

  perform expire_stale_actions(p_room_id);

  -- Lock in key order: switches, then assignments.
  perform 1 from switches s join switchboards b on b.board_id = s.board_id
   where b.room_id = p_room_id and b.archived_at is null
   order by s.board_id, s.channel_no
     for update of s;
  perform 1 from appliance_assignments aa join switchboards b on b.board_id = aa.board_id
   where b.room_id = p_room_id
   order by aa.board_id, aa.channel_no
     for update of aa;
  -- A retry that waited on the locks sees the original request now.
  select request_id into v_request_id from control_requests
   where actor_user_id = v_uid and client_token = p_client_token;
  if found then
    return v_request_id;
  end if;

  drop table if exists pg_temp.eligible;
  create temporary table eligible on commit drop as
  select s.board_id, s.channel_no, b.name as board_name, s.label, ap.name as appliance_name
    from switches s
    join switchboards b on b.board_id = s.board_id and b.archived_at is null
    join appliance_assignments aa on aa.board_id = s.board_id and aa.channel_no = s.channel_no
    join appliances ap on ap.appliance_id = aa.appliance_id and ap.archived_at is null
   where b.room_id = p_room_id
     and s.is_enabled
     and not has_pending(s.board_id, s.channel_no);

  if exists (
    (select board_id, channel_no::integer from eligible
     except
     select * from unnest(p_board_ids, p_channel_nos))
    union all
    (select * from unnest(p_board_ids, p_channel_nos)
     except
     select board_id, channel_no::integer from eligible)
  ) then
    raise exception 'The room changed after your review. Review it again'
      using errcode = '40001';
  end if;
  select count(*) into v_eligible from eligible;

  insert into control_requests (actor_user_id, room_id, request_type, requested_state,
                                client_token, actor_name_snapshot, room_name_snapshot)
  values (v_uid, p_room_id, 'ROOM_ALL_OFF', 'OFF', p_client_token,
          (select display_name from users where user_id = v_uid), v_room.name)
  on conflict (actor_user_id, client_token) do nothing
  returning request_id into v_request_id;
  if v_request_id is null then
    select request_id into v_request_id from control_requests
     where actor_user_id = v_uid and client_token = p_client_token;
    return v_request_id;
  end if;

  insert into switch_actions (request_id, board_id, channel_no, board_name_snapshot,
                              switch_label_snapshot, appliance_name_snapshot)
  select v_request_id, board_id, channel_no, board_name, label, appliance_name
    from eligible
   order by board_id, channel_no;
  return v_request_id;
end $$;

-- F9. The controller reports the state it applied for one action. The action
-- and the switch's last confirmed state change together. A report after the
-- timeout, or for an action that is already resolved, changes nothing.
-- The demo simulator calls this with the requesting member's session, so the
-- caller must be the request's actor or an admin of the home.
create function public.controller_ack(
  p_action_id bigint, p_reported_state text, p_applied boolean default true
) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_action  switch_actions;
  v_request control_requests;
  v_status  text;
begin
  if p_reported_state is not null and p_reported_state not in ('ON', 'OFF') then
    raise exception 'Reported state must be ON or OFF';
  end if;
  select * into v_action from switch_actions where action_id = p_action_id for update;
  if not found then
    raise exception 'Action not found';
  end if;
  select * into v_request from control_requests where request_id = v_action.request_id;
  if v_request.actor_user_id is distinct from auth.uid() then
    perform require_access(room_home(v_request.room_id), array['ADMIN']);
  end if;
  if v_action.status <> 'PENDING' then
    return v_action.status;
  end if;
  if v_request.requested_at < now() - ack_timeout() then
    update switch_actions set status = 'UNCONFIRMED' where action_id = p_action_id;
    return 'UNCONFIRMED';
  end if;

  v_status := case when p_applied and p_reported_state = v_request.requested_state
                   then 'CONFIRMED' else 'FAILED' end;
  update switch_actions
     set status = v_status, reported_state = p_reported_state, reported_at = now()
   where action_id = p_action_id;
  if p_reported_state is not null then
    update switches
       set last_confirmed_state = p_reported_state, last_confirmed_at = now()
     where board_id = v_action.board_id and channel_no = v_action.channel_no;
  end if;
  return v_status;
end $$;

------------------------------------------------------------------------------
-- Privileges: signed-in users call the app functions. Helpers stay private.
------------------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.expire_stale_actions(bigint),
  public.create_home(text),
  public.rename_home(bigint, text),
  public.add_member(bigint, text, text),
  public.set_member_access(bigint, uuid, text),
  public.remove_member(bigint, uuid),
  public.save_room(bigint, bigint, text),
  public.archive_room(bigint),
  public.register_switchboard(bigint, text, text, integer),
  public.archive_switchboard(bigint),
  public.update_switch(bigint, integer, text, boolean),
  public.save_appliance(bigint, bigint, text, text, bigint, integer),
  public.unassign_appliance(bigint),
  public.archive_appliance(bigint),
  public.get_room_panel(bigint),
  public.request_appliance(bigint, text, uuid),
  public.room_all_off(bigint, bigint[], integer[], uuid),
  public.controller_ack(bigint, text, boolean)
to authenticated;
