import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/account_activation_repository.dart';
import '../data/profile_api.dart';
import '../l10n/nene_language.dart';
import 'nene_brand.dart';
import 'nene_components.dart';

class AccountActivationScreen extends StatefulWidget {
  const AccountActivationScreen({
    super.key,
    required this.repository,
    required this.purpose,
    this.initialEmail = '',
  });

  final AccountAccessRepository repository;
  final AccountAccessPurpose purpose;
  final String initialEmail;

  @override
  State<AccountActivationScreen> createState() =>
      _AccountActivationScreenState();
}

class _AccountActivationScreenState extends State<AccountActivationScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  final _controlCharacters = RegExp(r'\p{Cc}', unicode: true);
  String? _submittedEmail;
  String? _error;
  bool _busy = false;
  bool _complete = false;
  bool _hidePassword = true;

  bool get _activating => widget.purpose == AccountAccessPurpose.activate;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_busy || _complete) return;
    if (_submittedEmail == null && !_form.currentState!.validate()) return;
    final email = _submittedEmail ?? _email.text.trim();
    await _perform(
      () => widget.repository.requestCode(email, widget.purpose),
      () => _submittedEmail = email,
      invalidInput: 'Enter a valid email address.',
      unavailable: 'Could not request an email code. Try again in a moment.',
    );
  }

  Future<void> _savePassword() async {
    final email = _submittedEmail;
    if (email == null ||
        _busy ||
        _complete ||
        !_form.currentState!.validate()) {
      return;
    }
    await _perform(
      () => widget.repository.complete(
        email: email,
        purpose: widget.purpose,
        code: _code.text,
        newPassword: _password.text,
      ),
      () {
        _code.clear();
        _password.clear();
        _complete = true;
      },
      invalidInput:
          'Check the code and password. If the code expired, request another.',
      unavailable:
          'Could not confirm the password update. Try signing in with the new password before requesting another code.',
    );
  }

  Future<void> _perform(
    Future<void> Function() request,
    VoidCallback onSuccess, {
    required String invalidInput,
    required String unavailable,
  }) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await request();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error =
            error is ApiException && error.failure == ApiFailure.invalidInput
            ? invalidInput
            : unavailable;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      onSuccess();
    });
  }

  void _changeEmail() {
    _code.clear();
    _password.clear();
    setState(() {
      _submittedEmail = null;
      _error = null;
      _hidePassword = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final submitted = _submittedEmail;
    return Scaffold(
      appBar: AppBar(title: const NeneLogo(size: 25)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: nenePageWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NenePageIntro(
                    title: context.tr(
                      _activating ? 'Activate account' : 'Reset password',
                    ),
                    description: _complete || submitted != null
                        ? null
                        : context.tr(
                            _activating
                                ? 'Use the email your bank officer registered for you.'
                                : 'Use the email on your customer account.',
                          ),
                  ),
                  if (_complete) ...[
                    NeneBanner(
                      icon: Icons.check_circle_outline_rounded,
                      title: context.tr('Password saved'),
                      body: context.tr('Sign in with your new password.'),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.tr('Back to sign in')),
                    ),
                  ] else ...[
                    NeneSurface(
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (submitted == null)
                              _emailField()
                            else ...[
                              Text(
                                submitted,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  context.tr(
                                    'If your email is eligible, a six-digit code will be sent.',
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _codeField(),
                              const SizedBox(height: 16),
                              _passwordField(),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          context.tr(error),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: NeneColors.brandDeep,
                      ),
                      onPressed: _busy
                          ? null
                          : submitted == null
                          ? _sendCode
                          : _savePassword,
                      child: Text(
                        context.tr(
                          _busy
                              ? 'Please wait…'
                              : submitted == null
                              ? 'Send email code'
                              : 'Save new password',
                        ),
                      ),
                    ),
                    if (submitted != null)
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: _busy ? null : _sendCode,
                            child: Text(context.tr('Send another code')),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _changeEmail,
                            child: Text(context.tr('Change email')),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _emailField() => TextFormField(
    controller: _email,
    enabled: !_busy,
    maxLength: 254,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    autocorrect: false,
    enableSuggestions: false,
    textInputAction: TextInputAction.done,
    onFieldSubmitted: (_) => _sendCode(),
    decoration: InputDecoration(
      labelText: context.tr('Email'),
      counterText: '',
      suffixIcon: NeneClearTextButton(controller: _email, enabled: !_busy),
    ),
    validator: (value) =>
        value != null &&
            _emailPattern.hasMatch(value.trim()) &&
            !_controlCharacters.hasMatch(value)
        ? null
        : context.tr('Enter a valid email address.'),
  );

  Widget _codeField() => TextFormField(
    controller: _code,
    enabled: !_busy,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    keyboardType: TextInputType.number,
    autofillHints: const [AutofillHints.oneTimeCode],
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      labelText: context.tr('Six-digit email code'),
      counterText: '',
      suffixIcon: NeneClearTextButton(controller: _code, enabled: !_busy),
    ),
    validator: (value) => value?.length == 6
        ? null
        : context.tr('Enter the six-digit code from your email.'),
  );

  Widget _passwordField() => TextFormField(
    controller: _password,
    enabled: !_busy,
    maxLength: 128,
    obscureText: _hidePassword,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: const [AutofillHints.newPassword],
    textInputAction: TextInputAction.done,
    onFieldSubmitted: (_) => _savePassword(),
    decoration: InputDecoration(
      labelText: context.tr('New password'),
      helperText: context.tr('Use 12–128 characters.'),
      counterText: '',
      suffixIcon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NeneClearTextButton(controller: _password, enabled: !_busy),
          IconButton(
            onPressed: _busy
                ? null
                : () => setState(() => _hidePassword = !_hidePassword),
            tooltip: context.tr(
              _hidePassword ? 'Show password' : 'Hide password',
            ),
            icon: Icon(
              _hidePassword
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
            ),
          ),
        ],
      ),
    ),
    validator: (value) =>
        value != null &&
            value.length >= 12 &&
            value.length <= 128 &&
            !_controlCharacters.hasMatch(value)
        ? null
        : context.tr('Enter 12–128 characters without control characters.'),
  );
}
