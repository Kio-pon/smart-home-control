import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/widgets.dart';

/// Screen 9. Each tile shows the switch's last confirmed state. A switch with
/// a PENDING action shows Pending and cannot be toggled until the controller
/// answers. Turn all off opens the review screen.
class RoomControlScreen extends StatefulWidget {
  const RoomControlScreen({
    super.key,
    required this.rooms,
    required this.roomId,
  });
  final List<Room> rooms;
  final int roomId;

  @override
  State<RoomControlScreen> createState() => _RoomControlScreenState();
}

class _RoomControlScreenState extends State<RoomControlScreen> {
  late int _roomId = widget.roomId;
  final Set<String> _sending = {};

  Room get _room => widget.rooms.firstWhere((r) => r.id == _roomId);

  Future<void> _toggle(
    PanelSwitch s,
    List<PanelSwitch> panel,
    Future<void> Function() reload,
  ) async {
    if (!s.enabled) {
      showMessage(
        context,
        '${s.label} is disabled. A Home Admin can enable it in Switch setup.',
      );
      return;
    }
    final app = AppScope.read(context);
    final key = '${s.boardId}:${s.channel}';
    final want = s.isOn ? 'OFF' : 'ON';
    setState(() => _sending.add(key));
    try {
      await app.repo.requestAppliance(s.applianceId!, want);
      await reload();
    } catch (e) {
      if (mounted) showError(context, e);
      await reload();
    } finally {
      if (mounted) setState(() => _sending.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ScreenScaffold(
      title: 'Room control',
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
            child: Field(
              label: 'Room',
              child: Choice<int>(
                value: _roomId,
                items: [for (final r in widget.rooms) (r.id, r.name)],
                onChanged: (v) => setState(() => _roomId = v!),
              ),
            ),
          ),
          Expanded(
            child: Loader<List<PanelSwitch>>(
              key: ValueKey(_roomId),
              load: () => app.repo.roomPanel(_roomId),
              builder: (context, panel, reload) =>
                  _panel(context, panel, reload),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(
    BuildContext context,
    List<PanelSwitch> panel,
    Future<void> Function() reload,
  ) {
    final boards = <int, List<PanelSwitch>>{};
    for (final s in panel) {
      boards.putIfAbsent(s.boardId, () => []).add(s);
    }
    return PageList(
      onRefresh: reload,
      children: [
        if (panel.isEmpty)
          EmptyState(
            icon: Icons.developer_board_off_outlined,
            title: 'No switchboards in ${_room.name}',
            body: 'A Home Admin registers a board in Setup, then assigns appliances to its switches.',
          ),
        for (final entry in boards.entries) ...[
          SectionTitle(
            entry.value.first.boardName,
            top: Gap.xs,
            trailing: Text(
              entry.value.first.hardwareCode,
              style: monoStyle(context, size: 12),
            ),
          ),
          GridView.count(
            crossAxisCount: MediaQuery.sizeOf(context).width > 520 ? 3 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: Gap.md,
            crossAxisSpacing: Gap.md,
            // Tiles grow taller with the system text size so names never clip.
            childAspectRatio:
                1.3 /
                (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 2.2),
            children: [
              for (final s in entry.value)
                _ControlTile(
                  key: ValueKey('${s.boardId}:${s.channel}'),
                  s: s,
                  sending: _sending.contains('${s.boardId}:${s.channel}'),
                  onToggle: s.assigned ? () => _toggle(s, panel, reload) : null,
                ),
            ],
          ),
          const SizedBox(height: Gap.lg),
        ],
        if (panel.isNotEmpty)
          Text(
            'Tap any appliance tile to switch it ON or OFF. Every toggle is recorded in the activity log.',
            style: context.text.bodySmall,
          ),
      ],
    );
  }
}

class _ControlTile extends StatelessWidget {
  const _ControlTile({
    super.key,
    required this.s,
    required this.sending,
    required this.onToggle,
  });
  final PanelSwitch s;
  final bool sending;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final st = context.status;
    final waiting = sending;
    final on = s.isOn && s.assigned && s.enabled;

    final (Color bg, Color border, Color fg) = switch (true) {
      _ when !s.assigned || !s.enabled => (
        c.surfaceContainer,
        c.surfaceContainer,
        c.onSurfaceVariant,
      ),
      _ when waiting => (c.surface, st.pending, c.onSurface),
      _ when on => (
        c.primaryContainer,
        c.primaryContainer,
        c.onPrimaryContainer,
      ),
      _ => (c.surface, c.outlineVariant, c.onSurface),
    };

    final String stateText;
    final Color stateColor;
    if (!s.assigned) {
      stateText = 'Unassigned';
      stateColor = c.onSurfaceVariant;
    } else if (!s.enabled) {
      stateText = 'Disabled';
      stateColor = c.onSurfaceVariant;
    } else if (sending) {
      stateText = 'Updating';
      stateColor = st.pending;
    } else {
      stateText = s.state ?? 'OFF';
      stateColor = on ? c.onPrimaryContainer : c.onSurfaceVariant;
    }

    final reduce = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: onToggle != null,
      toggled: s.assigned && s.enabled && !waiting ? on : null,
      label: '${s.label}, ${s.applianceName ?? 'no appliance'}, $stateText',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: waiting ? 1.5 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        s.label,
                        style: monoStyle(
                          context,
                          size: 12,
                          color: fg.withValues(alpha: 0.8),
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        applianceIcon(s.applianceType),
                        size: 20,
                        color: fg.withValues(alpha: 0.85),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Expanded(
                    child: Text(
                      s.applianceName ?? 'Free switch',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall!.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            stateText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.labelLarge!.copyWith(
                              color: stateColor,
                            ),
                          ),
                        ),
                        if (waiting)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: st.pending,
                              ),
                            ),
                          )
                        else if (s.assigned && s.enabled)
                          ExcludeFocus(
                            child: Switch(
                              value: on,
                              onChanged: (_) => onToggle?.call(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
