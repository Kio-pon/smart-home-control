import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/widgets.dart';

/// Screen 8. An admin or Power user creates or edits an appliance and assigns
/// it a free switch in the same room. Reassignment replaces the old
/// assignment in one transaction. Unassign deletes the assignment row.
/// Delete removes the assignment and deletes the appliance.
class AppliancesScreen extends StatefulWidget {
  const AppliancesScreen({super.key});

  @override
  State<AppliancesScreen> createState() => _AppliancesScreenState();
}

class _AppliancesScreenState extends State<AppliancesScreen> {
  static const _new = 0;
  final _scroll = ScrollController();
  final _name = TextEditingController();
  int _selected = _new;
  // Which saved state the form was filled from. Includes the assignment, so the
  // form refills when a save lands, not only when another appliance is picked.
  String? _loadedFor;
  ApplianceType _type = ApplianceType.light;
  int? _roomId;
  String? _switchKey;
  String? _nameError;

  @override
  void dispose() {
    _scroll.dispose();
    _name.dispose();
    super.dispose();
  }

  static String _stateKey(Appliance? a) => a == null
      ? 'new'
      : '${a.id}|${a.name}|${a.type.name}|${a.roomId}|${a.boardId}|${a.channel}';

  void _load(Appliance? a, List<Room> rooms) {
    _loadedFor = _stateKey(a);
    _nameError = null;
    if (a == null) {
      _name.clear();
      _type = ApplianceType.light;
      _roomId ??= rooms.isEmpty ? null : rooms.first.id;
      _switchKey = null;
    } else {
      _name.text = a.name;
      _type = a.type;
      _roomId = a.roomId;
      _switchKey = a.assigned ? '${a.boardId}:${a.channel}' : null;
    }
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Enter an appliance name');
      return;
    }
    final parts = _switchKey?.split(':');
    try {
      final id = await app.repo.saveAppliance(
        applianceId: _selected == _new ? null : _selected,
        roomId: _roomId!,
        name: _name.text.trim(),
        type: _type,
        boardId: parts == null ? null : int.parse(parts[0]),
        channel: parts == null ? null : int.parse(parts[1]),
      );
      if (!mounted) return;
      showMessage(
        context,
        parts == null ? 'Appliance saved, not assigned.' : 'Assignment saved.',
      );
      setState(() {
        _selected = id;
        _loadedFor = null;
      });
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _unassign(Appliance a) async {
    final app = AppScope.read(context);
    try {
      await app.repo.unassignAppliance(a.id);
      if (!mounted) return;
      showMessage(
        context,
        '${a.name} unassigned. It cannot be controlled until reassigned.',
      );
      _loadedFor = null;
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete(Appliance a) async {
    final ok = await confirm(
      context,
      title: 'Delete ${a.name}?',
      body: 'Removes this appliance and frees its switch.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await app.repo.deleteAppliance(a.id);
      if (!mounted) return;
      showMessage(context, '${a.name} deleted.');
      setState(() {
        _selected = _new;
        _loadedFor = null;
      });
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final homeId = app.current!.homeId;
    return ScreenScaffold(
      title: 'Appliance assignment',
      body: Loader<(List<Room>, List<Appliance>)>(
        load: () async =>
            (await app.repo.rooms(homeId), await app.repo.appliances(homeId)),
        builder: (context, data, reload) {
          final (rooms, appliances) = data;
          if (rooms.isEmpty) {
            return const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: 'Add a room first',
              body: 'Appliances live in rooms. A Home Admin creates rooms on the Rooms tab.',
            );
          }
          if (_selected != _new && !appliances.any((a) => a.id == _selected)) {
            _selected = _new;
          }
          final current = _selected == _new
              ? null
              : appliances.firstWhere((a) => a.id == _selected);
          if (_loadedFor != _stateKey(current)) _load(current, rooms);
          if (!rooms.any((r) => r.id == _roomId)) _roomId = rooms.first.id;

          return ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(
              Gap.page,
              Gap.sm,
              Gap.page,
              Gap.xxl,
            ),
            children: [
              Field(
                label: 'Appliance',
                child: Choice<int>(
                  value: _selected,
                  items: [
                    (_new, 'New appliance'),
                    for (final a in appliances)
                      (a.id, '${a.name} · ${a.roomName}'),
                  ],
                  onChanged: (v) => setState(() => _selected = v ?? _new),
                ),
              ),
              Field(
                label: 'Name',
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  decoration: InputDecoration(
                    hintText: 'e.g. Ceiling Light',
                    errorText: _nameError,
                    counterText: '',
                  ),
                ),
              ),
              Field(
                label: 'Type',
                child: Choice<ApplianceType>(
                  value: _type,
                  items: [for (final t in ApplianceType.values) (t, t.label)],
                  onChanged: (v) => setState(() => _type = v!),
                ),
              ),
              Field(
                label: 'Room',
                child: Choice<int>(
                  value: _roomId,
                  items: [for (final r in rooms) (r.id, r.name)],
                  onChanged: (v) => setState(() {
                    _roomId = v;
                    _switchKey = null;
                  }),
                ),
              ),
              Loader<List<SwitchRow>>(
                key: ValueKey('switches-$_roomId'),
                padded: false,
                skeletonRows: 1,
                load: () => app.repo.roomSwitches(_roomId!),
                builder: (context, switches, _) {
                  final free = switches
                      .where(
                        (s) => s.applianceId == null
                            ? s.enabled
                            : s.applianceId == current?.id,
                      )
                      .toList();
                  if (_switchKey != null &&
                      !free.any(
                        (s) => '${s.boardId}:${s.channel}' == _switchKey,
                      )) {
                    _switchKey = null;
                  }
                  return Field(
                    label: 'Switch',
                    helper: free.isEmpty
                        ? 'No free, enabled switch in this room. Register a board or free a switch.'
                        : 'Lists only free, enabled switches in this room.',
                    child: Choice<String?>(
                      value: _switchKey,
                      items: [
                        (null, 'Not assigned'),
                        for (final s in free)
                          (
                            '${s.boardId}:${s.channel}',
                            '${s.boardName} / ${s.label}${s.applianceId == null ? ' (free)' : ' (current)'}',
                          ),
                      ],
                      onChanged: (v) => setState(() => _switchKey = v),
                    ),
                  );
                },
              ),
              BusyButton(label: 'Save assignment', onPressed: _save),
              if (current != null) ...[
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: BusyButton(
                        label: 'Unassign',
                        kind: BusyKind.outlined,
                        onPressed: current.assigned
                            ? () => _unassign(current)
                            : null,
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: BusyButton(
                        label: 'Delete',
                        kind: BusyKind.destructive,
                        onPressed: () => _delete(current),
                      ),
                    ),
                  ],
                ),
              ],
              SectionTitle(
                'Appliances in this home',
                trailing: Text(
                  '${appliances.length}',
                  style: context.text.bodySmall,
                ),
              ),
              if (appliances.isEmpty)
                Text(
                  'None yet. Create the first one above.',
                  style: context.text.bodySmall,
                )
              else
                Panel(
                  children: [
                    for (final a in appliances)
                      RowTile(
                        key: ValueKey(a.id),
                        selected: a.id == _selected,
                        leading: Icon(
                          applianceIcon(a.type),
                          color: context.colors.primary,
                        ),
                        title: a.name,
                        subtitle: Text('${a.roomName} · ${a.switchText}'),
                        trailing: a.assigned
                            ? null
                            : Tag(
                                'Unassigned',
                                fg: context.colors.onSurfaceVariant,
                              ),
                        onTap: () {
                          setState(() => _selected = a.id);
                          _scroll.animateTo(
                            0,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOutCubic,
                          );
                        },
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
