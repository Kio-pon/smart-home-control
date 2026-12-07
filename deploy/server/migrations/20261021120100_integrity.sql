-- Rules the ERD cannot express (ERD_Group_1.pdf, Section 5.3), enforced with
-- triggers so that no client, function or console edit can bypass them.

-- Copy each new Supabase Auth account into public.users.
create function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.users (user_id, email, display_name)
  values (
    new.id,
    lower(new.email),
    coalesce(nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
             initcap(split_part(new.email, '@', 1)))
  );
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();

-- The assigned switch must be in the appliance's room, enabled, and on an
-- active board. The appliance must be active.
create function public.check_assignment() returns trigger
language plpgsql as $$
declare
  v_appliance public.appliances;
  v_board     public.switchboards;
  v_switch    public.switches;
begin
  select * into v_appliance from public.appliances where appliance_id = new.appliance_id;
  select * into v_switch from public.switches
   where board_id = new.board_id and channel_no = new.channel_no;
  select * into v_board from public.switchboards where board_id = new.board_id;

  if v_appliance.archived_at is not null then
    raise exception 'An archived appliance cannot be assigned';
  end if;
  if v_board.archived_at is not null then
    raise exception 'Switches on an archived board cannot be assigned';
  end if;
  if v_board.room_id <> v_appliance.room_id then
    raise exception 'The appliance and the switch must be in the same room';
  end if;
  if not v_switch.is_enabled then
    raise exception 'A disabled switch cannot be assigned';
  end if;
  return new;
end $$;

create trigger appliance_assignments_check
  before insert or update on public.appliance_assignments
  for each row execute function public.check_assignment();

-- An assigned appliance cannot silently move to another room.
create function public.check_appliance_move() returns trigger
language plpgsql as $$
begin
  if new.room_id <> old.room_id and exists (
    select 1 from public.appliance_assignments where appliance_id = new.appliance_id
  ) then
    raise exception 'Unassign the appliance before moving it to another room';
  end if;
  return new;
end $$;

create trigger appliances_move_check
  before update of room_id on public.appliances
  for each row execute function public.check_appliance_move();

-- The final admin of a home cannot be removed or demoted. Locking the home
-- row serialises concurrent admin changes, so two admins cannot demote each
-- other at the same moment.
create function public.protect_final_admin() returns trigger
language plpgsql as $$
begin
  if old.access_level = 'ADMIN'
     and (tg_op = 'DELETE' or new.access_level <> 'ADMIN') then
    perform 1 from public.homes where home_id = old.home_id for update;
    if not exists (
      select 1 from public.home_members
       where home_id = old.home_id
         and access_level = 'ADMIN'
         and user_id <> old.user_id
    ) then
      raise exception 'The final admin cannot be removed or demoted';
    end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

create trigger home_members_final_admin
  before update or delete on public.home_members
  for each row execute function public.protect_final_admin();

-- Action logs are append-only. A request never changes. An action changes
-- once, from PENDING to its result, and its snapshots never change.
create function public.guard_action_log() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' or tg_table_name = 'control_requests' then
    raise exception 'Action logs cannot be edited or deleted';
  end if;
  if old.status <> 'PENDING' then
    raise exception 'Action % is already resolved as %', old.action_id, old.status;
  end if;
  if (new.request_id, new.board_id, new.channel_no, new.board_name_snapshot,
      new.switch_label_snapshot, new.appliance_name_snapshot)
     is distinct from
     (old.request_id, old.board_id, old.channel_no, old.board_name_snapshot,
      old.switch_label_snapshot, old.appliance_name_snapshot) then
    raise exception 'Action log snapshots cannot be edited';
  end if;
  return new;
end $$;

create trigger control_requests_append_only
  before update or delete on public.control_requests
  for each row execute function public.guard_action_log();

create trigger switch_actions_append_only
  before update or delete on public.switch_actions
  for each row execute function public.guard_action_log();
