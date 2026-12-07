import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

/// Screen 4. An admin adds a registered user by email or changes a member's
/// access level. A General member also gets the rooms they may use.
/// Remove deletes the membership, unless it is the final admin.
class MemberAccessScreen extends StatefulWidget {
  const MemberAccessScreen({
    super.key,
    required this.homeId,
    this.member,
    required this.admins,
  });

  final int homeId;
  final Member? member;
  final int admins;

  @override
  State<MemberAccessScreen> createState() => _MemberAccessScreenState();
}

class _MemberAccessScreenState extends State<MemberAccessScreen> {
  final _email = TextEditingController();
  late AccessLevel _level = widget.member?.level ?? AccessLevel.general;
  String? _emailError;
  List<Room> _rooms = const [];
  Set<int> _granted = {};

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  Future<void> _loadRooms() async {
    final repo = AppScope.read(context).repo;
    final rooms = await repo.rooms(widget.homeId);
    final granted = widget.member == null
        ? <int>{}
        : await repo.roomAccess(widget.homeId, widget.member!.userId);
    if (mounted) {
      setState(() {
        _rooms = rooms;
        _granted = granted;
      });
    }
  }

  bool get _editing => widget.member != null;
  bool get _finalAdmin =>
      _editing &&
      widget.member!.level == AccessLevel.admin &&
      widget.admins <= 1;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    try {
      String userId;
      if (_editing) {
        userId = widget.member!.userId;
        await app.repo.setMemberAccess(widget.homeId, userId, _level);
      } else {
        final email = _email.text.trim();
        if (!email.contains('@')) {
          setState(
            () => _emailError = 'Enter the email of a registered account',
          );
          return;
        }
        setState(() => _emailError = null);
        userId = await app.repo.addMember(widget.homeId, email, _level);
      }
      if (_level == AccessLevel.general) {
        await app.repo.setRoomAccess(widget.homeId, userId, _granted);
      }
      await app.refreshHomes();
      if (!mounted) return;
      showMessage(
        context,
        _editing ? 'Access saved.' : 'Member added as ${_level.short}.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      if (!_editing) {
        setState(() => _emailError = friendlyError(e));
      } else {
        showError(context, e);
      }
    }
  }

  Future<void> _remove() async {
    final m = widget.member!;
    final ok = await confirm(
      context,
      title: 'Remove ${m.name}?',
      body:
          '${m.name} loses access to this home. Their past actions stay in the activity log.',
      action: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final app = AppScope.read(context);
    try {
      await app.repo.removeMember(widget.homeId, m.userId);
      await app.refreshHomes();
      if (!mounted) return;
      showMessage(context, '${m.name} removed.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    return ScreenScaffold(
      title: _editing ? 'Member access' : 'Add member',
      body: PageList(
        children: [
          if (m == null)
            Field(
              label: 'Registered email',
              helper: 'The person must already have an account.',
              child: TextField(
                controller: _email,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'e.g. omar@example.com',
                  errorText: _emailError,
                ),
              ),
            )
          else
            Panel(
              children: [
                RowTile(
                  title: m.name,
                  subtitle: Text(m.email),
                  leading: CircleAvatar(
                    backgroundColor: context.colors.secondaryContainer,
                    foregroundColor: context.colors.onSecondaryContainer,
                    child: Text(m.name.characters.first),
                  ),
                ),
              ],
            ),
          SectionTitle('Access level', top: m == null ? Gap.sm : Gap.xl),
          RadioGroup<AccessLevel>(
            groupValue: _level,
            onChanged: (v) => setState(() => _level = v!),
            child: Panel(
              children: [
                for (final l in AccessLevel.values)
                  RadioListTile<AccessLevel>(
                    value: l,
                    enabled: !_finalAdmin || l == AccessLevel.admin,
                    title: Text(l.label, style: context.text.titleSmall),
                    subtitle: Text(
                      l.description,
                      style: context.text.bodySmall,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm,
                      vertical: Gap.xs,
                    ),
                  ),
              ],
            ),
          ),
          if (_level == AccessLevel.general) ...[
            const SectionTitle('Rooms they can control'),
            Panel(
              children: [
                if (_rooms.isEmpty)
                  const ListTile(title: Text('No rooms yet'))
                else
                  for (final r in _rooms)
                    CheckboxListTile(
                      value: _granted.contains(r.id),
                      title: Text(r.name, style: context.text.titleSmall),
                      onChanged: (on) => setState(
                        () => on! ? _granted.add(r.id) : _granted.remove(r.id),
                      ),
                    ),
              ],
            ),
          ],
          if (_finalAdmin)
            Padding(
              padding: const EdgeInsets.only(top: Gap.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 18,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'The final admin cannot be removed or demoted. Make another member an admin first.',
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Gap.xl),
          BusyButton(
            label: _editing ? 'Save access' : 'Add member',
            onPressed: _save,
          ),
          if (_editing) ...[
            const SizedBox(height: Gap.md),
            BusyButton(
              label: 'Remove member',
              kind: BusyKind.destructive,
              onPressed: _finalAdmin ? null : _remove,
            ),
          ],
        ],
      ),
    );
  }
}
