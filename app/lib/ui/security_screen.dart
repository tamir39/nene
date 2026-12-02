import '../l10n/nene_language.dart';

import 'package:flutter/material.dart';
import '../data/security_api.dart';
import '../data/session_owner.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart';
import 'security_management_screen.dart';

class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.api});
  final SecurityApi api;
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen>
    with WidgetsBindingObserver {
  String _state = 'loading';
  String? _secret, _requestId, _message;
  int _revision = 1;
  bool _busy = false, _hidden = false;
  bool _manage = false;

  /// Smart OTP can be used on this phone / is holding this person's key.
  bool _smartAvailable = false, _smartOn = false;
  final _code = TextEditingController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _secret = null;
    _code.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) setState(() => _hidden = state != AppLifecycleState.resumed);
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await task();
    } on SessionMutationRejected {
      if (mounted) {
        setState(
          () => _message = context.tr(
            'Code not accepted. Try a fresh code. If you reached the attempt limit, wait 15 minutes.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = context.tr(
            'Check status first. If needed, sign out and back in.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final data = await widget.api.status();
    await _loadSmart();
    if (mounted) {
      setState(() {
        _state = data['state'] as String;
        if (_state == 'ready') {
          _secret = null;
          _code.clear();
        }
      });
    }
  });
  Future<void> _start() => _run(() async {
    final data = await widget.api.start();
    if (mounted) {
      setState(() {
        _secret = data['secret'] as String;
        _requestId = data['requestId'] as String;
        _revision = data['revision'] as int;
        _state = 'pending';
      });
    }
  });
  Future<void> _verify() => _run(() async {
    final code = _code.text.trim();
    _code.clear();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _message = context.tr('Enter the six-digit authenticator code.'),
      );
      return;
    }
    await widget.api.verify(_requestId!, _revision, code);
    _secret = null;
    final data = await widget.api.status();
    if (mounted) setState(() => _state = data['state'] as String);
  });

  Future<void> _loadSmart() async {
    final smart = widget.api.smartOtp, userId = widget.api.userId;
    final available = await smart.available();
    final on = available && userId != null && await smart.enabled(userId);
    if (mounted) {
      setState(() {
        _smartAvailable = available;
        _smartOn = on;
      });
    }
  }

  /// Links Smart OTP as the authenticator: it keeps the setup key on this
  /// phone and sends its first code, so nothing has to be typed.
  Future<void> _smartSetup() => _run(() async {
    final smart = widget.api.smartOtp, userId = widget.api.userId;
    final secret = _secret, requestId = _requestId;
    if (userId == null || secret == null || requestId == null) return;
    final code = await smart.adopt(userId, secret);
    if (code == null) {
      if (mounted) {
        setState(
          () => _message = context.tr(
            'Couldn’t turn on Smart OTP. Try again or use an authenticator app.',
          ),
        );
      }
      return;
    }
    try {
      await widget.api.verify(requestId, _revision, code);
    } on SessionMutationRejected {
      // Definitely not accepted; an unknown outcome keeps the key, which the
      // linked authenticator would need.
      await smart.restore(userId);
      rethrow;
    }
    await smart.keep(userId);
    _secret = null;
    final data = await widget.api.status();
    if (mounted) {
      setState(() {
        _state = data['state'] as String;
        _smartOn = true;
      });
    }
  });

  Future<void> _smartOff() async {
    final userId = widget.api.userId;
    if (userId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Turn off Smart OTP?')),
        content: Text(
          context.tr(
            'This removes the key from this phone. Make sure you have the same key in an authenticator app so you can confirm payments.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep Smart OTP')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Turn off')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await widget.api.smartOtp.remove(userId);
      await _loadSmart();
    });
  }

  /// The current state in words, with an icon and tone that match it.
  Widget _status(bool setup) {
    final (icon, tone, title, description) = switch (_state) {
      'ready' => (
        Icons.verified_user_rounded,
        SecurityTone.positive,
        'Authenticator ready',
        _smartOn
            ? 'Use your fingerprint or screen lock to fill payment codes. Your key stays on this phone.'
            : 'Use your authenticator to confirm payments. Save recovery codes if available.',
      ),
      'not_set_up' => (
        Icons.gpp_maybe_outlined,
        SecurityTone.warning,
        'Authenticator not set up',
        null,
      ),
      'pending' when setup => (
        Icons.hourglass_top_rounded,
        SecurityTone.neutral,
        'Setup in progress',
        'Finish setup below.',
      ),
      'loading' => (
        Icons.shield_outlined,
        SecurityTone.neutral,
        'Checking your authenticator',
        null,
      ),
      'restricted' => (
        Icons.report_gmailerrorred_rounded,
        SecurityTone.danger,
        'Security needs attention',
        'Continue your security change below.',
      ),
      // An abandoned setup can be restarted after it expires or the session changes.
      _ => (
        Icons.report_gmailerrorred_rounded,
        SecurityTone.danger,
        'Setup paused',
        'Wait up to 10 minutes, then tap Check status to restart setup.',
      ),
    };
    return SecurityStatusCard(
      icon: icon,
      tone: tone,
      title: context.tr(title),
      body: description == null ? null : context.tr(description),
      footer: TextButton.icon(
        onPressed: _busy ? null : _load,
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: Text(context.tr('Check status')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_manage) {
      return SecurityManagementScreen(
        api: widget.api,
        onBack: () {
          setState(() => _manage = false);
          _load();
        },
      );
    }
    final setup = _state == 'pending' && _secret != null;
    return WorkspaceContent(
      children: [
        NenePageIntro(
          title: context.tr('Transaction security'),
          icon: Icons.shield_outlined,
          description: context.tr(
            'Use an authenticator to confirm transfers and payments.',
          ),
        ),
        const SizedBox(height: 12),
        SecurityProgressSlot(
          busy: _busy,
          label: context.tr('Checking authenticator'),
        ),
        const SizedBox(height: 12),
        _status(setup),
        if (_message != null) ...[
          const SizedBox(height: 12),
          SecurityNotice(_message!, live: true),
        ],
        if (_state == 'not_set_up') ...[
          const SizedBox(height: 24),
          SectionTitle(context.tr('Before you start')),
          SecurityPanel(
            children: [
              _Hint(
                Icons.schedule_rounded,
                context.tr('Start within five minutes of signing in.'),
              ),
              const SizedBox(height: 16),
              _Hint(
                Icons.phonelink_lock_rounded,
                context.tr(
                  'Choose a time-based code in your authenticator app.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _start,
            child: Text(context.tr('Set up authenticator')),
          ),
        ] else if (setup) ...[
          if (_smartAvailable && !_hidden) ...[
            const SizedBox(height: 24),
            const SectionTitle('Smart OTP'),
            SecurityPanel(
              children: [
                _Hint(
                  Icons.fingerprint_rounded,
                  context.tr(
                    'Your key stays on this phone. Unlock it to fill each code.',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _smartSetup,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: Text(context.tr('Use Smart OTP on this phone')),
                ),
              ],
            ),
          ],
          const SizedBox(height: 24),
          SectionTitle(
            context.tr(
              _smartAvailable
                  ? 'Or link an authenticator app'
                  : 'Link your authenticator',
            ),
          ),
          SecurityPanel(
            children: [
              SecurityStep(
                number: 1,
                title: context.tr('Open your authenticator app'),
                body: context.tr('Add Nene as a time-based account.'),
              ),
              const SizedBox(height: 22),
              SecurityStep(
                number: 2,
                title: context.tr('Enter this setup key'),
                body: context.tr('Press and hold to copy. Keep it private.'),
                child: _hidden
                    ? const SecurityHiddenNotice()
                    : SecurityKeyBlock(
                        secret: _secret!,
                        semanticsLabel: context.tr(
                          'Private authenticator setup key',
                        ),
                      ),
              ),
              const SizedBox(height: 22),
              SecurityStep(
                number: 3,
                title: context.tr('Enter the 6-digit code'),
                body: context.tr('Use the code shown for Nene.'),
                child: _hidden
                    ? null
                    : TextField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        style: securityCodeStyle(),
                        decoration: securityCodeDecoration(
                          context.tr('Authenticator code'),
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy || _hidden ? null : _verify,
            child: Text(context.tr('Verify setup')),
          ),
        ],
        if (_state == 'ready' && _smartAvailable) ...[
          const SizedBox(height: 24),
          const SectionTitle('Smart OTP'),
          SecurityPanel(
            children: [
              _Hint(
                _smartOn
                    ? Icons.fingerprint_rounded
                    : Icons.phonelink_lock_rounded,
                context.tr(
                  _smartOn
                      ? 'Smart OTP is on for this phone.'
                      : 'Smart OTP is off on this phone. You can turn it on during authenticator setup or replacement, if available.',
                ),
              ),
              if (_smartOn) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _busy ? null : _smartOff,
                    child: Text(context.tr('Turn off Smart OTP on this phone')),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (['ready', 'restricted'].contains(_state)) ...[
          const SizedBox(height: 24),
          SectionTitle(context.tr('More options')),
          _ManageTile(
            onTap: _busy ? null : () => setState(() => _manage = true),
          ),
        ],
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: NeneColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: NeneColors.ink, size: 20),
      ),
      const SizedBox(width: 14),
      Expanded(child: Text(text)),
    ],
  );
}

class _ManageTile extends StatelessWidget {
  const _ManageTile({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: NeneColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: onTap == null
                      ? NeneColors.line
                      : NeneColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.manage_accounts_outlined,
                  color: onTap == null ? NeneColors.muted : NeneColors.ink,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Manage authenticator and recovery'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      context.tr(
                        'Change authenticators or manage recovery codes if available.',
                      ),
                      style: TextStyle(color: NeneColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: NeneColors.muted),
            ],
          ),
        ),
      ),
    ),
  );
}
