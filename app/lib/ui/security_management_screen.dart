import '../l10n/nene_language.dart';

import 'dart:async';
import 'package:flutter/material.dart';
import '../data/security_api.dart';
import '../data/session_owner.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart';
import 'smart_otp_button.dart';

class SecurityManagementScreen extends StatefulWidget {
  const SecurityManagementScreen({
    super.key,
    required this.api,
    required this.onBack,
  });
  final SecurityApi api;
  final VoidCallback onBack;
  @override
  State<SecurityManagementScreen> createState() =>
      _SecurityManagementScreenState();
}

class _SecurityManagementScreenState extends State<SecurityManagementScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _management;
  String? _secret, _message;
  List<String>? _codes;
  final _code = TextEditingController();
  Timer? _expiry;
  bool _busy = false,
      _hidden = false,
      _loaded = false,
      _saved = false,
      _rotate = false;
  int _remaining = 0;

  /// Smart OTP can be used on this phone / is taking over the new key.
  bool _smartAvailable = false, _smartAdopting = false;

  /// Whether the server can issue recovery codes, which every change needs.
  bool _recoveryCodes = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _run(_load);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    _secret = null;
    _codes = null;
    _code.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) {
      setState(() {
        _hidden = state != AppLifecycleState.resumed;
        if (_hidden) _code.clear();
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on SessionMutationRejected {
      if (mounted) {
        setState(
          () => _message = context.tr(
            'Code not accepted. Try a fresh authenticator code or an unused recovery code. If you reached the attempt limit, wait 15 minutes.',
          ),
        );
      }
    } catch (_) {
      _secret = null;
      _codes = null;
      if (mounted) {
        setState(
          () => _message = context.tr(
            'Sign in again and check status before requesting more codes.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final data = await widget.api.managementStatus();
    final smartAvailable = await widget.api.smartOtp.available();
    if (!mounted) return;
    setState(() {
      _smartAvailable = smartAvailable;
      final next = data['management'] as Map<String, dynamic>?;
      if (next?['requestId'] != _management?['requestId']) {
        _secret = null;
        _codes = null;
        _saved = false;
        _rotate = false;
      }
      _management = next;
      _remaining = data['remaining'] as int;
      // Older servers do not send the flag; they support recovery codes.
      _recoveryCodes = data['recoveryCodes'] != false;
      _loaded = true;
      _expiry?.cancel();
      if (next != null) {
        final expires = DateTime.parse(next['expiresAt'] as String);
        final duration = expires.difference(DateTime.now());
        if (duration <= Duration.zero) {
          _secret = null;
          _codes = null;
        } else {
          _expiry = Timer(duration, () {
            if (mounted) {
              setState(() {
                _secret = null;
                _codes = null;
                _code.clear();
                _management?['expired'] = true;
              });
            }
          });
        }
      }
    });
  }

  Future<void> _start(String purpose) => _run(() async {
    await widget.api.managementCommand('start', {'purpose': purpose});
    await _load();
  });
  Future<void> _proof(String command) => _run(() => _sendProof(command));

  /// Keeps the replacement key on this phone as Smart OTP and verifies it
  /// with its first code. The previous Smart OTP key returns on failure.
  Future<void> _smartVerify() => _run(() async {
    final userId = widget.api.userId, secret = _secret;
    if (userId == null || secret == null) return;
    final code = await widget.api.smartOtp.adopt(userId, secret);
    if (!mounted) return;
    if (code == null) {
      setState(
        () => _message = context.tr(
          'Couldn’t turn on Smart OTP. Try again or use an authenticator app.',
        ),
      );
      return;
    }
    _code.text = code;
    _smartAdopting = true;
    await _sendProof('verify');
  });

  Future<void> _sendProof(String command) async {
    final raw = _code.text.trim();
    _code.clear();
    final recovery =
        _management!['proofKind'] == 'recovery_code' &&
        ['prove', 'resume'].contains(command);
    if (!(recovery ? RegExp(r'^[A-Za-z0-9-]{8,128}$') : RegExp(r'^\d{6}$'))
        .hasMatch(raw)) {
      setState(
        () => _message = recovery
            ? context.tr('Enter one saved recovery code.')
            : context.tr('Enter a six-digit authenticator code.'),
      );
      return;
    }
    final Map<String, dynamic> result;
    final smart = widget.api.smartOtp, userId = widget.api.userId;
    try {
      result = await widget.api.managementProof(
        command,
        _management!['requestId'] as String,
        _management!['revision'] as int,
        raw,
      );
    } on SessionMutationRejected {
      // Definitely not accepted: the previous Smart OTP key stays valid.
      if (command == 'verify' && _smartAdopting && userId != null) {
        await smart.restore(userId);
      }
      _smartAdopting = false;
      rethrow;
    } catch (_) {
      // Unknown outcome: keep the new key, which a verified replacement needs
      // to resume.
      _smartAdopting = false;
      rethrow;
    }
    if (command == 'verify' && userId != null) {
      // A key kept on this phone for the authenticator being replaced would
      // produce wrong codes from now on.
      await (_smartAdopting ? smart.keep(userId) : smart.remove(userId));
      _smartAdopting = false;
    }
    if (!mounted) return;
    if (command == 'issue-codes') {
      final values = (result['codes'] as List).cast<String>();
      if (values.isEmpty || values.any((code) => code.length > 128)) {
        throw const SessionCoordinationException();
      }
      _codes = values;
      _secret = null;
      _saved = false;
    }
    if (command == 'verify') _secret = null;
    await _load();
  }

  Future<void> _enroll() => _run(() async {
    final result = await widget.api.managementCommand('enroll', {
      'requestId': _management!['requestId'],
    });
    if (!mounted) return;
    _secret = result['secret'] as String;
    await _load();
  });
  Future<void> _finish() => _run(() async {
    _codes = null;
    _secret = null;
    await widget.api.finishManagement(_management!['requestId'] as String);
  });
  Future<void> _cancel() => _run(() async {
    await widget.api.managementCommand('cancel', {
      'requestId': _management!['requestId'],
    });
    _secret = null;
    _codes = null;
    try {
      await widget.api.owner.signOut();
    } catch (_) {
      /* local ownership already cleared */
    }
  });
  Widget _input(
    String label, {
    double top = 18,
    bool smart = true,
    bool recovery = false,
  }) {
    final field = Padding(
      padding: EdgeInsets.only(top: top),
      child: TextField(
        controller: _code,
        enabled: !_busy,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        keyboardType: recovery ? TextInputType.text : TextInputType.number,
        textAlign: recovery ? TextAlign.start : TextAlign.center,
        style: securityCodeStyle(numeric: !recovery),
        decoration: securityCodeDecoration(
          label,
          numeric: !recovery,
          hint: '••••••',
        ),
      ),
    );
    if (recovery || !smart) return _hidden ? const SizedBox.shrink() : field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_hidden) field,
        // Stays mounted while the fingerprint prompt hides the code field.
        SmartOtpButton(
          // A new state per step: the saved key can change between steps.
          key: ValueKey('smart-$label-${_management?['step']}'),
          api: widget.api,
          enabled: !_busy && !_hidden,
          label: context.tr('Fill with Smart OTP'),
          onCode: (code) {
            if (mounted) setState(() => _code.text = code);
          },
        ),
      ],
    );
  }

  Widget _button(String label, VoidCallback action, {bool enabled = true}) =>
      Padding(
        padding: const EdgeInsets.only(top: 20),
        child: FilledButton(
          onPressed: _busy || _hidden || !enabled ? null : action,
          child: Text(label),
        ),
      );

  Widget _checkbox(String label, bool value, ValueChanged<bool?>? onChanged) =>
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: CheckboxListTile(
          value: value,
          onChanged: onChanged,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          tileColor: NeneColors.surfaceSubtle,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: Text(
            label,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
          ),
        ),
      );

  /// One card per management step: what to do now, then its single action.
  Widget _step({
    required IconData icon,
    required String title,
    String? body,
    SecurityTone tone = SecurityTone.neutral,
    List<Widget> children = const [],
  }) {
    final colors = securityToneColors(context, tone);
    return SecurityPanel(
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: colors.foreground),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ],
        ),
        if (body != null) ...[
          const SizedBox(height: 14),
          Text(
            body,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: NeneColors.muted),
          ),
        ],
        ...children,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = _management, step = m?['step'];
    final needsResume =
        m != null &&
        (m['sameSession'] != true ||
            m['expired'] == true ||
            (step == 'codes_shown' && _codes == null) ||
            step == 'verifying');
    final needsRecoveryProof = m?['proofKind'] == 'recovery_code';
    final proofLabel = needsRecoveryProof
        ? context.tr('Recovery code')
        : m?['proofKind'] == 'new_authenticator'
        ? context.tr('New authenticator code')
        : context.tr('Current authenticator code');
    final locked = _busy || _hidden;
    final recoveryUnavailable = _loaded && m == null && !_recoveryCodes;
    return WorkspaceContent(
      children: [
        NenePageIntro(
          title: context.tr('Recover transaction codes'),
          description: _loaded && !recoveryUnavailable
              ? context.tr('Sign in again if more than 5 minutes have passed.')
              : null,
        ),
        SecurityProgressSlot(
          busy: _busy,
          label: context.tr('Updating security'),
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          SecurityNotice(_message!, live: true),
        ],
        const SizedBox(height: 12),
        if (recoveryUnavailable) ...[
          SecurityNotice(
            context.tr(
              'Keep using your current authenticator to confirm transactions.',
            ),
            tone: SecurityTone.warning,
            title: context.tr('Recovery and device changes unavailable'),
          ),
        ] else if (_loaded && m == null) ...[
          SectionTitle(context.tr('Recovery codes')),
          SecurityPanel(
            padding: EdgeInsets.zero,
            tone: NeneSurfaceTone.subtle,
            children: [
              _RecoveryCodeCount(_remaining),
              const Divider(indent: 16, endIndent: 16),
              _OptionTile(
                icon: Icons.key_rounded,
                title: context.tr('Create / replace recovery codes'),
                body: context.tr('Get new one-time recovery codes.'),
                onTap: locked ? null : () => _start('codes'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SecurityNotice(
            context.tr(
              'Save your recovery codes. Losing both the codes and your authenticator can lock you out.',
            ),
            tone: SecurityTone.warning,
            title: context.tr('Keep a backup'),
          ),
          const SizedBox(height: 24),
          SectionTitle(context.tr('Authenticator')),
          SecurityPanel(
            padding: EdgeInsets.zero,
            children: [
              _OptionTile(
                icon: Icons.phonelink_setup_rounded,
                title: context.tr('Replace authenticator'),
                body: context.tr('Use your current authenticator to switch.'),
                onTap: locked ? null : () => _start('replace'),
              ),
              const Divider(height: 1, indent: 74),
              _OptionTile(
                icon: Icons.lock_reset_rounded,
                title: context.tr('Use a recovery code'),
                body: context.tr('Use a saved code if you lost access.'),
                onTap: locked ? null : () => _start('recover'),
              ),
            ],
          ),
        ],
        if (m != null) ...[
          SecurityStatusCard(
            icon: Icons.lock_clock_outlined,
            tone: SecurityTone.warning,
            title: context.tr('Security change in progress'),
            body: context.tr('You can confirm transactions after this change.'),
          ),
          const SizedBox(height: 16),
          if (needsResume && m['canResume'] == true)
            _step(
              icon: Icons.login_rounded,
              title: context.tr('Prove access again'),
              body: context.tr(
                'Sign in again, then enter the code requested below. If you lost the new recovery codes, create another set.',
              ),
              children: [
                _input(proofLabel, recovery: needsRecoveryProof),
                _button(
                  context.tr('Resume with fresh proof'),
                  () => _proof('resume'),
                ),
              ],
            )
          else if (step == 'proof')
            _step(
              icon: Icons.password_rounded,
              title: context.tr('Prove access'),
              body: m['purpose'] == 'recover'
                  ? context.tr('Use one saved recovery code.')
                  : context.tr(
                      'Use a fresh code from your current authenticator.',
                    ),
              children: [
                _input(proofLabel, recovery: needsRecoveryProof),
                _button(context.tr('Verify access'), () => _proof('prove')),
              ],
            )
          else if (step == 'authorized')
            _step(
              icon: Icons.check_circle_outline_rounded,
              tone: SecurityTone.positive,
              title: context.tr('Access confirmed'),
              body: context.tr(
                'Keep your old authenticator until setup is done.',
              ),
              children: [_button(context.tr('Set up replacement'), _enroll)],
            )
          else if (step == 'pending' && _secret != null)
            _step(
              icon: Icons.phonelink_setup_rounded,
              title: context.tr('Add your new authenticator'),
              children: [
                if (_smartAvailable && !_hidden) ...[
                  const SizedBox(height: 18),
                  Text(
                    context.tr(
                      'Your key stays on this phone. Unlock it to fill each code.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: locked ? null : _smartVerify,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text(context.tr('Use Smart OTP on this phone')),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    context.tr('Or add the key to an authenticator app:'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 18),
                SecurityStep(
                  number: 1,
                  title: context.tr('Add a new Nene account'),
                  body: context.tr(
                    'Add this key to a time-based Nene account.',
                  ),
                  child: _hidden
                      ? const SecurityHiddenNotice()
                      : SecurityKeyBlock(
                          secret: _secret!,
                          semanticsLabel: context.tr(
                            'Private replacement setup key',
                          ),
                        ),
                ),
                const SizedBox(height: 22),
                SecurityStep(
                  number: 2,
                  title: context.tr('Enter the 6-digit code'),
                  body: context.tr('Use the code from your new authenticator.'),
                  child: _hidden
                      ? null
                      : _input(
                          context.tr('New authenticator code'),
                          top: 6,
                          smart: false,
                        ),
                ),
                _button(
                  context.tr('Verify replacement'),
                  () => _proof('verify'),
                ),
              ],
            )
          else if (step == 'verified')
            _step(
              icon: Icons.key_rounded,
              title: context.tr('Issue new recovery codes'),
              body: context.tr(
                'Enter a fresh code to replace your recovery codes and finish any authenticator change. You’ll see the new codes once.',
              ),
              children: [
                _checkbox(
                  context.tr('Replace the previous recovery-code set.'),
                  _rotate,
                  _busy
                      ? null
                      : (value) => setState(() => _rotate = value ?? false),
                ),
                _input(
                  m['purpose'] == 'codes'
                      ? context.tr('Current authenticator code')
                      : context.tr('New authenticator code'),
                ),
                _button(
                  context.tr('Create new recovery codes'),
                  () => _proof('issue-codes'),
                  enabled: _rotate,
                ),
              ],
            )
          else if (step == 'codes_shown' && _codes != null)
            _step(
              icon: Icons.key_rounded,
              title: context.tr('Your new recovery codes'),
              children: [
                const SizedBox(height: 16),
                SecurityNotice(
                  context.tr(
                    'Save these codes privately outside Nene. Each works once and appears only here.',
                  ),
                  tone: SecurityTone.warning,
                  title: context.tr('Save these privately now'),
                ),
                const SizedBox(height: 16),
                if (_hidden)
                  const SecurityHiddenNotice()
                else
                  _RecoveryCodeGrid(_codes!),
                _checkbox(
                  context.tr('I saved my new recovery codes.'),
                  _saved,
                  locked
                      ? null
                      : (value) => setState(() => _saved = value ?? false),
                ),
                _button(
                  context.tr('Finish and sign out everywhere'),
                  _finish,
                  enabled: _saved,
                ),
              ],
            )
          else if (step == 'finishing')
            _step(
              icon: Icons.logout_rounded,
              title: context.tr('Almost done'),
              body: context.tr(
                'Sign in again, then finish to sign out on all devices.',
              ),
              children: [_button(context.tr('Finish sign-out'), _finish)],
            )
          else if (step == 'pending')
            _step(
              icon: Icons.key_off_rounded,
              tone: SecurityTone.danger,
              title: context.tr('Setup key unavailable'),
              body: context.tr(
                'Cancel this replacement. Sign in again to start over.',
              ),
            ),
          if (['proof', 'authorized', 'pending', 'cancelling'].contains(step))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: TextButton.icon(
                  onPressed: _busy ? null : _cancel,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  label: Text(context.tr('Cancel change and sign out')),
                ),
              ),
            ),
          if (['proving', 'enrolling', 'issuing', 'cancelling'].contains(step))
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: SecurityNotice(
                context.tr(
                  'This change may have finished. Check status before trying again. Transactions stay locked until the change is resolved.',
                ),
                tone: SecurityTone.warning,
              ),
            ),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (!recoveryUnavailable)
              TextButton.icon(
                onPressed: _busy ? null : () => _run(_load),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.tr('Check status')),
              ),
            TextButton.icon(
              onPressed: _busy ? null : widget.onBack,
              icon: const Icon(Icons.arrow_back_rounded),
              label: Text(context.tr('Back to security status')),
            ),
          ],
        ),
      ],
    );
  }
}

class _RecoveryCodeCount extends StatelessWidget {
  const _RecoveryCodeCount(this.remaining);
  final int remaining;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.tr('Unused recovery codes'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: NeneColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$remaining',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  color: NeneColors.ink,
                  fontFeatures: neneTabularFigures,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: SizedBox.square(
            dimension: 47,
            child: Icon(Icons.password_rounded, color: NeneColors.ink),
          ),
        ),
      ],
    ),
  );
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: onTap == null
                    ? NeneColors.line
                    : NeneColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                icon,
                color: onTap == null ? NeneColors.muted : NeneColors.ink,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: const TextStyle(
                      color: NeneColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: NeneColors.muted),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Shown once: numbered cells that can be selected together, never read
/// aloud by assistive technology (matching the former private label).
class _RecoveryCodeGrid extends StatelessWidget {
  const _RecoveryCodeGrid(this.codes);
  final List<String> codes;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: context.tr('Private recovery codes'),
    child: ExcludeSemantics(
      child: SelectionArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = 10.0;
            final columns =
                constraints.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(264)
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < codes.length; i++)
                  Container(
                    width: width,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: NeneColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: NeneColors.line),
                    ),
                    child: Row(
                      children: [
                        SelectionContainer.disabled(
                          child: Text(
                            '${i + 1}'.padLeft(2, '0'),
                            style: const TextStyle(
                              color: NeneColors.muted,
                              fontSize: 12,
                              fontFeatures: neneTabularFigures,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            codes[i],
                            style: securityMonoStyle.copyWith(fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Visual building blocks shared by the two transaction-security screens
// (SecurityScreen imports this file). They carry no security behavior.
// ---------------------------------------------------------------------------

/// Tone of a security status, notice or step icon.
enum SecurityTone { neutral, positive, warning, danger }

/// Background tint and foreground color for a [SecurityTone].
({Color background, Color foreground}) securityToneColors(
  BuildContext context,
  SecurityTone tone,
) => switch (tone) {
  SecurityTone.neutral => (
    background: NeneColors.surfaceSubtle,
    foreground: NeneColors.ink,
  ),
  SecurityTone.positive => (
    background: NeneColors.successSurface,
    foreground: NeneColors.positive,
  ),
  SecurityTone.warning => (
    background: NeneColors.warningSurface,
    foreground: NeneColors.warning,
  ),
  SecurityTone.danger => (
    background: NeneColors.errorSurface,
    foreground: Theme.of(context).colorScheme.error,
  ),
};

/// Monospace text for setup keys and recovery codes, falling back to the
/// brand font where the platform has no monospace family.
const securityMonoStyle = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: [neneFontFamily],
  fontWeight: FontWeight.w600,
  color: NeneColors.ink,
  fontFeatures: neneTabularFigures,
);

/// Large, spaced digits for a one-time code entry field.
TextStyle securityCodeStyle({bool numeric = true}) => TextStyle(
  fontSize: numeric ? 24 : 18,
  fontWeight: FontWeight.w700,
  letterSpacing: numeric ? 8 : 1.5,
  color: NeneColors.ink,
  fontFeatures: neneTabularFigures,
);

/// Decoration for a one-time code entry field; hides the length counter.
/// Numeric codes keep their label above a centered placeholder.
InputDecoration securityCodeDecoration(
  String label, {
  bool numeric = true,
  String hint = '000000',
}) => InputDecoration(
  labelText: label,
  floatingLabelAlignment: numeric
      ? FloatingLabelAlignment.center
      : FloatingLabelAlignment.start,
  floatingLabelBehavior: numeric
      ? FloatingLabelBehavior.always
      : FloatingLabelBehavior.auto,
  hintText: numeric ? hint : null,
  hintStyle: securityCodeStyle().copyWith(
    color: NeneColors.muted.withValues(alpha: .35),
  ),
  counterText: '',
  filled: true,
  fillColor: NeneColors.surfaceSubtle,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: NeneColors.fieldBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: NeneColors.ink, width: 2),
  ),
);

/// Shared surface that preserves ink feedback for security controls.
class SecurityPanel extends StatelessWidget {
  const SecurityPanel({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.all(18),
    this.tone = NeneSurfaceTone.neutral,
  });
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  final NeneSurfaceTone tone;

  @override
  Widget build(BuildContext context) => NeneSurface(
    padding: padding,
    tone: tone,
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Status card: a tinted icon, the state in words and an optional note.
class SecurityStatusCard extends StatelessWidget {
  const SecurityStatusCard({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    this.body,
    this.footer,
  });
  final IconData icon;
  final SecurityTone tone;
  final String title;
  final String? body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = securityToneColors(context, tone);
    return SecurityPanel(
      tone: switch (tone) {
        SecurityTone.positive || SecurityTone.warning => NeneSurfaceTone.subtle,
        SecurityTone.neutral when footer != null => NeneSurfaceTone.subtle,
        _ => NeneSurfaceTone.neutral,
      },
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: tone == SecurityTone.neutral
                    ? Colors.white
                    : colors.background,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: colors.foreground, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  if (body != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      body!,
                      style: const TextStyle(
                        color: NeneColors.muted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (footer != null) ...[
          const SizedBox(height: 12),
          const Divider(),
          Align(alignment: AlignmentDirectional.centerStart, child: footer),
        ],
      ],
    );
  }
}

/// Inline callout. [live] announces it to assistive technology on change.
class SecurityNotice extends StatelessWidget {
  const SecurityNotice(
    this.text, {
    super.key,
    this.tone = SecurityTone.danger,
    this.title,
    this.icon,
    this.live = false,
  });
  final String text;
  final SecurityTone tone;
  final String? title;
  final IconData? icon;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final colors = securityToneColors(context, tone);
    final danger = tone == SecurityTone.danger;
    return Semantics(
      liveRegion: live,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.foreground.withValues(alpha: .2)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon ??
                  switch (tone) {
                    SecurityTone.danger => Icons.error_outline_rounded,
                    SecurityTone.warning => Icons.warning_amber_rounded,
                    SecurityTone.positive => Icons.check_circle_outline,
                    SecurityTone.neutral => Icons.info_outline_rounded,
                  },
              color: colors.foreground,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    text,
                    style: TextStyle(
                      color: danger ? colors.foreground : NeneColors.ink,
                      fontWeight: danger ? FontWeight.w500 : null,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reserves the progress bar's space so content does not jump while busy.
class SecurityProgressSlot extends StatelessWidget {
  const SecurityProgressSlot({
    super.key,
    required this.busy,
    required this.label,
  });
  final bool busy;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: busy
        ? ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 4,
              backgroundColor: NeneColors.surfaceSubtle,
              semanticsLabel: label,
            ),
          )
        : null,
  );
}

/// Numbered instruction with an optional control underneath.
class SecurityStep extends StatelessWidget {
  const SecurityStep({
    super.key,
    required this.number,
    required this.title,
    this.body,
    this.child,
  });
  final int number;
  final String title;
  final String? body;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: NeneColors.ink,
          shape: BoxShape.circle,
        ),
        child: Text(
          '$number',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFeatures: neneTabularFigures,
          ),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 4),
              Text(
                body!,
                style: const TextStyle(color: NeneColors.muted, fontSize: 14),
              ),
            ],
            if (child != null) ...[const SizedBox(height: 12), child!],
          ],
        ),
      ),
    ],
  );
}

/// Private setup key in a selectable monospace block.
class SecurityKeyBlock extends StatelessWidget {
  const SecurityKeyBlock({
    super.key,
    required this.secret,
    required this.semanticsLabel,
  });
  final String secret;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: NeneColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              Icon(Icons.key_rounded, size: 16, color: NeneColors.ink),
              SizedBox(width: 6),
              Text(
                context.tr('SETUP KEY'),
                style: TextStyle(
                  color: NeneColors.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SelectableText(
          secret,
          semanticsLabel: semanticsLabel,
          style: securityMonoStyle.copyWith(
            fontSize: 17,
            letterSpacing: 1.6,
            height: 1.5,
          ),
        ),
      ],
    ),
  );
}

/// Placeholder while private values are hidden for an inactive app.
class SecurityHiddenNotice extends StatelessWidget {
  const SecurityHiddenNotice({super.key});

  @override
  Widget build(BuildContext context) => SecurityNotice(
    context.tr('Hidden until you return to Nene.'),
    tone: SecurityTone.neutral,
    icon: Icons.visibility_off_outlined,
  );
}
