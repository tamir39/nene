import 'data/account_activation_repository.dart';
import 'data/assistant_api.dart';
import 'data/branches_api.dart';
import 'data/savings_policy_api.dart';
import 'data/demo_accounts_api.dart';
import 'data/account_history_api.dart';
import 'data/security_api.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/banking_repository.dart';
import 'data/face_check.dart';
import 'data/identity_repository.dart';
import 'data/reference_photo_source.dart';
import 'l10n/nene_language.dart';
import 'session_controller.dart';
import 'ui/account_activation_screen.dart';
import 'ui/customer_workspace.dart';
import 'ui/language_dialog.dart';
import 'ui/nene_brand.dart';
import 'ui/nene_components.dart' show NeneClearTextButton, NeneSurface;
import 'ui/sign_out_dialog.dart';

class NeneApp extends StatefulWidget {
  const NeneApp({
    super.key,
    this.controller,
    this.banking,
    this.identity,
    this.photos,
    this.faceCheck,
    this.security,
    this.savingsPolicy,
    this.demoAccounts,
    this.history,
    this.branches,
    this.assistant,
    this.accountAccess,
    this.languagePreference,
    this.onDispose,
  }) : assert((controller == null) == (banking == null));

  final SessionController? controller;
  final BankingRepository? banking;
  final IdentityRepository? identity;
  final ReferencePhotoSource? photos;
  final FaceCheck? faceCheck;
  final SecurityApi? security;
  final SavingsPolicyApi? savingsPolicy;
  final DemoAccountsApi? demoAccounts;
  final AccountHistoryApi? history;
  final BranchesApi? branches;
  final AssistantApi? assistant;
  final AccountAccessRepository? accountAccess;
  final NeneLanguagePreference? languagePreference;
  final VoidCallback? onDispose;

  @override
  State<NeneApp> createState() => _NeneAppState();
}

class _NeneAppState extends State<NeneApp> with WidgetsBindingObserver {
  NeneLanguage? _language;
  bool _accountAccessEnabled = false;
  int _accountAccessCheck = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restoreLanguage());
    unawaited(_checkAccountAccess());
    unawaited(widget.controller?.loadProfile());
  }

  @override
  void didUpdateWidget(NeneApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountAccess != widget.accountAccess) {
      _accountAccessEnabled = false;
      unawaited(_checkAccountAccess());
    }
  }

  Future<void> _checkAccountAccess() async {
    final check = ++_accountAccessCheck;
    final repository = widget.accountAccess;
    if (repository == null) return;
    bool enabled;
    try {
      enabled = await repository.isEnabled();
    } catch (_) {
      enabled = false;
    }
    if (mounted &&
        check == _accountAccessCheck &&
        _accountAccessEnabled != enabled) {
      setState(() => _accountAccessEnabled = enabled);
    }
  }

  Future<void> _restoreLanguage() async {
    final saved = await widget.languagePreference?.load();
    if (mounted && _language == null && saved != null) {
      setState(() => _language = saved);
    }
  }

  void _setLanguage(NeneLanguage language) {
    setState(() => _language = language);
    unawaited(widget.languagePreference?.save(language));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkAccountAccess());
      unawaited(widget.controller?.resume());
    } else {
      widget.controller?.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller?.dispose();
    widget.onDispose?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final accountAccess = _accountAccessEnabled ? widget.accountAccess : null;
    return MaterialApp(
      title: 'Nene',
      debugShowCheckedModeBanner: false,
      theme: neneTheme(),
      locale: _language?.locale,
      supportedLocales: [
        for (final language in NeneLanguage.values) language.locale,
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: controller == null
          ? const _SetupUnavailable()
          : ListenableBuilder(
              listenable: controller,
              builder: (context, _) => switch (controller.status) {
                SessionStatus.signedOut => SignInScreen(
                  controller: controller,
                  onLanguageChanged: _setLanguage,
                  accountAccess: accountAccess,
                ),
                SessionStatus.loading =>
                  controller.isSigningIn
                      ? SignInScreen(
                          controller: controller,
                          onLanguageChanged: _setLanguage,
                          accountAccess: accountAccess,
                          isLoading: true,
                        )
                      : const _SessionLoading(),
                SessionStatus.ready => CustomerWorkspace(
                  key: ValueKey(controller.generation),
                  session: controller,
                  repository: widget.banking!,
                  identity: widget.identity,
                  photos: widget.photos,
                  faceCheck: widget.faceCheck,
                  security: widget.security,
                  savingsPolicy: widget.savingsPolicy,
                  demoAccounts: widget.demoAccounts,
                  history: widget.history,
                  branches: widget.branches,
                  assistant: widget.assistant,
                  emailActivationEnabled: accountAccess != null,
                  onLanguageChanged: _setLanguage,
                ),
                SessionStatus.unavailable => _ProfileUnavailable(
                  controller: controller,
                ),
              },
            ),
    );
  }
}

class _SetupUnavailable extends StatelessWidget {
  const _SetupUnavailable();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: _Content(
      children: [
        const Center(child: NeneLogo()),
        const SizedBox(height: 40),
        const _StateIcon(Icons.cloud_off_rounded),
        const SizedBox(height: 20),
        Text(
          context.tr('Nene is unavailable'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        Text(
          context.tr('Try opening Nene again in a moment.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: NeneColors.muted),
        ),
      ],
    ),
  );
}

class _SessionLoading extends StatelessWidget {
  const _SessionLoading();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: Scaffold(
      backgroundColor: NeneColors.surface,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [NeneColors.brandTint, NeneColors.surface],
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: NeneLoadingMark(),
                  ),
                ),
                const SizedBox(height: 18),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    context.tr('Loading Nene…'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.controller,
    this.onLanguageChanged,
    this.accountAccess,
    this.isLoading = false,
  });
  final SessionController controller;
  final ValueChanged<NeneLanguage>? onLanguageChanged;
  final AccountAccessRepository? accountAccess;
  final bool isLoading;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;

  void _submit() {
    if (widget.isLoading || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    unawaited(widget.controller.signIn(_email.text, _password.text));
  }

  void _openAccountAccess(AccountAccessPurpose purpose) {
    final repository = widget.accountAccess;
    if (repository == null || widget.isLoading) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AccountActivationScreen(
          repository: repository,
          purpose: purpose,
          initialEmail: email,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final form = Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _email,
            decoration: InputDecoration(
              labelText: context.tr('Email'),
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
              suffixIcon: NeneClearTextButton(controller: _email),
            ),
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            autocorrect: false,
            validator: (value) =>
                value != null &&
                    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
                ? null
                : context.tr('Enter a valid email address.'),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _password,
            obscureText: _hidePassword,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.tr('Password'),
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NeneClearTextButton(controller: _password),
                  IconButton(
                    tooltip: _hidePassword
                        ? context.tr('Show password')
                        : context.tr('Hide password'),
                    iconSize: 20,
                    icon: Icon(
                      _hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _hidePassword = !_hidePassword),
                  ),
                ],
              ),
            ),
            validator: (value) => value != null && value.isNotEmpty
                ? null
                : context.tr('Enter your password.'),
          ),
          if (widget.controller.message != null) ...[
            const SizedBox(height: 16),
            _ErrorNotice(widget.controller.message!),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: NeneColors.brandDeep,
            ),
            onPressed: widget.isLoading ? null : _submit,
            child: Text(
              context.tr(widget.isLoading ? 'Signing in…' : 'Sign in'),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const NeneLogo(size: 25),
        actions: [
          if (widget.onLanguageChanged case final change?)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: NeneColors.ink,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => chooseNeneLanguage(context, change),
              icon: const Icon(Icons.language_outlined, size: 18),
              label: Text(NeneLanguage.of(context).label),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      context.tr('Welcome to Nene'),
                      style: text.headlineLarge,
                    ),
                  ),
                  const SizedBox(height: 26),
                  form,
                  if (widget.accountAccess != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: widget.isLoading
                              ? null
                              : () => _openAccountAccess(
                                  AccountAccessPurpose.reset,
                                ),
                          child: Text(context.tr('Forgot password?')),
                        ),
                        TextButton(
                          onPressed: widget.isLoading
                              ? null
                              : () => _openAccountAccess(
                                  AccountAccessPurpose.activate,
                                ),
                          child: Text(context.tr('Activate account')),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 26),
                  const Divider(),
                  const SizedBox(height: 16),
                  Text(
                    context.tr('Need access? Contact your bank officer.'),
                    style: text.bodyMedium?.copyWith(color: NeneColors.muted),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    const bool.fromEnvironment('LOCAL_BROWSER_PREVIEW')
                        ? context.tr('Use a local test account.')
                        : context.tr('Test accounts and funds only'),
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StateIcon extends StatelessWidget {
  const _StateIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 64,
      height: 64,
      decoration: const BoxDecoration(
        color: NeneColors.surfaceSubtle,
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
      child: Icon(icon, color: NeneColors.ink, size: 32),
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: NeneColors.errorSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: error.withValues(alpha: .22)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.tr(text),
                style: TextStyle(color: error, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileUnavailable extends StatelessWidget {
  const _ProfileUnavailable({required this.controller});
  final SessionController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const NeneLogo(size: 30)),
    body: _Content(
      children: [
        const _StateIcon(Icons.person_off_outlined),
        const SizedBox(height: 20),
        Text(
          context.tr('Profile unavailable'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: Text(
            context.tr(controller.message!),
            textAlign: TextAlign.center,
            style: const TextStyle(color: NeneColors.muted),
          ),
        ),
        const SizedBox(height: 28),
        FilledButton.icon(
          onPressed: controller.loadProfile,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(context.tr('Try again')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => confirmSignOut(context, controller.signOut),
          child: Text(context.tr('Sign out')),
        ),
      ],
    ),
  );
}

class _Content extends StatelessWidget {
  const _Content({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: NeneSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}
