import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/theme.dart';
import '../data/models.dart';
import '../ui/widgets.dart';
import 'appliances_screen.dart';
import 'member_access_screen.dart';
import 'rooms_screen.dart';
import 'switchboards_screen.dart';

/// Screen 3. Setup opens here. An admin edits the home name and manages
/// members. The buttons open Member access, Switchboards and Appliances.
class HomeMembersScreen extends StatefulWidget {
  const HomeMembersScreen({super.key});

  @override
  State<HomeMembersScreen> createState() => _HomeMembersScreenState();
}

class _HomeMembersScreenState extends State<HomeMembersScreen> {
  final _name = TextEditingController();
  int? _nameFor;
  String? _nameError;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final app = AppScope.read(context);
    final home = app.current!;
    if (_name.text.trim().isEmpty) {
      setState(() => _nameError = 'Enter a home name');
      return;
    }
    setState(() => _nameError = null);
    try {
      await app.repo.renameHome(home.homeId, _name.text);
      await app.refreshHomes();
      if (mounted) showMessage(context, 'Home name saved.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final home = app.current!;
    final level = home.level;
    if (_nameFor != home.homeId) {
      _nameFor = home.homeId;
      _name.text = home.name;
    }

    return ScreenScaffold(
      title: 'Home and members',
      body: Loader<List<Member>>(
        key: ValueKey(home.homeId),
        load: () => app.repo.members(home.homeId),
        live: const Duration(seconds: 4),
        builder: (context, members, reload) => PageList(
          onRefresh: reload,
          children: [
            if (level.canRename) ...[
              Field(
                label: 'Home name',
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 60,
                  decoration: InputDecoration(
                    errorText: _nameError,
                    counterText: '',
                  ),
                ),
              ),
              BusyButton(label: 'Save home', onPressed: _saveName),
            ] else
              Panel(
                children: [
                  RowTile(
                    title: home.name,
                    leading: Icon(
                      Icons.home_outlined,
                      color: context.colors.primary,
                    ),
                    subtitle: const Text(
                      'Only a Home Admin or Power user can rename the home. Only an Admin changes members.',
                    ),
                    trailing: LevelTag(level),
                  ),
                ],
              ),
            SectionTitle(
              'Members',
              trailing: Text(
                '${members.length}',
                style: context.text.bodySmall,
              ),
            ),
            Panel(
              children: [
                for (final m in members)
                  RowTile(
                    key: ValueKey(m.userId),
                    title: m.userId == app.me!.id ? '${m.name} (you)' : m.name,
                    subtitle: Text(m.email),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        LevelTag(m.level),
                        if (level.canSetUp)
                          Icon(
                            Icons.chevron_right,
                            color: context.colors.onSurfaceVariant,
                          ),
                      ],
                    ),
                    onTap: level.canSetUp
                        ? () => _open(
                            MemberAccessScreen(
                              homeId: home.homeId,
                              member: m,
                              admins: _admins(members),
                            ),
                          )
                        : null,
                  ),
              ],
            ),
            if (level.canSetUp) ...[
              const SizedBox(height: Gap.md),
              OutlinedButton.icon(
                onPressed: () => _open(
                  MemberAccessScreen(
                    homeId: home.homeId,
                    admins: _admins(members),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Add member'),
              ),
            ],
            const SectionTitle('Rooms, hardware and appliances'),
            if (level.canAssign)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _open(const RoomsScreen(manage: true)),
                    icon: const Icon(Icons.meeting_room_outlined),
                    label: const Text('Rooms'),
                  ),
                  const SizedBox(height: Gap.md),
                  Row(
                    children: [
                      if (level.canSetUp) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _open(const SwitchboardsScreen()),
                            child: const Text('Switchboards'),
                          ),
                        ),
                        const SizedBox(width: Gap.md),
                      ],
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _open(const AppliancesScreen()),
                          child: const Text('Appliances'),
                        ),
                      ),
                    ],
                  ),
                ],
              )
            else
              Text(
                'Only a Home Admin or Power user can change rooms, switchboards, or appliances.',
                style: context.text.bodySmall,
              ),
          ],
        ),
      ),
    );
  }

  int _admins(List<Member> members) =>
      members.where((m) => m.level == AccessLevel.admin).length;
}
