import '../l10n/nene_language.dart';

import 'package:flutter/material.dart';
import '../data/account_history_api.dart';
import '../data/banking_repository.dart';
import '../data/user_profile.dart';
import '../session_controller.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart';

class AccountHistoryScreen extends StatefulWidget {
  const AccountHistoryScreen({
    super.key,
    required this.session,
    required this.api,
    required this.account,
    this.initialMonth,
  });
  final SessionController session;
  final AccountHistoryApi api;
  final BankAccount account;
  final String? initialMonth;
  @override
  State<AccountHistoryScreen> createState() => _AccountHistoryScreenState();
}

class _AccountHistoryScreenState extends State<AccountHistoryScreen> {
  static final _monthPattern = RegExp(r'^(20\d{2}|2100)-(0[1-9]|1[0-2])$');
  final _month = TextEditingController();
  final _entries = <HistoryEntry>[];
  bool _busy = false, _loaded = false;
  // Places each message beside the control that resolves it.
  _Failure? _failure;
  String? _message, _cursor;
  String _activeMonth = '';
  @override
  void initState() {
    super.initState();
    _month.text = widget.initialMonth ?? _currentMonth();
    _load();
  }

  String _currentMonth() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _month.dispose();
    super.dispose();
  }

  /// Steps from the typed (or last shown) month; [_load] still validates it.
  void _shift(int delta) {
    final typed = _month.text.trim();
    final base = _monthPattern.hasMatch(typed)
        ? typed
        : _activeMonth.isNotEmpty
        ? _activeMonth
        : _currentMonth();
    final index =
        int.parse(base.substring(0, 4)) * 12 +
        int.parse(base.substring(5)) -
        1 +
        delta;
    _month.text =
        '${index ~/ 12}-${(index % 12 + 1).toString().padLeft(2, '0')}';
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (_busy) return;
    final month = more ? _activeMonth : _month.text.trim();
    if (!_monthPattern.hasMatch(month)) {
      setState(() {
        _message = context.tr(
          'Enter a month from 2000-01 to 2100-12 (YYYY-MM).',
        );
        _failure = _Failure.invalidMonth;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      if (!more) {
        _entries.clear();
        _cursor = null;
        _loaded = false;
        _activeMonth = month;
      }
    });
    try {
      final page = await widget.session.authorized(
        (token) => widget.api.read(
          token,
          widget.account.id,
          month,
          cursor: more ? _cursor : null,
        ),
        role: AppRole.customer,
      );
      if (mounted) {
        setState(() {
          // A malformed/cross-account response must never be displayed as money history.
          if (page.entries.any(
            (entry) =>
                entry.currency != widget.account.currency ||
                _entries.any((old) => old.id == entry.id),
          )) {
            throw FormatException(context.tr('Invalid history page.'));
          }
          _entries.addAll(page.entries);
          _cursor = page.nextCursor;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = more
              ? context.tr(
                  'Could not load more transactions. Retry, or refresh this month.',
                )
              : context.tr('Could not load this account’s history. Try again.');
          _failure = more ? _Failure.more : _Failure.month;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = _message == null
        ? null
        : Semantics(
            liveRegion: true,
            child: _Alert(
              _message!,
              action: _failure == _Failure.month
                  ? TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: _busy ? null : () => _load(),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(context.tr('Try again')),
                    )
                  : null,
            ),
          );
    return WorkspaceContent(
      children: [
        NenePageIntro(title: context.tr('Transaction history')),
        NeneSurface(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AccountStrip(widget.account),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final previous = IconButton.filledTonal(
                    tooltip: context.tr('Previous month'),
                    onPressed: _busy ? null : () => _shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  );
                  final next = IconButton.filledTonal(
                    tooltip: context.tr('Next month'),
                    onPressed: _busy ? null : () => _shift(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  );
                  final field = TextField(
                    controller: _month,
                    enabled: !_busy,
                    keyboardType: TextInputType.datetime,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      fontFeatures: neneTabularFigures,
                    ),
                    decoration: InputDecoration(
                      labelText: context.tr('Month (YYYY-MM)'),
                      floatingLabelAlignment: FloatingLabelAlignment.center,
                      suffixIcon: NeneClearTextButton(
                        controller: _month,
                        enabled: !_busy,
                      ),
                    ),
                    onSubmitted: (_) => _load(),
                  );
                  final labelWidth = MediaQuery.textScalerOf(
                    context,
                  ).scale(134);
                  if (constraints.maxWidth < labelWidth + 146) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        field,
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [previous, next],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      previous,
                      const SizedBox(width: 4),
                      Expanded(child: field),
                      const SizedBox(width: 4),
                      next,
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            _month.text = _currentMonth();
                            _load();
                          },
                    child: Text(context.tr('Current month')),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _load(),
                    child: Text(context.tr('Show month')),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.schedule_rounded, size: 16, color: NeneColors.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                context.tr('Posted transactions · Vietnam time (UTC+7)'),
                style: TextStyle(color: NeneColors.muted, fontSize: 12.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 4,
          child: _busy
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    semanticsLabel: context.tr('Loading transaction history'),
                  ),
                )
              : null,
        ),
        if (message != null && _failure != _Failure.more) ...[
          const SizedBox(height: 12),
          message,
        ],
        if (_loaded) ...[
          const SizedBox(height: 16),
          SectionTitle(
            context.tr('History for {month}', {'month': _activeMonth}),
          ),
          if (_entries.isEmpty)
            NeneSurface(
              tone: NeneSurfaceTone.subtle,
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
              child: Column(
                children: [
                  const _Badge(
                    Icons.receipt_long_outlined,
                    background: NeneColors.surfaceSubtle,
                    foreground: NeneColors.ink,
                    size: 56,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    context.tr('No posted transactions this month.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: NeneColors.muted),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _shift(-1),
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: Text(context.tr('View previous month')),
                  ),
                ],
              ),
            )
          else
            _Statement(entries: _entries, account: widget.account),
          if (message != null && _failure == _Failure.more) ...[
            const SizedBox(height: 12),
            message,
          ],
          if (_cursor != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _load(more: true),
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more_rounded),
              label: Text(context.tr('Load more')),
            ),
          ],
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(
    this.icon, {
    required this.background,
    required this.foreground,
    this.size = 44,
    this.semanticLabel,
  });
  final IconData icon;
  final Color background, foreground;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(
      icon,
      color: foreground,
      size: size * .5,
      semanticLabel: semanticLabel,
    ),
  );
}

class _AccountStrip extends StatelessWidget {
  const _AccountStrip(this.account);
  final BankAccount account;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        _Badge(
          switch (account.type) {
            'saving' => Icons.savings_outlined,
            'mortgage' => Icons.home_work_outlined,
            _ => Icons.account_balance_wallet_outlined,
          },
          background: Colors.white,
          foreground: NeneColors.ink,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(account.typeLabel),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                account.accountNumber,
                style: const TextStyle(
                  color: NeneColors.muted,
                  fontSize: 13.5,
                  letterSpacing: .8,
                  fontFeatures: neneTabularFigures,
                ),
              ),
              if (account.isDemo) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: NeneColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    context.tr('Test account'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: NeneColors.ink,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Which control a message belongs beside.
enum _Failure { invalidMonth, month, more }

class _Alert extends StatelessWidget {
  const _Alert(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(14, 14, 14, action == null ? 14 : 4),
    decoration: BoxDecoration(
      color: NeneColors.errorSurface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.error_outline_rounded,
          size: 20,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: const TextStyle(fontSize: 13.5, color: NeneColors.ink),
              ),
              ?action,
            ],
          ),
        ),
      ],
    ),
  );
}

DateTime _vietnamTime(HistoryEntry entry) =>
    entry.postedAt.add(const Duration(hours: 7));

class _Statement extends StatelessWidget {
  const _Statement({required this.entries, required this.account});

  final List<HistoryEntry> entries;
  final BankAccount account;

  @override
  Widget build(BuildContext context) {
    final days = <DateTime, List<HistoryEntry>>{};
    for (final entry in entries) {
      final time = _vietnamTime(entry);
      final day = DateTime.utc(time.year, time.month, time.day);
      (days[day] ??= []).add(entry);
    }
    final dates = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Semantics(
              header: true,
              child: Text(
                dates.formatFullDate(day.key),
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: NeneColors.ink),
              ),
            ),
          ),
          NeneSurface(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, entry) in day.value.indexed) ...[
                  if (index > 0) const Divider(indent: 66, endIndent: 14),
                  _EntryRow(entry, key: ValueKey(entry.id), account: account),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// One statement line with a signed amount and on-demand reference details.
class _EntryRow extends StatelessWidget {
  const _EntryRow(this.entry, {super.key, required this.account});
  final HistoryEntry entry;
  final BankAccount account;

  @override
  Widget build(BuildContext context) {
    final credit = entry.direction == 'credit';
    final time = TimeOfDay.fromDateTime(_vietnamTime(entry));
    final clock = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(time, alwaysUse24HourFormat: true);
    const small = TextStyle(color: NeneColors.muted, fontSize: 12.5);
    final title = Text(
      context.tr(
        entry.kind == 'interbank_transfer'
            ? 'Other-bank transfer'
            : entry.kindLabel,
      ),
      style: Theme.of(context).textTheme.titleMedium,
    );
    final amountLabel =
        '${credit ? '+' : '−'}${account.amountLabel(entry.amountMinor)}';
    final amountStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      color: NeneColors.ink,
      fontFeatures: neneTabularFigures,
    );
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: _Badge(
        credit ? Icons.south_west_rounded : Icons.north_east_rounded,
        background: NeneColors.surfaceSubtle,
        foreground: NeneColors.ink,
        size: 40,
        semanticLabel: context.tr(credit ? 'Money in' : 'Money out'),
      ),
      title: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        spacing: 10,
        overflowSpacing: 3,
        children: [
          title,
          NeneAmount(
            amountLabel,
            currency: account.currency,
            style: amountStyle,
          ),
        ],
      ),
      subtitle: Text(
        '$clock · ${context.tr('Posted')}',
        style: small.copyWith(fontFeatures: neneTabularFigures),
      ),
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: NeneColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('Transaction reference'), style: small),
                const SizedBox(height: 4),
                SelectableText(
                  entry.reference,
                  style: const TextStyle(fontFeatures: neneTabularFigures),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
