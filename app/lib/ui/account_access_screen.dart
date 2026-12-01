import 'package:flutter/material.dart';

import '../data/account_access_repository.dart';
import 'nene_brand.dart';

enum AccountAccessMode { activation, recovery }

class AccountAccessScreen extends StatefulWidget {
  const AccountAccessScreen({
    super.key,
    required this.repository,
    required this.mode,
  });

  final AccountAccessRepository repository;
  final AccountAccessMode mode;

  @override
  State<AccountAccessScreen> createState() => _AccountAccessScreenState();
}

class _AccountAccessScreenState extends State<AccountAccessScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _complete = false;
  String? _message;
  bool get _activation => widget.mode == AccountAccessMode.activation;
  bool _hasControlCharacters(String value) =>
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(value);

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_busy || !_validEmail(_email.text)) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_activation) {
        await widget.repository.requestActivationCode(_email.text);
      } else {
        await widget.repository.requestPasswordResetCode(_email.text);
      }
      if (mounted) {
        setState(
          () => _message =
              'If an eligible account exists, a one-time code will be sent to this email.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'The request could not be completed. Check your connection or contact your bank officer.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPassword() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final allSessionsRevoked = _activation
          ? await widget.repository.activateWithCode(
              email: _email.text.trim(),
              code: _code.text.trim(),
              newPassword: _password.text,
            )
          : await widget.repository.resetPasswordWithCode(
              email: _email.text.trim(),
              code: _code.text.trim(),
              newPassword: _password.text,
            );
      if (!mounted) return;
      _password.clear();
      _confirmation.clear();
      _code.clear();
      setState(() {
        _complete = true;
        _message = allSessionsRevoked
            ? _activation
                  ? 'Your account is activated. Sign in with your new password.'
                  : 'Your password has been reset. Sign in with your new password.'
            : 'Your password was updated, but all sessions could not be confirmed as closed. Sign in again.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'We could not confirm the password update. The code may be invalid or expired, or the result may be uncertain. Try signing in first; if that fails, request a new code.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _validEmail(String value) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_activation ? 'Activate account' : 'Forgot password?')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 488),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _activation ? 'Set your password' : 'Reset your password',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _activation
                        ? 'A bank officer must create your account first. Enter the email on that account and the one-time code from your activation email.'
                        : 'Enter the email on your account and the one-time code from the reset email.',
                    style: const TextStyle(color: NeneColors.muted),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _email,
                    enabled: !_complete && !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 254,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                      counterText: '',
                    ),
                    validator: (value) => value != null && _validEmail(value)
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy || _complete ? null : _requestCode,
                    child: Text(
                      _activation ? 'Send or resend activation code' : 'Send or resend reset code',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _code,
                    enabled: !_complete && !_busy,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      labelText: 'One-time email code',
                      counterText: '',
                    ),
                    validator: (value) =>
                        value != null && RegExp(r'^\d{6}$').hasMatch(value)
                        ? null
                        : 'Enter the six-digit email code.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    enabled: !_complete && !_busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 128,
                    textInputAction: TextInputAction.next,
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
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmation,
                    enabled: !_complete && !_busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 128,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Confirm new password',
                      counterText: '',
                    ),
                    validator: (value) =>
                        value == _password.text && value!.isNotEmpty
                        ? null
                        : 'Passwords do not match.',
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _complete
                            ? NeneColors.action
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (_complete)
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Return to sign in'),
                    )
                  else
                    FilledButton(
                      onPressed: _busy ? null : _setPassword,
                      child: Text(
                        _busy
                            ? 'Please wait…'
                            : _activation
                            ? 'Activate account'
                            : 'Reset password',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
