import 'package:flutter/material.dart';

import '../screens/activity_log_screen.dart';
import '../screens/home_members_screen.dart';
import '../screens/homes_screen.dart';
import '../screens/rooms_screen.dart';
import '../ui/widgets.dart';
import 'app_state.dart';
import 'theme.dart';

/// Bottom navigation with Homes, Rooms, Activity and Setup. Each tab keeps
/// its own back stack. System Back pops inside the tab first.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Switches tab from anywhere inside the shell.
  static void goTab(BuildContext context, int index) =>
      context.findAncestorStateOfType<_HomeShellState>()?._select(index);

  /// Opens the Activity tab filtered to one request.
  static void openActivity(BuildContext context, int requestId) {
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    if (shell == null) return;
    AppScope.read(context).focusRequest = requestId;
    shell._keys[2].currentState?.popUntil((r) => r.isFirst);
    shell._select(2);
    AppScope.read(context).bump();
  }

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _keys = List.generate(4, (_) => GlobalKey<NavigatorState>());
  int _index = 0;
  int? _homeId;

  void _select(int i) {
    if (i == _index) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _index = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final home = app.current?.homeId;
    if (home != _homeId) {
      // A different home makes the other tabs' open screens stale.
      _homeId = home;
      for (final k in _keys.skip(1)) {
        k.currentState?.popUntil((r) => r.isFirst);
      }
    }

    Widget tab(int i, Widget root) => Offstage(
      offstage: _index != i,
      child: TickerMode(
        enabled: _index == i,
        child: Navigator(
          key: _keys[i],
          onGenerateRoute: (s) =>
              MaterialPageRoute(settings: s, builder: (_) => root),
        ),
      ),
    );

    return NavigatorPopHandler(
      onPopWithResult: (_) {
        final nav = _keys[_index].currentState!;
        if (nav.canPop()) {
          nav.pop();
        } else if (_index != 0) {
          setState(() => _index = 0);
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            tab(0, const HomesScreen()),
            tab(1, const _NeedsHome(child: RoomsScreen())),
            tab(2, const _NeedsHome(child: ActivityLogScreen())),
            tab(3, const _NeedsHome(child: HomeMembersScreen())),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Homes',
            ),
            NavigationDestination(
              icon: Icon(Icons.meeting_room_outlined),
              selectedIcon: Icon(Icons.meeting_room),
              label: 'Rooms',
            ),
            NavigationDestination(icon: Icon(Icons.history), label: 'Activity'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Setup'),
          ],
        ),
      ),
    );
  }
}

/// Tabs other than Homes need a selected home.
class _NeedsHome extends StatelessWidget {
  const _NeedsHome({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppScope.of(context).current != null) return child;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: EmptyState(
            icon: Icons.home_work_outlined,
            title: 'Choose a home first',
            body: 'Rooms, activity and setup belong to one home. Pick it on the Homes tab.',
            action: FilledButton(
              onPressed: () => HomeShell.goTab(context, 0),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
              ),
              child: const Text('Go to Homes'),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows which home the Rooms, Activity and Setup tabs belong to, with a way
/// back to Homes to switch. The app reopens the last home used on this device,
/// or the only home when there is one, so this makes that choice visible.
class CurrentHomeBar extends StatelessWidget {
  const CurrentHomeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final home = app.current;
    if (home == null) return const SizedBox.shrink();
    final c = context.colors;
    return Semantics(
      container: true,
      label: 'Current home ${home.name}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.sm),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.home, color: c.primary),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(home.name, style: context.text.titleSmall),
                  const SizedBox(height: 2),
                  LevelTag(home.level),
                ],
              ),
            ),
            TextButton(
              onPressed: () => HomeShell.goTab(context, 0),
              child: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }
}
