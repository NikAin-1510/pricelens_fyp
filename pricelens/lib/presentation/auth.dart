import 'package:flutter/material.dart';

import '../services/app_services.dart';
import '../services/auth_service.dart';
import 'app_routes.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Mode { login, register, reset }

/// Login page.
///
/// Users can log in with email or Google, create an account, or get a
/// password reset email. They can also continue as a guest: guests can scan
/// and convert prices, but nothing is saved.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  _Mode _mode = _Mode.login;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;

  /// Email a reset link was sent to; shows the "check your inbox" message.
  String? _resetSentTo;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Opened from the Profile tab (back arrow) or straight after the splash.
  bool get _fromProfile => AppRoutes.observer.stack.contains(AppRoutes.profile);

  void _switchMode(_Mode mode) => setState(() {
    _mode = mode;
    _error = null;
    _resetSentTo = null;
    _password.clear();
    _confirm.clear();
  });

  Future<void> _submit(AuthService auth) async {
    if (_busy) return;
    if (_mode == _Mode.register && _password.text != _confirm.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      switch (_mode) {
        case _Mode.login:
          await auth.login(email: _email.text, password: _password.text);
        case _Mode.register:
          await auth.register(name: _name.text, email: _email.text, password: _password.text);
        case _Mode.reset:
          await auth.sendPasswordReset(_email.text);
          _resetSentTo = _email.text.trim();
      }
      if (!mounted) return;
      if (_mode == _Mode.reset) {
        setState(() => _busy = false);
      } else {
        if (_mode == _Mode.register) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 6),
              content: Text('Account created. We sent a link to ${_email.text.trim()} to confirm your email.'),
            ),
          );
        }
        _leave();
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  Future<void> _google(AuthService auth) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.loginWithGoogle();
      if (mounted) _leave();
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  void _leave() => AppRoutes.go(context, _fromProfile ? AppRoutes.profile : AppRoutes.home);

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final p = Palette.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return AppScaffold(
      showNav: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(showBack: _fromProfile),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + keyboard),
              children: [
                ScreenTitle(
                  title: switch (_mode) {
                    _Mode.login => 'Welcome back',
                    _Mode.register => 'Create account',
                    _Mode.reset => 'Reset password',
                  },
                ),
                const SizedBox(height: 16),
                PLCard(
                  padding: const EdgeInsets.all(20),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _resetSentTo != null ? _resetSent(p) : _form(s.auth, p),
                    ),
                  ),
                ),
                if (_mode != _Mode.reset) ...[
                  const SizedBox(height: 20),
                  _orDivider(p),
                  const SizedBox(height: 20),
                  _GoogleButton(onTap: _busy ? null : () => _google(s.auth)),
                  const SizedBox(height: 12),
                  OutlinePillButton(
                    label: 'Continue as guest',
                    icon: Icons.person_outline,
                    onTap: () => AppRoutes.go(context, AppRoutes.home),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Guests can scan and convert prices. Nothing is saved after the app is closed.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: p.textSub, height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _form(AuthService auth, Palette p) {
    final passwordToggle = IconButton(
      tooltip: _showPassword ? 'Hide password' : 'Show password',
      icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: p.textSub),
      onPressed: () => setState(() => _showPassword = !_showPassword),
    );
    return [
      if (_mode == _Mode.reset) ...[
        Text(
          'Enter the email you registered with and we will send you a link to set a new password.',
          style: TextStyle(fontSize: 12, color: p.textSub, height: 1.5),
        ),
        const SizedBox(height: 16),
      ],
      Align(alignment: Alignment.centerRight, child: RequiredNote()),
      if (_mode == _Mode.register) ...[
        _label('NAME', p),
        PLTextField(
          controller: _name,
          hint: 'Enter your name',
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
        ),
        const SizedBox(height: 14),
      ],
      _label('EMAIL', p),
      PLTextField(
        controller: _email,
        hint: 'Enter your email',
        keyboardType: TextInputType.emailAddress,
        textInputAction: _mode == _Mode.reset ? TextInputAction.done : TextInputAction.next,
        autofillHints: const [AutofillHints.email],
        onSubmitted: _mode == _Mode.reset ? (_) => _submit(auth) : null,
      ),
      if (_mode != _Mode.reset) ...[
        const SizedBox(height: 14),
        _label('PASSWORD', p),
        PLTextField(
          controller: _password,
          hint: _mode == _Mode.register
              ? 'At least ${AuthService.minPasswordLength} characters'
              : 'Enter your password',
          obscureText: !_showPassword,
          suffix: passwordToggle,
          textInputAction: _mode == _Mode.register ? TextInputAction.next : TextInputAction.done,
          autofillHints: [_mode == _Mode.register ? AutofillHints.newPassword : AutofillHints.password],
          onSubmitted: _mode == _Mode.login ? (_) => _submit(auth) : null,
        ),
      ],
      if (_mode == _Mode.register) ...[
        const SizedBox(height: 14),
        _label('CONFIRM PASSWORD', p),
        PLTextField(
          controller: _confirm,
          hint: 'Re-type your password',
          obscureText: !_showPassword,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(auth),
        ),
      ],
      if (_mode == _Mode.login)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => _switchMode(_Mode.reset),
            child: Text(
              'Forgot password?',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.accent),
            ),
          ),
        )
      else
        const SizedBox(height: 16),
      if (_error != null) ...[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 16, color: Brand.red),
            const SizedBox(width: 6),
            Expanded(
              child: Text(_error!, style: TextStyle(fontSize: 12, color: Brand.red, height: 1.4)),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
      GradientButton(
        label: _busy
            ? 'Please wait…'
            : switch (_mode) {
                _Mode.login => 'Log in',
                _Mode.register => 'Create account',
                _Mode.reset => 'Send reset link',
              },
        onTap: _busy ? null : () => _submit(auth),
      ),
      const SizedBox(height: 8),
      _switchLink(p),
    ];
  }

  List<Widget> _resetSent(Palette p) {
    return [
      Icon(Icons.mark_email_read_outlined, size: 40, color: Brand.greenDark),
      const SizedBox(height: 12),
      Text(
        'Check your email',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.text),
      ),
      const SizedBox(height: 6),
      Text(
        'If $_resetSentTo has a PriceLens account, a password reset link is on its way. '
        'Open it to set a new password, then log in. Check your spam folder if you cannot find it. '
        'Accounts made with Google do not need a password: use Continue with Google.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: p.textSub, height: 1.5),
      ),
      const SizedBox(height: 16),
      GradientButton(label: 'Back to log in', onTap: () => _switchMode(_Mode.login)),
    ];
  }

  Widget _switchLink(Palette p) {
    final (question, action, target) = switch (_mode) {
      _Mode.login => ('New to PriceLens?', 'Register', _Mode.register),
      _Mode.register => ('Already have an account?', 'Log in', _Mode.login),
      _Mode.reset => ('Remembered it?', 'Back to log in', _Mode.login),
    };
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(question, style: TextStyle(fontSize: 12, color: p.textSub)),
        TextButton(
          onPressed: () => _switchMode(target),
          child: Text(
            action,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.accent),
          ),
        ),
      ],
    );
  }

  Widget _label(String text, Palette p) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Caption(text, color: p.textSub, required: true),
  );

  Widget _orDivider(Palette p) => Row(
    children: [
      Expanded(child: Divider(color: p.cardBorder)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text('or', style: TextStyle(fontSize: 11, color: p.textSub)),
      ),
      Expanded(child: Divider(color: p.cardBorder)),
    ],
  );
}

/// "Continue with Google" in Google's own white-button style.
class _GoogleButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _GoogleButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: 'Continue with Google',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: StadiumBorder(side: BorderSide(color: p.isDark ? Colors.white24 : const Color(0xFFDADCE0))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'G',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF4285F4), height: 1),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Continue with Google',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: onTap == null ? Colors.black38 : const Color(0xFF1F1F1F),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
