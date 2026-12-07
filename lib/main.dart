import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app_state.dart';
import 'app/server.dart';
import 'app/shell.dart';
import 'app/theme.dart';
import 'screens/sign_in_screen.dart';

// Supplied at build time: flutter run --dart-define-from-file=config/local.json
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Server.buildUrl.isEmpty || Server.anonKey.isEmpty) {
    runApp(const _MissingConfig());
    return;
  }
  await Server.load();
  await Supabase.initialize(url: Server.url, publishableKey: Server.anonKey);
  runApp(const _Root());
}

/// Owns the session state, and rebuilds it when the server address changes.
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  AppState _state = AppState();

  @override
  void initState() {
    super.initState();
    Server.onChange = _connect;
  }

  Future<void> _connect(String url) async {
    final old = _state;
    await Supabase.instance.dispose();
    await Supabase.initialize(url: url, publishableKey: Server.anonKey);
    if (!mounted) return;
    setState(() => _state = AppState());
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    Server.onChange = null;
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SmartHomeApp(key: ObjectKey(_state), state: _state);
}

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Smart Home',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final Widget page;
    if (!app.signedIn) {
      page = const SignInScreen();
    } else if (app.me == null) {
      page = Scaffold(
        body: Center(
          child: app.loadError == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(Gap.page),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Signed in, but your account could not load.',
                        style: context.text.titleMedium,
                      ),
                      const SizedBox(height: Gap.lg),
                      OutlinedButton(
                        onPressed: app.signOut,
                        child: const Text('Back to sign in'),
                      ),
                    ],
                  ),
                ),
        ),
      );
    } else {
      page = const HomeShell();
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: page,
    );
  }
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: buildTheme(Brightness.light),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'This build has no database settings.\n\n'
              'Run it with --dart-define-from-file=config/local.json '
              '(or config/hosted.json).',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
