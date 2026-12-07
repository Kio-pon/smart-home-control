import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/shell.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

/// Screen 12. Filters permitted records by room, actor, action and dates.
/// Each record is one request joined with one action. Names come from the
/// current rows through joins. General users see only their own records.
/// Times show in Asia/Karachi.
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  int? _requestId;
  int? _roomId;
  String? _actorId;
  String? _state;
  late DateTimeRange _range = _defaultRange();
  final Set<int> _open = {};

  static DateTimeRange _defaultRange() {
    final today = karachiToday();
    return DateTimeRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2026, 1, 1),
      lastDate: karachiToday(),
      initialDateRange: _range,
      helpText: 'Requested between',
      saveText: 'Apply',
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final home = app.current!;
    final general = !home.level.seesAllLogs;
    if (general) _actorId = app.me!.id;
    if (app.focusRequest != null) {
      // Opened from an action result: show that request first.
      _requestId = app.focusRequest;
      app.focusRequest = null;
    }

    return ScreenScaffold(
      title: 'Activity log',
      body: Loader<(List<Room>, List<Member>)>(
        key: ValueKey(home.homeId),
        load: () async => (
          await app.repo.rooms(home.homeId),
          await app.repo.members(home.homeId),
        ),
        builder: (context, data, _) {
          final (rooms, members) = data;
          final filters = [
            _requestId,
            _roomId,
            _actorId,
            _state,
            _range.start,
            _range.end,
          ];
          return Column(
            children: [
              Expanded(
                child: Loader<List<LogEntry>>(
                  key: ValueKey(filters.join('|')),
                  load: () => app.repo.activity(
                    homeId: home.homeId,
                    requestId: _requestId,
                    roomId: _roomId,
                    actorId: _actorId,
                    state: _state,
                    fromUtc: karachiMidnightUtc(_range.start),
                    toUtc: karachiMidnightUtc(
                      _range.end.add(const Duration(days: 1)),
                    ),
                  ),
                  frame: (child) => ListView(
                    padding: const EdgeInsets.only(bottom: Gap.xl),
                    children: [
                      _filters(context, rooms, members, general),
                      child,
                    ],
                  ),
                  builder: (context, rows, reload) => PageList(
                    onRefresh: reload,
                    children: [
                      _filters(context, rooms, members, general, padded: false),
                      const SizedBox(height: Gap.sm),
                      Text(
                        rows.isEmpty
                            ? ''
                            : '${rows.length} record${rows.length == 1 ? '' : 's'}${general ? ' · yours only' : ''}',
                        style: context.text.bodySmall,
                      ),
                      const SizedBox(height: Gap.sm),
                      if (rows.isEmpty)
                        Panel(
                          children: [
                            EmptyState(
                              icon: Icons.history,
                              title: 'No records match',
                              body: general
                                  ? 'Your own ON and OFF requests appear here. Widen the dates or clear a filter.'
                                  : 'Widen the dates or clear a filter.',
                            ),
                          ],
                        )
                      else
                        Panel(
                          children: [for (final r in rows) _record(context, r)],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filters(
    BuildContext context,
    List<Room> rooms,
    List<Member> members,
    bool general, {
    bool padded = true,
  }) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CurrentHomeBar(),
        const SizedBox(height: Gap.md),
        if (_requestId != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: Row(
              children: [
                const Icon(Icons.filter_alt_outlined, size: 18),
                const SizedBox(width: Gap.sm),
                Expanded(child: Text('Request #$_requestId only')),
                TextButton(
                  onPressed: () => setState(() => _requestId = null),
                  child: const Text('Show all'),
                ),
              ],
            ),
          ),
        Field(
          label: 'Room',
          child: Choice<int?>(
            value: _roomId,
            items: [(null, 'All rooms'), for (final r in rooms) (r.id, r.name)],
            onChanged: (v) => setState(() => _roomId = v),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Field(
                label: 'Actor',
                helper: general
                    ? 'General access sees only your own records.'
                    : null,
                child: general
                    ? ReadOnlyField(
                        AppScope.read(context).me!.name,
                        icon: Icons.lock_outline,
                      )
                    : Choice<String?>(
                        value: _actorId,
                        items: [
                          (null, 'All members'),
                          for (final m in members) (m.userId, m.name),
                        ],
                        onChanged: (v) => setState(() => _actorId = v),
                      ),
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              flex: 2,
              child: Field(
                label: 'Action',
                child: Choice<String?>(
                  value: _state,
                  items: const [(null, 'All'), ('ON', 'ON'), ('OFF', 'OFF')],
                  onChanged: (v) => setState(() => _state = v),
                ),
              ),
            ),
          ],
        ),
        Field(
          label: 'Date range',
          child: OutlinedButton.icon(
            onPressed: _pickRange,
            icon: const Icon(Icons.date_range_outlined),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              foregroundColor: context.colors.onSurface,
              side: BorderSide(color: context.colors.outlineVariant),
              backgroundColor: context.colors.surface,
              textStyle: context.text.bodyLarge,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            label: Text('${fmtDate(_range.start)} to ${fmtDate(_range.end)}'),
          ),
        ),
      ],
    );
    return padded
        ? Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
            child: body,
          )
        : body;
  }

  Widget _record(BuildContext context, LogEntry r) {
    final open = _open.contains(r.requestId);
    final isOn = r.requestedState == 'ON';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowTile(
          key: ValueKey(r.requestId),
          leading: Icon(
            isOn ? Icons.toggle_on_outlined : Icons.toggle_off_outlined,
            color: context.colors.primary,
            size: 28,
          ),
          title: '${r.applianceName} · ${r.requestedState}',
          subtitle: Text(
            '${r.actorName} · ${fmtShort(r.requestedAt)} · ${r.roomName}',
          ),
          trailing: StatusTag(ActionStatus.confirmed),
          onTap: () => setState(
            () => open ? _open.remove(r.requestId) : _open.add(r.requestId),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? Container(
                  color: context.colors.surfaceContainerLow,
                  padding: const EdgeInsets.fromLTRB(
                    Gap.lg,
                    Gap.sm,
                    Gap.lg,
                    Gap.md,
                  ),
                  child: Column(
                    children: [
                      KeyValue('Actor', r.actorName),
                      KeyValue('Time', fmtDateTime(r.requestedAt)),
                      KeyValue('Request', '#${r.requestId}'),
                      KeyValue('Room', r.roomName),
                      KeyValue(
                        'Board / switch',
                        '${r.boardName} / ${r.switchLabel}',
                      ),
                      KeyValue('Appliance', r.applianceName),
                      KeyValue('State', r.requestedState),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
