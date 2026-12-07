import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/shell.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';
import 'room_control_screen.dart';

/// Screen 5. An admin creates rooms. Admin and Power users rename them. Names are unique among the
/// home's rooms. Delete is rejected while boards or appliances remain.
/// Open enters Room control.
class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key, this.manage = false});
  final bool manage;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final _name = TextEditingController();
  Room? _editing;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a room name');
      return;
    }
    try {
      await app.repo.saveRoom(app.current!.homeId, _editing?.id, name);
      if (!mounted) return;
      showMessage(
        context,
        _editing == null ? '$name added.' : 'Room renamed to $name.',
      );
      setState(() {
        _editing = null;
        _error = null;
        _name.clear();
      });
      app.bump();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _delete(Room r) async {
    final ok = await confirm(
      context,
      title: 'Delete ${r.name}?',
      body: 'Remove this room from the home. Delete its switchboards and appliances first.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await app.repo.deleteRoom(r.id);
      if (mounted) showMessage(context, '${r.name} deleted.');
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _startRename(Room r) => setState(() {
    _editing = r;
    _error = null;
    _name.text = r.name;
  });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final home = app.current!;
    final admin = home.level.canSetUp;
    final renamer = home.level.canRename; // Admin adds rooms, Power renames.

    return ScreenScaffold(
      title: widget.manage ? 'Manage rooms' : 'Rooms',
      body: Loader<List<Room>>(
        key: ValueKey(home.homeId),
        load: () => app.repo.rooms(home.homeId),
        live: const Duration(seconds: 4),
        builder: (context, rooms, reload) => PageList(
          onRefresh: reload,
          children: [
            if (!widget.manage) ...[
              const CurrentHomeBar(),
              const SizedBox(height: Gap.md),
            ],
            if (widget.manage && (admin || _editing != null)) ...[
              Field(
                label: _editing == null
                    ? 'Room name'
                    : 'New name for ${_editing!.name}',
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    hintText: 'e.g. Living Room',
                    errorText: _error,
                    counterText: '',
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: BusyButton(
                      label: _editing == null ? 'Save room' : 'Rename room',
                      onPressed: _save,
                    ),
                  ),
                  if (_editing != null) ...[
                    const SizedBox(width: Gap.md),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _editing = null;
                        _error = null;
                        _name.clear();
                      }),
                      child: const Text('Cancel'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: Gap.xl),
            ],
            if (rooms.isEmpty)
              Panel(
                children: [
                  EmptyState(
                    icon: Icons.meeting_room_outlined,
                    title: 'No rooms yet',
                    body: admin
                        ? (widget.manage
                              ? 'Add the first room above, then register its switchboard in Setup.'
                              : 'Add rooms in Setup, then tap a room here to control appliances.')
                        : 'A Home Admin adds rooms. They appear here when ready.',
                  ),
                ],
              )
            else
              Panel(
                children: [
                  for (final r in rooms)
                    RowTile(
                      key: ValueKey(r.id),
                      title: r.name,
                      selected: _editing?.id == r.id,
                      subtitle: Text(_summary(r)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!widget.manage) const OpenHint('Open'),
                          if (widget.manage && renamer)
                            PopupMenuButton<String>(
                              tooltip: 'More for ${r.name}',
                              icon: const Icon(Icons.more_vert),
                              onSelected: (v) =>
                                  v == 'rename' ? _startRename(r) : _delete(r),
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'rename',
                                  child: Text('Rename'),
                                ),
                                if (admin)
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete'),
                                  ),
                              ],
                            ),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              RoomControlScreen(rooms: rooms, roomId: r.id),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _summary(Room r) {
    String n(int v, String one) => '$v ${v == 1 ? one : '${one}s'}';
    return '${n(r.boards, 'switchboard')} · ${n(r.appliances, 'appliance')}';
  }
}
