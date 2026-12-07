import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/app_state.dart';
import '../app/server.dart';
import '../app/theme.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

// Demo accounts are provisioned before the demonstration (Function 1).
// Build with --dart-define=DEMO_ACCOUNTS=false to hide the shortcuts.
const _showDemo = bool.fromEnvironment('DEMO_ACCOUNTS', defaultValue: true);
const _demoPassword = 'Demo@1234';

// The web build always talks to the laptop it is served from, so only the
// phone gets the server setting. --dart-define=SHOW_SERVER=true forces it.
const _forceServer = bool.fromEnvironment('SHOW_SERVER');
final _showServer = !kIsWeb || _forceServer;
const _demo = [
  ('amina@example.com', 'Amina', 'Admin'),
  ('sara@example.com', 'Sara', 'Power'),
  ('omar@example.com', 'Omar', 'General'),
  ('bilal@example.com', 'Bilal', 'No home'),
];

/// Screen 1. Email and password sign-in through Supabase Auth.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  String? _nameError, _emailError, _passwordError;
  bool _hide = true;
  bool _creating = false; // Create account mode shows the name field.

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final email = _email.text.trim();
    setState(() {
      _emailError = email.isEmpty
          ? 'Enter your email'
          : (!email.contains('@') ? 'Enter a full email address' : null);
      _passwordError = _password.text.isEmpty
          ? 'Enter your password'
          : (_creating && _password.text.length < 6
                ? 'Use at least 6 characters'
                : null);
      _nameError = _creating && _name.text.trim().isEmpty
          ? 'Enter your name'
          : null;
    });
    if (_emailError != null || _passwordError != null || _nameError != null) {
      return;
    }
    final repo = AppScope.read(context).repo;
    try {
      if (_creating) {
        await repo.signUp(_name.text, email, _password.text);
      } else {
        await repo.signIn(email, _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _passwordError = friendlyError(e));
    }
  }

  /// Fills the form with a provisioned demo account. The password is never shown.
  Future<void> _pickDemo() async {
    final email = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
              child: Text('Demo accounts', style: ctx.text.titleLarge),
            ),
            for (final (email, name, role) in _demo)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Gap.page,
                ),
                title: Text(name, style: ctx.text.titleSmall),
                subtitle: Text(email, style: ctx.text.bodySmall),
                trailing: Text(role, style: ctx.text.labelMedium),
                onTap: () => Navigator.pop(ctx, email),
              ),
            const SizedBox(height: Gap.sm),
          ],
        ),
      ),
    );
    if (email == null) return;
    setState(() {
      _email.text = email;
      _password.text = _demoPassword;
      _emailError = _passwordError = null;
    });
  }

  /// Points the app at another database address, for a phone on a new network.
  Future<void> _changeServer() async {
    final url = await showDialog<String>(
      context: context,
      builder: (_) => const _ServerDialog(),
    );
    if (url == null || url == Server.url) return;
    await Server.change(url);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Gap.page,
                Gap.xl,
                Gap.page,
                Gap.xl,
              ),
              children: [
                Text(
                  _creating ? 'Create account' : 'Sign in',
                  style: context.text.titleLarge,
                ),
                const SizedBox(height: 56),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.power_settings_new,
                      color: c.onPrimary,
                      size: 30,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.lg),
                Text(
                  'Smart Home\nControl System',
                  style: context.text.headlineMedium,
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  'Switch your appliances by name and see who switched what.',
                  style: context.text.bodyLarge!.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 40),
                AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_creating)
                        Field(
                          label: 'Name',
                          child: TextField(
                            controller: _name,
                            autofillHints: const [AutofillHints.name],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(errorText: _nameError),
                          ),
                        ),
                      Field(
                        label: 'Email',
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          onSubmitted: (_) => _passwordFocus.requestFocus(),
                          decoration: InputDecoration(
                            hintText: 'resident@example.com',
                            errorText: _emailError,
                          ),
                        ),
                      ),
                      Field(
                        label: 'Password',
                        child: TextField(
                          controller: _password,
                          focusNode: _passwordFocus,
                          obscureText: _hide,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _signIn(),
                          decoration: InputDecoration(
                            errorText: _passwordError,
                            suffixIcon: IconButton(
                              tooltip: _hide
                                  ? 'Show password'
                                  : 'Hide password',
                              icon: Icon(
                                _hide
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => setState(() => _hide = !_hide),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.sm),
                BusyButton(
                  label: _creating ? 'Create account' : 'Sign in',
                  onPressed: _signIn,
                ),
                const SizedBox(height: Gap.sm),
                TextButton(
                  onPressed: () => setState(() {
                    _creating = !_creating;
                    _nameError = _emailError = _passwordError = null;
                  }),
                  child: Text(
                    _creating
                        ? 'Have an account? Sign in'
                        : 'New here? Create an account',
                  ),
                ),
                if (_showDemo && !_creating) ...[
                  const SizedBox(height: Gap.md),
                  TextButton(
                    onPressed: _pickDemo,
                    child: const Text('Use a demo account'),
                  ),
                ],
                if (_showServer) ...[
                  const SizedBox(height: Gap.xl),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          'Server ${Server.display}',
                          style: context.text.bodySmall!.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          textStyle: context.text.labelMedium,
                        ),
                        onPressed: _changeServer,
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Owns its text controller, so it is disposed only after the dialog closes.
class _ServerDialog extends StatefulWidget {
  const _ServerDialog();

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _field = TextEditingController(text: Server.display);
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final u = Server.normalize(_field.text);
    if (u == null) {
      setState(() => _error = 'Enter an address like 10.42.0.1');
    } else {
      Navigator.pop(context, u);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Server address'),
      content: TextField(
        controller: _field,
        autofocus: true,
        autocorrect: false,
        keyboardType: TextInputType.url,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          hintText: '10.42.0.1',
          helperText:
              'The laptop running the database. Port 54321 is added for you.',
          helperMaxLines: 3,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Connect')),
      ],
    );
  }
}
