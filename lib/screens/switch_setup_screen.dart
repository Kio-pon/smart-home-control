import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

/// Screen 7. An admin selects a channel and edits its label or availability.
/// A disabled switch rejects new commands. The last confirmed state is read
/// only: it changes only through controller acknowledgments.
class SwitchSetupScreen extends StatefulWidget {
  const SwitchSetupScreen({super.key, required this.boardId});
  final int boardId;

  @override
  State<SwitchSetupScreen> createState() => _SwitchSetupScreenState();
}

class _SwitchSetupScreenState extends State<SwitchSetupScreen> {
  late int _boardId = widget.boardId;
  int _channel = 1;
  final _label = TextEditingController();
  bool _enabled = true;
  String? _labelError;
  String? _loadedFor;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _select(SwitchRow s) {
    _channel = s.channel;
    _loadedFor = '${s.boardId}/${s.channel}';
    _label.text = s.label;
    _enabled = s.enabled;
    _labelError = null;
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    if (_label.text.trim().isEmpty) {
      setState(() => _labelError = 'Enter a label, such as S1');
      return;
    }
    setState(() => _labelError = null);
    try {
      await app.repo.updateSwitch(
        _boardId,
        _channel,
        _label.text.trim(),
        _enabled,
      );
      if (mounted) {
        showMessage(
          context,
          'Switch saved${_enabled ? '' : '. It now rejects new commands'}.',
        );
      }
      _loadedFor = null;
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _addSwitch() async {
    final app = AppScope.read(context);
    try {
      final ch = await app.repo.addSwitch(_boardId);
      if (mounted) {
        setState(() {
          _channel = ch;
          _loadedFor = null;
        });
        showMessage(context, 'Switch S$ch added.');
      }
      app.bump();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteSwitch(SwitchRow s) async {
    final ok = await confirm(
      context,
      title: 'Delete ${s.label}?',
      body: 'Removes switch S${s.channel} from this board. Unassign its appliance first.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await app.repo.deleteSwitch(s.boardId, s.channel);
      if (mounted) {
        setState(() => _loadedFor = null);
        showMessage(context, '${s.label} deleted.');
      }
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
      title: 'Switch setup',
      body: Loader<(List<Board>, List<SwitchRow>)>(
        key: ValueKey(_boardId),
        load: () async =>
            (await app.repo.boards(homeId), await app.repo.switches(_boardId)),
        builder: (context, data, reload) {
          final (boards, switches) = data;
          if (switches.isEmpty) return const SizedBox.shrink();
          final current = switches.firstWhere(
            (s) => s.channel == _channel,
            orElse: () => switches.first,
          );
          if (_loadedFor != '${current.boardId}/${current.channel}') {
            _select(current);
          }
          final c = context.colors;

          return PageList(
            onRefresh: reload,
            children: [
              Field(
                label: 'Switchboard',
                child: Choice<int>(
                  value: _boardId,
                  items: [
                    for (final b in boards) (b.id, '${b.name} · ${b.roomName}'),
                  ],
                  onChanged: (v) => setState(() {
                    _boardId = v!;
                    _channel = 1;
                    _loadedFor = null;
                  }),
                ),
              ),
              GridView.count(
                crossAxisCount: switches.length > 4 ? 3 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: Gap.md,
                crossAxisSpacing: Gap.md,
                childAspectRatio: switches.length > 4 ? 1.15 : 1.6,
                children: [
                  for (final s in switches)
                    _ChannelTile(
                      row: s,
                      selected: s.channel == current.channel,
                      onTap: () => setState(() => _select(s)),
                    ),
                ],
              ),
              if (switches.length < 12) ...[
                const SizedBox(height: Gap.md),
                OutlinedButton.icon(
                  onPressed: _addSwitch,
                  icon: const Icon(Icons.add),
                  label: const Text('Add switch'),
                ),
              ],
              SectionTitle('Channel S${current.channel}'),
              Field(
                label: 'Switch label',
                child: TextField(
                  controller: _label,
                  maxLength: 60,
                  decoration: InputDecoration(
                    errorText: _labelError,
                    counterText: '',
                  ),
                ),
              ),
              Field(
                label: 'Availability',
                child: Panel(
                  children: [
                    SwitchListTile(
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                      title: Text(
                        _enabled ? 'Enabled' : 'Disabled',
                        style: context.text.titleSmall,
                      ),
                      subtitle: Text(
                        _enabled
                            ? 'Accepts ON and OFF commands.'
                            : 'Rejects new commands. Its assignment stays.',
                        style: context.text.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              Field(
                label: 'Last confirmed state',
                helper: 'Read only. Set by controller acknowledgments.',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    current.state == null
                        ? 'No report yet'
                        : '${current.state} · ${fmtDateTime(current.confirmedAt!)}',
                    style: context.text.bodyLarge,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: BusyButton(label: 'Save switch', onPressed: _save),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: BusyButton(
                      label: 'Delete switch',
                      kind: BusyKind.destructive,
                      onPressed: () => _deleteSwitch(current),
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

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.row,
    required this.selected,
    required this.onTap,
  });
  final SwitchRow row;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (IconData icon, String status) = !row.enabled
        ? (Icons.block, 'Disabled')
        : row.applianceId != null
        ? (Icons.link, 'Assigned')
        : (Icons.radio_button_unchecked, 'Free');
    final muted = !row.enabled;
    return Semantics(
      excludeSemantics: true,
      selected: selected,
      button: true,
      label: 'Channel S${row.channel}, ${row.label}, $status',
      child: Material(
        color: selected
            ? c.secondaryContainer
            : (muted ? c.surfaceContainer : c.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? c.primary : c.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The code line only adds information when the label differs.
                if (row.label != 'S${row.channel}')
                  Text('S${row.channel}', style: monoStyle(context, size: 12)),
                const Spacer(),
                Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleMedium!.copyWith(
                    color: muted ? c.onSurfaceVariant : c.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(icon, size: 14, color: c.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall!.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
