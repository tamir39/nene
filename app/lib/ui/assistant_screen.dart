import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../assistant_controller.dart';
import '../data/assistant_api.dart';
import '../l10n/nene_language.dart';
import 'nene_brand.dart';
import 'nene_components.dart';

/// Example questions the rule-based assistant understands. Tapping one sends
/// its text through the ordinary send path.
const _suggestions = [
  (Icons.history_rounded, 'Transactions this month'),
  (Icons.send_rounded, 'Transfer money'),
  (Icons.receipt_long_outlined, 'Pay my electricity bill'),
  (Icons.phone_iphone_rounded, 'Top up my phone'),
];

// Short display copy for fixed replies from the existing API. Keep open-ended
// replies as received and use the action's validated month in history replies.
const _fixedReplies = {
  'I can help you open monthly transaction history':
      'Ask me about transfers, balances, bills or your transaction history.',
  'Please ask for one activity at a time:':
      'Ask about one thing at a time so I can help.',
  'Flight, hotel and e-commerce flows are not implemented yet.':
      'Flights, hotels and shopping aren’t available here. You can browse sample movie tickets.',
  'Open the labelled movie-ticket demo':
      'Browse movie tickets and preview an order. Test orders don’t issue tickets.',
  'Open the labelled phone top-up demo.':
      'Open Phone top-up to review a test payment. Real phone balances are unaffected.',
  'Open the labelled electricity and water bill demos.':
      'Open Bills to review a test payment for electricity or water.',
  'Which single month would you like?':
      'Which month? Try “this month” or “October 2026”.',
  'I can open the other-bank transfer demo.':
      'Choose a test bank and recipient. Review the details before you send.',
  'I can open the same-bank demo transfer screen.':
      'Choose an account and review your transfer before you send.',
  'I can open the simulated cash deposit screen.':
      'Choose an account and review your deposit before you confirm.',
  'I can open the simulated cash withdrawal screen.':
      'Choose an account and review your withdrawal before you confirm.',
};

IconData _activityIcon(AssistantActivity activity) => switch (activity) {
  AssistantActivity.history => Icons.history_rounded,
  AssistantActivity.transfer => Icons.send_rounded,
  AssistantActivity.interbankTransfer => Icons.account_balance_outlined,
  AssistantActivity.deposit => Icons.add_card_outlined,
  AssistantActivity.withdrawal => Icons.payments_outlined,
  AssistantActivity.bills => Icons.receipt_long_outlined,
  AssistantActivity.phone => Icons.phone_iphone_rounded,
  AssistantActivity.movieTickets => Icons.local_movies_outlined,
};

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({
    super.key,
    required this.controller,
    required this.onAction,
  });
  final AssistantController controller;
  final ValueChanged<AssistantAction> onAction;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  void _changed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? suggestion]) {
    final text = suggestion ?? _text.text;
    if (widget.controller.busy ||
        text.trim().isEmpty ||
        text.trim().length > 500) {
      return;
    }
    _text.clear();
    FocusScope.of(context).unfocus();
    widget.controller.send(text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final chat = widget.controller;
      final empty = chat.messages.isEmpty && !chat.busy && chat.error == null;
      return SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                if (!empty) _header(chat),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // Leave room for the content inset and the reply mark.
                      final bubble = math.min(
                        (constraints.maxWidth - 40 - 36) * .96,
                        520.0,
                      );
                      return ListView(
                        controller: _scroll,
                        padding: EdgeInsets.fromLTRB(
                          20,
                          empty ? 22 : 4,
                          20,
                          20,
                        ),
                        children: empty
                            ? [_welcome()]
                            : [
                                for (final message in chat.messages)
                                  message.isCustomer
                                      ? _CustomerBubble(
                                          message.text,
                                          maxWidth: bubble,
                                        )
                                      : _AssistantBubble(
                                          message,
                                          maxWidth: bubble,
                                          busy: chat.busy,
                                          onAction: widget.onAction,
                                        ),
                                if (chat.busy) const _TypingBubble(),
                                if (chat.error != null)
                                  _ErrorCard(
                                    chat.error!,
                                    onRetry: chat.busy ? null : chat.retry,
                                  ),
                              ],
                      );
                    },
                  ),
                ),
                _composer(chat),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _header(AssistantController chat) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 12, 4),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.tr('Nene assistant'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
        PopupMenuButton<String>(
          tooltip: context.tr('Try asking'),
          enabled: !chat.busy,
          icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
          onSelected: _send,
          itemBuilder: (context) => [
            for (final (_, question) in _suggestions)
              PopupMenuItem(
                value: context.tr(question),
                child: Text(context.tr(question)),
              ),
          ],
        ),
        IconButton(
          tooltip: context.tr('Clear conversation'),
          onPressed: chat.clear,
          icon: const Icon(Icons.delete_outline_rounded, size: 20),
        ),
      ],
    ),
  );

  Widget _welcome() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NeneSurface(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _NeneMark(),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                context.tr('How can I help?'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'Ask in English or Vietnamese. Some answers use Google Gemini.',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: NeneColors.muted),
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      SectionTitle(context.tr('Try asking')),
      for (final (icon, question) in _suggestions)
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 48,
          minLeadingWidth: 24,
          iconColor: NeneColors.muted,
          leading: Icon(icon, size: 19),
          trailing: const Icon(Icons.north_east_rounded, size: 15),
          title: Text(
            context.tr(question),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400),
          ),
          onTap: () => _send(context.tr(question)),
        ),
    ],
  );

  Widget _composer(AssistantController chat) {
    const radius = BorderRadius.all(Radius.circular(14));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  enabled: !chat.busy,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  // The limit stays enforced; the counter appears near it.
                  buildCounter:
                      (
                        _, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) => currentLength < 400
                      ? null
                      : Text(
                          '$currentLength/$maxLength',
                          style: const TextStyle(
                            fontSize: 12,
                            color: NeneColors.muted,
                            fontFeatures: neneTabularFigures,
                          ),
                        ),
                  decoration: InputDecoration(
                    labelText: context.tr('Ask Nene'),
                    suffixIcon: NeneClearTextButton(
                      controller: _text,
                      enabled: !chat.busy,
                    ),
                    fillColor: NeneColors.surfaceSubtle,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: BorderSide(color: NeneColors.fieldBorder),
                    ),
                    disabledBorder: const OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: BorderSide(color: NeneColors.line),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: radius,
                      borderSide: BorderSide(
                        color: NeneColors.brandDeep,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _text,
                builder: (context, value, _) {
                  final draft = value.text.trim();
                  return IconButton.filled(
                    tooltip: context.tr('Send message'),
                    onPressed: chat.busy || draft.isEmpty || draft.length > 500
                        ? null
                        : () => _send(),
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                      backgroundColor: NeneColors.brandDeep,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: NeneColors.line,
                      disabledForegroundColor: NeneColors.muted,
                    ),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Keep passwords, codes and personal details out of chat.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Small round Nene mark used as the assistant's avatar.
class _NeneMark extends StatelessWidget {
  const _NeneMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: NeneColors.brandTint,
        shape: BoxShape.circle,
      ),
      child: const NeneLogo(size: 15, wordmark: false),
    ),
  );
}

class _CustomerBubble extends StatelessWidget {
  const _CustomerBubble(this.text, {required this.maxWidth});
  final String text;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: MergeSemantics(
          child: Semantics(
            label: context.tr('You:'),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
              decoration: const BoxDecoration(
                color: NeneColors.brandTint,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(6),
                ),
              ),
              child: Text(
                text,
                style: const TextStyle(
                  color: NeneColors.brandDeep,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble(
    this.message, {
    required this.maxWidth,
    required this.busy,
    required this.onAction,
  });
  final AssistantMessage message;
  final double maxWidth;
  final bool busy;
  final ValueChanged<AssistantAction> onAction;

  String _replyText(BuildContext context) {
    final text = message.text;
    final month = message.actions.singleOrNull?.month;
    if (month != null &&
        text.startsWith('Open your transaction history for ')) {
      return context.tr('View your transactions for {month}.', {
        'month': month,
      });
    }
    for (final entry in _fixedReplies.entries) {
      if (text.startsWith(entry.key)) return context.tr(entry.value);
    }
    return text;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _NeneMark(),
        const SizedBox(width: 8),
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MergeSemantics(
                  child: Semantics(
                    label: context.tr('Nene:'),
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
                      decoration: const BoxDecoration(
                        color: NeneColors.surface,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(6),
                          topRight: Radius.circular(20),
                          bottomLeft: Radius.circular(20),
                          bottomRight: Radius.circular(20),
                        ),
                      ),
                      child: Text(
                        _replyText(context),
                        style: const TextStyle(height: 1.45),
                      ),
                    ),
                  ),
                ),
                for (final action in message.actions)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _ActionLink(
                      action,
                      onTap: busy ? null : () => onAction(action),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// An allowlisted destination the reply offers. It only opens a screen.
class _ActionLink extends StatelessWidget {
  const _ActionLink(this.action, {required this.onTap});
  final AssistantAction action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        color: enabled ? NeneColors.brandTint : NeneColors.surfaceSubtle,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
              child: Row(
                children: [
                  Icon(
                    _activityIcon(action.activity),
                    size: 19,
                    color: enabled ? NeneColors.brandDeep : NeneColors.muted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      action.activity == AssistantActivity.history
                          ? context.tr('View history · {month}', {
                              'month': action.month ?? '',
                            })
                          : context.tr(action.label),
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: enabled
                            ? NeneColors.brandDeep
                            : NeneColors.muted,
                        fontFeatures: neneTabularFigures,
                      ),
                    ),
                  ),
                  if (enabled)
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: NeneColors.brandDeep,
                      size: 19,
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

/// Three pulsing dots in a reply bubble while an answer is pending.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = .5;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      children: [
        const _NeneMark(),
        const SizedBox(width: 8),
        Semantics(
          label: context.tr('Getting an answer'),
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            decoration: const BoxDecoration(
              color: NeneColors.surfaceSubtle,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: NeneColors.ink.withValues(
                          alpha:
                              .35 +
                              .65 *
                                  (math.sin(
                                        (_pulse.value - i * .18) * 2 * math.pi,
                                      ) +
                                      1) /
                                  2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard(this.message, {required this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 14, left: 40),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        decoration: BoxDecoration(
          color: NeneColors.errorSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: error),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      context.tr(message),
                      style: const TextStyle(height: 1.4),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(context.tr('Retry answer')),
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
