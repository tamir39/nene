import 'package:flutter/material.dart';

import '../data/account_access_repository.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({
    super.key,
    required this.repository,
    required this.email,
    required this.onBack,
    required this.onPasswordChanged,
  });

  final AccountAccessRepository repository;
  final String email;
  final VoidCallback onBack;
  final ValueChanged<String> onPasswordChanged;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmation = TextEditingController();
  final _totpCode = TextEditingController();
  bool _busy = false;
  bool _totpRequired = false;
  String? _message;
  bool _hasControlCharacters(String value) =>
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(value);

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmation.dispose();
    _totpCode.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final allSessionsRevoked = await widget.repository.changePassword(
        email: widget.email,
        currentPassword: _currentPassword.text,
        newPassword: _newPassword.text,
        authenticatorCode: _totpRequired ? _totpCode.text.trim() : null,
      );
      if (!mounted) return;
      widget.onPasswordChanged(
        allSessionsRevoked
            ? 'Password changed. Sign in again.'
            : 'Password changed. Sign in again; other sessions could not be confirmed as closed.',
      );
    } on AccountAccessTotpRequired {
      if (mounted) {
        setState(() {
          _totpRequired = true;
          _message =
              'Enter a fresh code from your authenticator to continue.';
        });
      }
    } on AccountAccessChangeUncertain {
      if (mounted) {
        widget.onPasswordChanged(
          'Password change could not be confirmed. Sign in with your new password if it changed; otherwise request a reset code.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Password change could not be confirmed. Check your details and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => WorkspaceContent(
    children: [
      Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: _busy ? null : widget.onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Change password',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Confirm your current password. If an authenticator is set up, enter its current code too. You will need to sign in again after the change.',
        style: TextStyle(color: NeneColors.muted),
      ),
      const SizedBox(height: 24),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _currentPassword,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Current password',
                prefixIcon: Icon(Icons.lock_outline_rounded),
              ),
              validator: (value) =>
                  value != null && value.isNotEmpty
                  ? null
                  : 'Enter your current password.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _newPassword,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 128,
              decoration: const InputDecoration(
                labelText: 'New password',
                helperText: 'Use 12–128 characters.',
              ),
              validator: (value) =>
                  value != null &&
                      value.length >= 12 &&
                      value.length <= 128 &&
                      !_hasControlCharacters(value)
                  ? null
                  : 'Enter 12–128 characters without control characters.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmation,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              maxLength: 128,
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
                counterText: '',
              ),
              validator: (value) =>
                  value == _newPassword.text && value!.isNotEmpty
                  ? null
                  : 'Passwords do not match.',
            ),
            if (_totpRequired) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _totpCode,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Authenticator code',
                  counterText: '',
                ),
                validator: (value) =>
                    value != null && RegExp(r'^\d{6}$').hasMatch(value)
                    ? null
                    : 'Enter the current six-digit code.',
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _change,
              child: Text(_busy ? 'Updating password…' : 'Change password'),
            ),
          ],
        ),
      ),
    ],
  );
}
