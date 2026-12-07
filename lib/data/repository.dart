import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// Every database call the app makes. Reads go through row-level security.
/// Writes call database functions, which recheck access on the server.
class Repository {
  SupabaseClient get _db => Supabase.instance.client;

  String? get userId => _db.auth.currentUser?.id;

  // ---- Account (F1) -------------------------------------------------------

  Future<void> signIn(String email, String password) =>
      _db.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => _db.auth.signOut();

  /// Creates the login. The trigger on auth.users inserts the users row.
  Future<void> signUp(String name, String email, String password) =>
      _db.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'display_name': name.trim()},
      );

  Future<void> deleteMyAccount() async {
    await _db.rpc('delete_my_account');
    await _db.auth.signOut(scope: SignOutScope.local); // the login is gone
  }

  Future<Profile> profile() async {
    final r = await _db
        .from('users')
        .select('user_id, email, display_name')
        .eq('user_id', userId!)
        .single();
    return Profile(
      r['user_id'] as String,
      r['email'] as String,
      r['display_name'] as String,
    );
  }

  Future<List<HomeAccess>> homes() async {
    final rows = await _db
        .from('home_members')
        .select('access_level, homes(home_id, name)')
        .eq('user_id', userId!);
    return rows.map(HomeAccess.fromRow).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  // ---- Homes and members (F2) --------------------------------------------

  Future<int> createHome(String name) async =>
      await _db.rpc('create_home', params: {'p_name': name}) as int;

  Future<void> renameHome(int homeId, String name) =>
      _db.rpc('rename_home', params: {'p_home_id': homeId, 'p_name': name});

  Future<List<Member>> members(int homeId) async {
    final rows = await _db
        .from('home_members')
        .select('user_id, access_level, users(display_name, email)')
        .eq('home_id', homeId);
    final list = rows.map(Member.fromRow).toList();
    list.sort(
      (a, b) => a.level.index != b.level.index
          ? a.level.index.compareTo(b.level.index)
          : a.name.compareTo(b.name),
    );
    return list;
  }

  /// Returns the new member's user id.
  Future<String> addMember(int homeId, String email, AccessLevel level) async =>
      await _db.rpc(
        'add_member',
        params: {
          'p_home_id': homeId,
          'p_email': email.trim(),
          'p_access_level': level.db,
        },
      ) as String;

  /// Rooms a General member may use (room_access rows).
  Future<Set<int>> roomAccess(int homeId, String userId) async {
    final rows = await _db
        .from('room_access')
        .select('room_id')
        .eq('home_id', homeId)
        .eq('user_id', userId);
    return {for (final r in rows) r['room_id'] as int};
  }

  Future<void> setRoomAccess(int homeId, String userId, Set<int> roomIds) =>
      _db.rpc(
        'set_room_access',
        params: {
          'p_home_id': homeId,
          'p_user_id': userId,
          'p_room_ids': roomIds.toList(),
        },
      );

  Future<void> setMemberAccess(int homeId, String userId, AccessLevel level) =>
      _db.rpc(
        'set_member_access',
        params: {
          'p_home_id': homeId,
          'p_user_id': userId,
          'p_access_level': level.db,
        },
      );

  Future<void> removeMember(int homeId, String userId) => _db.rpc(
    'remove_member',
    params: {'p_home_id': homeId, 'p_user_id': userId},
  );

  // ---- Rooms (F3) ----------------------------------------------------------

  Future<List<Room>> rooms(int homeId) async {
    final rows = await _db
        .from('rooms')
        .select('room_id, name, switchboards(count), appliances(count)')
        .eq('home_id', homeId)
        .order('name', ascending: true);
    return rows.map(Room.fromRow).toList();
  }

  Future<int> saveRoom(int homeId, int? roomId, String name) async =>
      await _db.rpc(
        'save_room',
        params: {'p_home_id': homeId, 'p_room_id': roomId, 'p_name': name},
      ) as int;

  Future<void> deleteRoom(int roomId) =>
      _db.rpc('delete_room', params: {'p_room_id': roomId});

  // ---- Switchboards and switches (F4, F5) --------------------------------

  Future<List<Board>> boards(int homeId) async {
    final rows = await _db
        .from('switchboards')
        .select(
          'board_id, name, hardware_code, room_id, rooms!inner(home_id, name), switches(count)',
        )
        .eq('rooms.home_id', homeId)
        .order('name', ascending: true);
    return rows.map(Board.fromRow).toList();
  }

  Future<int> registerBoard(
    int roomId,
    String code,
    String name,
    int count,
  ) async => await _db.rpc(
    'register_switchboard',
    params: {
      'p_room_id': roomId,
      'p_hardware_code': code,
      'p_name': name,
      'p_switch_count': count,
    },
  ) as int;

  Future<void> deleteBoard(int boardId) =>
      _db.rpc('delete_switchboard', params: {'p_board_id': boardId});

  Future<List<SwitchRow>> switches(int boardId) async {
    final rows = await _db
        .from('switches')
        .select(
          'board_id, channel_no, label, is_enabled, last_confirmed_state, last_confirmed_at, '
          'appliance_assignments(appliance_id)',
        )
        .eq('board_id', boardId)
        .order('channel_no', ascending: true);
    return rows.map(SwitchRow.fromRow).toList();
  }

  /// Switches on the room's boards, with the appliance each one drives.
  Future<List<SwitchRow>> roomSwitches(int roomId) async {
    final rows = await _db
        .from('switches')
        .select(
          'board_id, channel_no, label, is_enabled, last_confirmed_state, last_confirmed_at, '
          'switchboards!inner(name, room_id), appliance_assignments(appliance_id)',
        )
        .eq('switchboards.room_id', roomId)
        .order('board_id', ascending: true)
        .order('channel_no', ascending: true);
    return rows.map(SwitchRow.fromRow).toList();
  }

  Future<void> updateSwitch(
    int boardId,
    int channel,
    String label,
    bool enabled,
  ) => _db.rpc(
    'update_switch',
    params: {
      'p_board_id': boardId,
      'p_channel_no': channel,
      'p_label': label,
      'p_is_enabled': enabled,
    },
  );

  Future<int> addSwitch(int boardId, {String? label}) async => await _db.rpc(
    'add_switch',
    params: {'p_board_id': boardId, 'p_label': label},
  ) as int;

  Future<void> deleteSwitch(int boardId, int channel) => _db.rpc(
    'delete_switch',
    params: {'p_board_id': boardId, 'p_channel_no': channel},
  );

  // ---- Appliances (F6) -----------------------------------------------------

  Future<List<Appliance>> appliances(int homeId) async {
    final rows = await _db
        .from('appliances')
        .select(
          'appliance_id, name, type, room_id, rooms!inner(home_id, name), '
          'appliance_assignments(board_id, channel_no, switches(label, switchboards(name)))',
        )
        .eq('rooms.home_id', homeId)
        .order('name', ascending: true);
    return rows.map(Appliance.fromRow).toList();
  }

  Future<int> saveAppliance({
    int? applianceId,
    required int roomId,
    required String name,
    required ApplianceType type,
    int? boardId,
    int? channel,
  }) async => await _db.rpc(
    'save_appliance',
    params: {
      'p_appliance_id': applianceId,
      'p_room_id': roomId,
      'p_name': name,
      'p_type': type.db,
      'p_board_id': boardId,
      'p_channel_no': channel,
    },
  ) as int;

  Future<void> unassignAppliance(int id) =>
      _db.rpc('unassign_appliance', params: {'p_appliance_id': id});

  Future<void> deleteAppliance(int id) =>
      _db.rpc('delete_appliance', params: {'p_appliance_id': id});

  // ---- Control (F7) --------------------------------------------------------

  Future<List<PanelSwitch>> roomPanel(int roomId) async {
    final rows =
        await _db.rpc('get_room_panel', params: {'p_room_id': roomId}) as List;
    return rows
        .map((r) => PanelSwitch.fromRow(r as Map<String, dynamic>))
        .toList();
  }

  /// Switches one appliance ON or OFF and records it in control_requests.
  Future<int> requestAppliance(int applianceId, String state) async =>
      await _db.rpc(
        'request_appliance',
        params: {
          'p_appliance_id': applianceId,
          'p_state': state,
        },
      ) as int;

  // ---- Activity log (F10) --------------------------------------------------

  Future<List<LogEntry>> activity({
    required int homeId,
    int? roomId,
    String? actorId,
    String? state,
    DateTime? fromUtc,
    DateTime? toUtc,
    int? requestId,
  }) async {
    var q = _db.from('activity_log').select().eq('home_id', homeId);
    if (roomId != null) q = q.eq('room_id', roomId);
    if (actorId != null) q = q.eq('actor_user_id', actorId);
    if (state != null) q = q.eq('requested_state', state);
    if (requestId != null) q = q.eq('request_id', requestId);
    if (fromUtc != null) q = q.gte('requested_at', fromUtc.toIso8601String());
    if (toUtc != null) q = q.lt('requested_at', toUtc.toIso8601String());
    final rows = await q
        .order('requested_at', ascending: false)
        .order('request_id', ascending: false)
        .limit(300);
    return rows.map(LogEntry.fromRow).toList();
  }
}
