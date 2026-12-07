/// Plain data classes built from Supabase rows. Names follow the ERD.
library;

enum AccessLevel {
  admin('ADMIN', 'Home Admin', 'Admin'),
  power('POWER', 'Home User (Power)', 'Power'),
  general('GENERAL', 'Home User (General)', 'General');

  const AccessLevel(this.db, this.label, this.short);
  final String db, label, short;

  static AccessLevel parse(String v) => values.firstWhere((l) => l.db == v);

  bool get canSetUp => this == admin;
  bool get canAssign => this == admin || this == power;
  bool get canRename => this == admin || this == power;
  bool get seesAllLogs => this == admin || this == power;

  String get description => switch (this) {
    admin => 'Manages the home, members, rooms, boards, switches and appliances. Controls appliances and sees every log.',
    power => 'Controls every room. Renames the home and rooms, and manages appliances. Sees every log. Cannot add rooms, boards or members.',
    general => 'Controls only the rooms an admin gives them, for example a child\'s bedroom. Sees only their own log records.',
  };
}

enum ApplianceType {
  light('LIGHT', 'Light'),
  fan('FAN', 'Fan'),
  socket('SOCKET', 'Socket'),
  ac('AC', 'Air conditioner'),
  other('OTHER', 'Other');

  const ApplianceType(this.db, this.label);
  final String db, label;

  static ApplianceType parse(String v) => values.firstWhere((t) => t.db == v);
}

enum ActionStatus {
  pending('PENDING', 'Pending'),
  confirmed('CONFIRMED', 'Confirmed'),
  failed('FAILED', 'Failed'),
  unconfirmed('UNCONFIRMED', 'Unconfirmed');

  const ActionStatus(this.db, this.label);
  final String db, label;

  static ActionStatus parse(String v) => values.firstWhere((s) => s.db == v);
}

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String);

class Profile {
  Profile(this.id, this.email, this.name);
  final String id, email, name;
}

class HomeAccess {
  HomeAccess(this.homeId, this.name, this.level);
  final int homeId;
  final String name;
  final AccessLevel level;

  factory HomeAccess.fromRow(Map<String, dynamic> r) => HomeAccess(
    r['homes']['home_id'] as int,
    r['homes']['name'] as String,
    AccessLevel.parse(r['access_level'] as String),
  );
}

class Member {
  Member(this.userId, this.name, this.email, this.level);
  final String userId, name, email;
  final AccessLevel level;

  factory Member.fromRow(Map<String, dynamic> r) => Member(
    r['user_id'] as String,
    r['users']['display_name'] as String,
    r['users']['email'] as String,
    AccessLevel.parse(r['access_level'] as String),
  );
}

class Room {
  Room(this.id, this.name, {this.boards = 0, this.appliances = 0});
  final int id;
  final String name;
  final int boards, appliances;

  factory Room.fromRow(Map<String, dynamic> r) => Room(
    r['room_id'] as int,
    r['name'] as String,
    boards: _count(r['switchboards']),
    appliances: _count(r['appliances']),
  );
}

int _count(Object? embedded) => embedded is List && embedded.isNotEmpty
    ? (embedded.first['count'] as int? ?? 0)
    : 0;

class Board {
  Board(
    this.id,
    this.name,
    this.code,
    this.roomId,
    this.roomName,
    this.channels,
  );
  final int id, roomId, channels;
  final String name, code, roomName;

  factory Board.fromRow(Map<String, dynamic> r) => Board(
    r['board_id'] as int,
    r['name'] as String,
    r['hardware_code'] as String,
    r['room_id'] as int,
    r['rooms']['name'] as String,
    _count(r['switches']),
  );
}

class SwitchRow {
  SwitchRow({
    required this.boardId,
    required this.channel,
    required this.label,
    required this.enabled,
    this.state,
    this.confirmedAt,
    this.boardName = '',
    this.applianceId,
  });

  final int boardId, channel;
  final String label, boardName;
  final bool enabled;
  final String? state;
  final DateTime? confirmedAt;
  final int? applianceId;

  factory SwitchRow.fromRow(Map<String, dynamic> r) {
    final assignment = r['appliance_assignments'];
    final assigned = assignment is List
        ? (assignment.isEmpty ? null : assignment.first)
        : assignment;
    return SwitchRow(
      boardId: r['board_id'] as int,
      channel: r['channel_no'] as int,
      label: r['label'] as String,
      enabled: r['is_enabled'] as bool,
      state: r['last_confirmed_state'] as String?,
      confirmedAt: _time(r['last_confirmed_at']),
      boardName:
          (r['switchboards'] as Map<String, dynamic>?)?['name'] as String? ??
          '',
      applianceId: (assigned as Map<String, dynamic>?)?['appliance_id'] as int?,
    );
  }
}

class Appliance {
  Appliance(
    this.id,
    this.name,
    this.type,
    this.roomId,
    this.roomName, {
    this.boardId,
    this.channel,
    this.boardName,
    this.switchLabel,
  });
  final int id, roomId;
  final String name, roomName;
  final ApplianceType type;
  final int? boardId, channel;
  final String? boardName, switchLabel;

  bool get assigned => boardId != null;
  String get switchText =>
      assigned ? '$boardName / $switchLabel' : 'Not assigned';

  factory Appliance.fromRow(Map<String, dynamic> r) {
    final a = r['appliance_assignments'];
    final m =
        (a is List ? (a.isEmpty ? null : a.first) : a) as Map<String, dynamic>?;
    final sw = m?['switches'] as Map<String, dynamic>?;
    return Appliance(
      r['appliance_id'] as int,
      r['name'] as String,
      ApplianceType.parse(r['type'] as String),
      r['room_id'] as int,
      r['rooms']['name'] as String,
      boardId: m?['board_id'] as int?,
      channel: m?['channel_no'] as int?,
      boardName:
          (sw?['switchboards'] as Map<String, dynamic>?)?['name'] as String?,
      switchLabel: sw?['label'] as String?,
    );
  }
}

/// One switch on the Room control screen, from get_room_panel().
class PanelSwitch {
  PanelSwitch.fromRow(Map<String, dynamic> r)
    : boardId = r['board_id'] as int,
      boardName = r['board_name'] as String,
      hardwareCode = r['hardware_code'] as String,
      channel = r['channel_no'] as int,
      label = r['label'] as String,
      enabled = r['is_enabled'] as bool,
      state = r['last_confirmed_state'] as String?,
      confirmedAt = _time(r['last_confirmed_at']),
      applianceId = r['appliance_id'] as int?,
      applianceName = r['appliance_name'] as String?,
      applianceType = r['appliance_type'] == null
          ? null
          : ApplianceType.parse(r['appliance_type'] as String);

  final int boardId, channel;
  final String boardName, hardwareCode, label;
  final bool enabled;
  final String? state, applianceName;
  final DateTime? confirmedAt;
  final int? applianceId;
  final ApplianceType? applianceType;

  bool get assigned => applianceId != null;
  bool get controllable => assigned && enabled;
  bool get isOn => state == 'ON';
}

/// One row of the activity_log view: one control request with joined names.
class LogEntry {
  LogEntry.fromRow(Map<String, dynamic> r)
    : requestId = r['request_id'] as int,
      roomId = r['room_id'] as int,
      actorId = r['actor_user_id'] as String,
      actorName = r['actor_name'] as String,
      requestedAt = _time(r['requested_at'])!,
      requestedState = r['requested_state'] as String,
      roomName = r['room_name'] as String,
      boardId = r['board_id'] as int,
      channel = r['channel_no'] as int,
      boardName = r['board_name'] as String,
      switchLabel = r['switch_label'] as String,
      applianceName = r['appliance_name'] as String;

  final int requestId, roomId, boardId, channel;
  final String actorId,
      actorName,
      requestedState,
      roomName,
      boardName,
      switchLabel,
      applianceName;
  final DateTime requestedAt;
}
