import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/account_activation_repository.dart';
import '../data/profile_api.dart';
import 'nene_brand.dart';

class AccountActivationScreen extends StatefulWidget {
  const AccountActivationScreen({
    super.key,
    required this.repository,
    required this.purpose,
  });

  final AccountAccessRepository repository;
  final AccountAccessPurpose purpose;

  @override
  State<AccountActivationScreen> createState() =>
      _AccountActivationScreenState();
}

class _AccountActivationScreenState extends State<AccountActivationScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _requested = false;
  bool _requesting = false;
  bool _completing = false;
  bool _complete = false;
  bool _hidePassword = true;
  String? _notice;
  String? _error;

  bool get _activating => widget.purpose == AccountAccessPurpose.activate;
  String get _title => _activating ? 'Activate account' : 'Forgot password';

  Future<void> _requestCode() async {
    if (_requesting || (!_requested && !_form.currentState!.validate())) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _requesting = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.repository.requestCode(_email.text, widget.purpose);
      if (!mounted) return;
      setState(() {
        _requested = true;
        _notice =
            'If an eligible customer account matches that email, a six-digit code will be sent.';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = _messageFor(error.failure));
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _savePassword() async {
    if (_completing || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _completing = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.repository.complete(
        email: _email.text,
        purpose: widget.purpose,
        code: _code.text,
        newPassword: _password.text,
      );
      if (!mounted) return;
      _code.clear();
      _password.clear();
      setState(() {
        _complete = true;
        _notice = 'Password saved. You can now sign in.';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = _messageFor(error.failure));
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  String _messageFor(ApiFailure failure) => switch (failure) {
    ApiFailure.invalidInput =>
      'Check the email, six-digit code, and password, then try again.',
    ApiFailure.unavailable =>
      'Account access is temporarily unavailable. Please try again later.',
    _ => 'The request could not be completed. Please try again.',
  };

  @override
  void dispose() {
    for (final field in [_email, _code, _password]) {
      field.clear();
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title)),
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
                  const Icon(
                    Icons.mark_email_read_outlined,
                    color: NeneColors.action,
                    size: 52,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _activating
                        ? 'Enter the email registered by your bank officer. We will email a one-time code so you can set your password.'
                        : 'Enter the email on your customer account. We will email a one-time code so you can choose a new password.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: NeneColors.muted),
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _email,
                    enabled: !_requested && !_complete,
                    decoration: const InputDecoration(
                      labelText: 'Registered email',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: _requested
                        ? TextInputAction.next
                        : TextInputAction.done,
                    onFieldSubmitted: (_) => _requestCode(),
                    autocorrect: false,
                    validator: (value) =>
                        value != null &&
                            RegExp(
                              r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                            ).hasMatch(value.trim())
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  if (_requested && !_complete) ...[
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _code,
                      decoration: const InputDecoration(
                        labelText: 'Six-digit email code',
                        prefixIcon: Icon(Icons.pin_outlined),
                        counterText: '',
                      ),
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (value) =>
                          value != null && RegExp(r'^\d{6}$').hasMatch(value)
                          ? null
                          : 'Enter the six-digit code from your email.',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _password,
                      obscureText: _hidePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _savePassword(),
                      maxLength: 128,
                      decoration: InputDecoration(
                        labelText: 'New password',
                        helperText: 'Use 12–128 characters.',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: _hidePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                        ),
                      ),
                      validator: (value) =>
                          value != null &&
                              value.length >= 12 &&
                              value.length <= 128 &&
                              !RegExp(r'\p{Cc}', unicode: true).hasMatch(value)
                          ? null
                          : 'Enter 12–128 characters without control characters.',
                    ),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: 16),
                    _Notice(_notice!),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _Notice(_error!, error: true),
                  ],
                  const SizedBox(height: 24),
                  if (_complete)
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Back to sign in'),
                    )
                  else if (!_requested)
                    FilledButton(
                      onPressed: _requesting ? null : _requestCode,
                      child: Text(_requesting ? 'Sending…' : 'Send email code'),
                    )
                  else ...[
                    FilledButton(
                      onPressed: _completing ? null : _savePassword,
                      child: Text(
                        _completing ? 'Saving…' : 'Save new password',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _requesting ? null : _requestCode,
                      child: const Text('Send another code'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error ? const Color(0xFFFBEDEC) : NeneColors.pale,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: error ? Theme.of(context).colorScheme.error : NeneColors.deep,
        ),
      ),
    ),
  );
}
