import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/shell.dart';
import '../app/theme.dart';
import '../ui/widgets.dart';

/// Screen 2. Every home where the user has a membership row, with the access
/// level. Create home inserts the home and an ADMIN membership together.
class HomesScreen extends StatelessWidget {
  const HomesScreen({super.key});

  Future<void> _deleteAccount(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Delete your account?',
      body:
          'This removes your login and your home memberships. Accounts with switch history are kept for the activity log.',
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await AppScope.read(context).repo.deleteMyAccount();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _create(BuildContext context) async {
    final app = AppScope.read(context);
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CreateHomeSheet(),
    );
    if (name == null || !context.mounted) return;
    try {
      final id = await app.repo.createHome(name);
      await app.refreshHomes();
      app.selectHome(app.homes.firstWhere((h) => h.homeId == id));
      if (context.mounted) {
        showMessage(context, '$name created. You are its Home Admin.');
        HomeShell.goTab(context, 3);
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me!;
    return ScreenScaffold(
      title: 'Homes',
      body: PageList(
        onRefresh: app.refreshHomes,
        children: [
          Text(
            'Signed in as ${me.name} · ${me.email}',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: Gap.md),
          if (app.homes.isEmpty)
            const Panel(
              children: [
                EmptyState(
                  icon: Icons.home_work_outlined,
                  title: 'No homes yet',
                  body: 'Create a home to set it up, or ask a Home Admin to add you by email.',
                ),
              ],
            )
          else
            Panel(
              children: [
                for (final h in app.homes)
                  RowTile(
                    key: ValueKey(h.homeId),
                    title: h.name,
                    selected: app.current?.homeId == h.homeId,
                    leading: Icon(
                      app.current?.homeId == h.homeId
                          ? Icons.home
                          : Icons.home_outlined,
                      color: context.colors.primary,
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: LevelTag(h.level),
                      ),
                    ),
                    trailing: const OpenHint('Open'),
                    onTap: () {
                      app.selectHome(h);
                      HomeShell.goTab(context, 1);
                    },
                  ),
              ],
            ),
          const SizedBox(height: Gap.xl),
          FilledButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.add),
            label: const Text('Create home'),
          ),
          const SizedBox(height: Gap.md),
          BusyButton(
            label: 'Sign out',
            kind: BusyKind.outlined,
            onPressed: app.signOut,
          ),
          const SizedBox(height: Gap.sm),
          TextButton(
            onPressed: () => _deleteAccount(context),
            child: const Text('Delete my account'),
          ),
        ],
      ),
    );
  }
}

class _CreateHomeSheet extends StatefulWidget {
  const _CreateHomeSheet();

  @override
  State<_CreateHomeSheet> createState() => _CreateHomeSheetState();
}

class _CreateHomeSheetState extends State<_CreateHomeSheet> {
  final _name = TextEditingController();
  String? _error;

  void _submit() {
    final v = _name.text.trim();
    if (v.isEmpty) {
      setState(() => _error = 'Enter a name for the home');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Gap.page,
        0,
        Gap.page,
        Gap.page + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Create home', style: context.text.titleLarge),
          const SizedBox(height: Gap.xs),
          Text('You become its Home Admin.', style: context.text.bodySmall),
          const SizedBox(height: Gap.lg),
          Field(
            label: 'Home name',
            child: TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              maxLength: 60,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'e.g. Garden Home',
                errorText: _error,
                counterText: '',
              ),
            ),
          ),
          FilledButton(onPressed: _submit, child: const Text('Create home')),
        ],
      ),
    );
  }
}
