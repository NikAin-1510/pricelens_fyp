import 'package:flutter/material.dart';

import '../services/app_services.dart';
import '../services/auth_service.dart';
import 'theme.dart';
import 'widgets.dart';

/// Lets a logged-in email user pick a new password without the
/// "Forgot password" email. Shows a confirmation once it is changed.
Future<void> showChangePassword(BuildContext context) async {
  final changed = await showPLSheet<bool>(context, builder: (_) => const _ChangePasswordForm());
  if (changed == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your password has been changed.')));
  }
}

class _ChangePasswordForm extends StatefulWidget {
  const _ChangePasswordForm();

  @override
  State<_ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<_ChangePasswordForm> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _show = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppServices.of(
        context,
      ).auth.changePassword(current: _current.text, next: _next.text, confirm: _confirm.text);
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Caption(text, color: p.textSub),
    );

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(
            title: 'Change password',
            subtitle: 'Enter your current password, then choose a new one.',
            trailing: IconButton(
              tooltip: _show ? 'Hide passwords' : 'Show passwords',
              onPressed: () => setState(() => _show = !_show),
              icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: p.textSub),
            ),
          ),
          label('CURRENT PASSWORD'),
          PLTextField(
            controller: _current,
            hint: 'Your current password',
            obscureText: !_show,
            autofocus: true,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.password],
          ),
          const SizedBox(height: 14),
          label('NEW PASSWORD'),
          PLTextField(
            controller: _next,
            hint: 'At least ${AuthService.minPasswordLength} characters',
            obscureText: !_show,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
          ),
          const SizedBox(height: 14),
          label('CONFIRM NEW PASSWORD'),
          PLTextField(
            controller: _confirm,
            hint: 'Type it again',
            obscureText: !_show,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Brand.red, fontWeight: FontWeight.w500),
              ),
            ),
          ],
          const SizedBox(height: 18),
          GradientButton(
            label: _saving ? 'Saving…' : 'Save new password',
            icon: Icons.lock_reset,
            onTap: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
