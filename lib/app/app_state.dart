import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/models.dart';
import '../data/repository.dart';

/// Session-wide state: who is signed in, their homes, and the selected home.
/// [version] ticks whenever data changes, so open screens reload.
class AppState extends ChangeNotifier {
  AppState() {
    _auth = Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn ||
          e.event == AuthChangeEvent.initialSession) {
        if (e.session != null) unawaited(_loadAccount());
      } else if (e.event == AuthChangeEvent.signedOut) {
        _clear();
      }
    });
  }

  final repo = Repository();
  late final StreamSubscription<AuthState> _auth;

  Profile? me;
  List<HomeAccess> homes = [];
  HomeAccess? current;
  bool loading = false;
  Object? loadError;
  int version = 0;

  /// A request the Activity tab should show first, set by "View activity".
  int? focusRequest;

  bool get signedIn => Supabase.instance.client.auth.currentSession != null;

  /// Tells listening screens that data changed.
  void bump() {
    version++;
    notifyListeners();
  }

  Future<void> _loadAccount() async {
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      me = await repo.profile();
      await refreshHomes();
      if (current == null) {
        final last = await _lastHome();
        final match = homes.where((h) => h.homeId == last);
        current = match.isNotEmpty
            ? match.first
            : (homes.length == 1 ? homes.first : null);
      }
    } catch (e) {
      loadError = e;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> refreshHomes() async {
    homes = await repo.homes();
    if (current != null) {
      final match = homes.where((h) => h.homeId == current!.homeId);
      current = match.isEmpty ? null : match.first;
    }
    bump();
  }

  void selectHome(HomeAccess home) {
    current = home;
    bump();
    SharedPreferences.getInstance()
        .then((p) => p.setInt('home.${me?.id}', home.homeId))
        .ignore();
  }

  Future<int?> _lastHome() async {
    try {
      return (await SharedPreferences.getInstance()).getInt('home.${me?.id}');
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    await repo.signOut();
    _clear();
  }

  void _clear() {
    me = null;
    homes = [];
    current = null;
    loading = false;
    bump();
  }

  @override
  void dispose() {
    _auth.cancel();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads the state without rebuilding when it changes.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
