import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';
import 'switch_setup_screen.dart';

/// Screen 6. An admin picks a room and enters a name, hardware code and
/// switch count. One transaction creates the board and its switches. The
/// count is never stored: the list shows COUNT(*) over the switch rows.
class SwitchboardsScreen extends StatefulWidget {
  const SwitchboardsScreen({super.key});

  @override
  State<SwitchboardsScreen> createState() => _SwitchboardsScreenState();
}

class _SwitchboardsScreenState extends State<SwitchboardsScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  int? _roomId;
  int _count = 4;
  String? _nameError, _codeError;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Enter a board name' : null;
      _codeError =
          RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]{1,31}$').hasMatch(_code.text.trim())
          ? null
          : 'Use 2 to 32 letters, digits or dashes, like DEMO-01';
    });
    if (_roomId == null || _nameError != null || _codeError != null) return;
    try {
      await app.repo.registerBoard(
        _roomId!,
        _code.text.trim(),
        _name.text.trim(),
        _count,
      );
      if (!mounted) return;
      showMessage(
        context,
        '${_name.text.trim()} registered with switches S1 to S$_count.',
      );
      _name.clear();
      _code.clear();
      app.bump();
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyError(e);
      if (msg.contains('Hardware code')) {
        setState(() => _codeError = msg);
      } else {
        showMessage(context, msg);
      }
    }
  }

  Future<void> _delete(Board b) async {
    final ok = await confirm(
      context,
      title: 'Delete ${b.name}?',
      body: 'Remove this switchboard and its switches. Unassign its appliances first.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await app.repo.deleteBoard(b.id);
      if (mounted) showMessage(context, '${b.name} deleted.');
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
      title: 'Switchboards',
      body: Loader<(List<Room>, List<Board>)>(
        load: () async =>
            (await app.repo.rooms(homeId), await app.repo.boards(homeId)),
        builder: (context, data, reload) {
          final (rooms, boards) = data;
          if (rooms.isEmpty) {
            return const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: 'Add a room first',
              body: 'Every switchboard is installed in a room. Create rooms on the Rooms tab.',
            );
          }
          if (_roomId == null || !rooms.any((r) => r.id == _roomId)) {
            _roomId = rooms.first.id;
          }
          final here = boards.where((b) => b.roomId == _roomId).toList();
          final room = rooms.firstWhere((r) => r.id == _roomId);
          return PageList(
            onRefresh: reload,
            children: [
              Field(
                label: 'Room',
                child: Choice<int>(
                  value: _roomId,
                  items: [for (final r in rooms) (r.id, r.name)],
                  onChanged: (v) => setState(() => _roomId = v),
                ),
              ),
              Field(
                label: 'Board name',
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  decoration: InputDecoration(
                    hintText: 'e.g. Main Board',
                    errorText: _nameError,
                    counterText: '',
                  ),
                ),
              ),
              Field(
                label: 'Hardware code',
                helper: 'Printed on the switchboard. Unique across all homes.',
                child: TextField(
                  controller: _code,
                  style: monoStyle(
                    context,
                    size: 16,
                    color: context.colors.onSurface,
                  ),
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
                    LengthLimitingTextInputFormatter(32),
                  ],
                  decoration: InputDecoration(
                    hintText: 'e.g. DEMO-01',
                    errorText: _codeError,
                  ),
                ),
              ),
              Field(
                label: 'Switch count',
                helper:
                    'Creates switches S1 to S$_count. The count itself is not stored.',
                child: Choice<int>(
                  value: _count,
                  items: [for (var i = 1; i <= 12; i++) (i, '$i')],
                  onChanged: (v) => setState(() => _count = v ?? 4),
                ),
              ),
              BusyButton(label: 'Save board', onPressed: _save),
              SectionTitle('Boards in ${room.name}'),
              if (here.isEmpty)
                Text(
                  'No switchboards in this room yet.',
                  style: context.text.bodySmall,
                )
              else
                Panel(
                  children: [
                    for (final b in here)
                      RowTile(
                        key: ValueKey(b.id),
                        leading: Icon(
                          Icons.developer_board,
                          color: context.colors.primary,
                        ),
                        title: b.name,
                        subtitle: Text.rich(
                          TextSpan(
                            text: '${b.channels} switches · ',
                            children: [
                              TextSpan(text: b.code, style: monoStyle(context)),
                            ],
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const OpenHint('Switches'),
                            PopupMenuButton<String>(
                              tooltip: 'More for ${b.name}',
                              icon: const Icon(Icons.more_vert),
                              onSelected: (_) => _delete(b),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete board'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SwitchSetupScreen(boardId: b.id),
                          ),
                        ),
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
