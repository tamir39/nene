import '../l10n/nene_language.dart';

import 'dart:math';
import 'package:flutter/material.dart';
import '../data/demo_accounts_api.dart';
import '../data/profile_api.dart';
import '../data/user_profile.dart';
import '../session_controller.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart'
    show
        NeneAvatar,
        NeneClearTextButton,
        NenePageIntro,
        NeneSurface,
        NeneSurfaceTone,
        SectionTitle;
import 'vnd_amount_formatter.dart';

class DemoAccountScreen extends StatefulWidget {
  const DemoAccountScreen({
    super.key,
    required this.session,
    required this.api,
    required this.customerId,
    required this.customerName,
    required this.onDone,
  });
  final SessionController session;
  final DemoAccountsApi api;
  final String customerId, customerName;
  final VoidCallback onDone;
  @override
  State<DemoAccountScreen> createState() => _DemoAccountScreenState();
}

class _DemoAccountScreenState extends State<DemoAccountScreen> {
  final _reason = TextEditingController(),
      _principal = TextEditingController(),
      _months = TextEditingController();
  String _type = 'saving';
  var _paymentInterval = _PaymentInterval.monthly;
  bool _confirmed = false, _busy = false, _blocked = false;
  String? _message, _key;
  Map<String, dynamic>? _attempt;
  bool get _editable => !_busy && _attempt == null;
  @override
  void dispose() {
    for (final controller in [_reason, _principal, _months]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _newKey() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _submit() async {
    if (_busy || _blocked) return;
    FocusScope.of(context).unfocus();
    if (_attempt == null) {
      final reason = _reason.text.trim(),
          raw = VndAmountFormatter.digits(_principal.text) ?? '';
      final months = int.tryParse(_months.text.trim());
      final principal = BigInt.tryParse(raw);
      if (!_confirmed ||
          reason.length < 5 ||
          reason.length > 500 ||
          RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(reason) ||
          (_type == 'mortgage' &&
              (!RegExp(r'^[1-9]\d{0,12}$').hasMatch(raw) ||
                  principal == null ||
                  principal > BigInt.from(1000000000000) ||
                  months == null ||
                  months < 1 ||
                  months > 360 ||
                  principal < BigInt.from(months)))) {
        setState(
          () => _message = context.tr(
            _type == 'mortgage'
                ? 'Confirm the test details. Enter a reason of 5–500 characters, a term of 1–360 months, and a whole VND principal between the number of months and 1 trillion.'
                : 'Confirm the test details and enter a reason (5–500 characters).',
          ),
        );
        return;
      }
      _attempt = Map.unmodifiable({
        'type': _type,
        'reason': reason,
        'syntheticConfirmed': true,
        if (_type == 'mortgage') ...{
          'principalMinor': raw,
          'termMonths': months,
          'paymentInterval': _paymentInterval.name,
        },
      });
      _key = _newKey();
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.session.authorized(
        (token) =>
            widget.api.create(token, widget.customerId, _key!, _attempt!),
        role: AppRole.officer,
      );
      if (mounted) widget.onDone();
    } catch (error) {
      if (mounted) {
        setState(() {
          if (error is ApiException &&
              error.failure == ApiFailure.invalidInput) {
            _attempt = null;
            _key = null;
            _message = context.tr('Check the account details and try again.');
            return;
          }
          _blocked =
              error is ApiException &&
              [
                ApiFailure.conflict,
                ApiFailure.forbidden,
                ApiFailure.notFound,
              ].contains(error.failure);
          _message = _blocked
              ? context.tr(
                  'This account could not be added. Use a test customer who doesn’t have this account type yet.',
                )
              : context.tr(
                  'Can’t confirm the account was created. Retry the same request or check the customer before starting again.',
                );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mortgage = _type == 'mortgage';
    return WorkspaceContent(
      children: [
        NenePageIntro(title: context.tr('Add test account')),
        NeneSurface(
          tone: NeneSurfaceTone.subtle,
          child: Row(
            children: [
              NeneAvatar(widget.customerName),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Customer'),
                      style: TextStyle(color: NeneColors.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.customerName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Note(
          icon: Icons.science_outlined,
          text: context.tr(
            'Use a test customer (.invalid or .test email). Each account type starts at 0 VND and can be opened once.',
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(context.tr('Account type')),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _TypeTile(
                icon: Icons.savings_outlined,
                label: context.tr('Savings'),
                caption: context.tr('Opens at 0 VND'),
                selected: !mortgage,
                onTap: _editable
                    ? () => setState(() => _type = 'saving')
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _TypeTile(
                icon: Icons.home_work_outlined,
                label: context.tr('Mortgage'),
                caption: context.tr('Sample 0% schedule'),
                selected: mortgage,
                onTap: _editable
                    ? () => setState(() => _type = 'mortgage')
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        SectionTitle(
          mortgage ? context.tr('Sample schedule') : context.tr('Details'),
        ),
        NeneSurface(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (mortgage) ...[
                _Note(
                  icon: Icons.info_outline_rounded,
                  text: context.tr(
                    'Sample schedule at 0% interest. The first payment is due one interval after setup.',
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _principal,
                  enabled: _editable,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [VndAmountFormatter()],
                  style: const TextStyle(fontFeatures: neneTabularFigures),
                  decoration: InputDecoration(
                    labelText: context.tr('Sample principal (VND)'),
                    suffixIcon: NeneClearTextButton(
                      controller: _principal,
                      enabled: _editable,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _months,
                  enabled: _editable,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontFeatures: neneTabularFigures),
                  decoration: InputDecoration(
                    labelText: context.tr('Term (months)'),
                    suffixIcon: NeneClearTextButton(
                      controller: _months,
                      enabled: _editable,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SectionTitle(context.tr('Payment interval')),
                Material(
                  type: MaterialType.transparency,
                  child: RadioGroup<_PaymentInterval>(
                    groupValue: _paymentInterval,
                    onChanged: (interval) {
                      if (_editable && interval != null) {
                        setState(() => _paymentInterval = interval);
                      }
                    },
                    child: Column(
                      children: [
                        RadioListTile<_PaymentInterval>(
                          value: _PaymentInterval.monthly,
                          title: Text(context.tr('Monthly')),
                          contentPadding: EdgeInsets.zero,
                          enabled: _editable,
                        ),
                        RadioListTile<_PaymentInterval>(
                          value: _PaymentInterval.biweekly,
                          title: Text(context.tr('Every 2 weeks')),
                          contentPadding: EdgeInsets.zero,
                          enabled: _editable,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _reason,
                enabled: _editable,
                maxLength: 500,
                decoration: InputDecoration(
                  labelText: context.tr('Reason for opening'),
                  suffixIcon: NeneClearTextButton(
                    controller: _reason,
                    enabled: _editable,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CheckboxListTile(
          value: _confirmed,
          onChanged: _editable
              ? (value) => setState(() => _confirmed = value ?? false)
              : null,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
          tileColor: NeneColors.surfaceSubtle,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            context.tr('I confirm these are test customer details.'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: _Note(
              icon: Icons.error_outline_rounded,
              text: _message!,
              error: true,
            ),
          ),
        ],
        if (_busy) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            semanticsLabel: context.tr('Creating account'),
            borderRadius: BorderRadius.all(Radius.circular(99)),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy || _blocked ? null : _submit,
          child: Text(
            _attempt == null
                ? context.tr('Create account')
                : context.tr('Retry same request'),
          ),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : widget.onDone,
          child: Text(context.tr('Check customer')),
        ),
      ],
    );
  }
}

enum _PaymentInterval { monthly, biweekly }

/// One option of the Savings / Mortgage selector.
class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.icon,
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label, caption;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    enabled: onTap != null,
    child: Opacity(
      opacity: onTap == null && !selected ? .55 : 1,
      child: Material(
        color: selected ? NeneColors.surfaceSubtle : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected ? NeneColors.ink : NeneColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: selected
                            ? NeneColors.ink
                            : NeneColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        icon,
                        size: 22,
                        color: selected ? Colors.white : NeneColors.ink,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: selected ? NeneColors.ink : NeneColors.muted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  style: const TextStyle(
                    color: NeneColors.muted,
                    fontSize: 12.5,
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

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.error = false});
  final IconData icon;
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? NeneColors.errorSurface : NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: error ? Theme.of(context).colorScheme.error : NeneColors.ink,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
      ],
    ),
  );
}
