import '../l10n/nene_language.dart';

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/payments_api.dart';
import '../data/session_owner.dart';
import 'customer_workspace.dart' show WorkspaceContent;
import 'nene_brand.dart';
import 'nene_components.dart'
    show
        NeneAmount,
        NeneBanner,
        NenePageIntro,
        NeneSurface,
        NeneSurfaceTone,
        SectionTitle;
import 'smart_otp_button.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({
    super.key,
    required this.api,
    this.initialService,
    this.movies = false,
    this.openCheckout,
  });
  final PaymentsApi api;
  final String? initialService;
  final bool movies;
  final Future<bool> Function(Uri)? openCheckout;
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen>
    with WidgetsBindingObserver {
  final _code = TextEditingController();
  PaymentConfiguration? _configuration;
  List<PaymentOrder> _recent = [];
  PaymentReview? _review;
  PaymentPreview? _preview;
  PaymentStatus? _status;
  String? _requestId, _error;
  bool _busy = false, _attempted = false, _expired = false, _hidden = false;
  Timer? _expiry;
  // Catalog presentation only: the highlighted service tile/card.
  late String? _focus = widget.initialService;
  final _cardKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_run(_load));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiry?.cancel();
    _code.dispose();
    _review = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() {
      _hidden = state != AppLifecycleState.resumed;
      if (_hidden) _code.clear();
    });
  }

  Future<void> _load() async {
    final configuration = await widget.api.configuration();
    final recent = await widget.api.recent();
    if (!mounted) return;
    setState(() {
      _configuration = configuration;
      _recent = recent;
    });
  }

  Future<void> _run(
    Future<void> Function() work, {
    bool confirming = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on SessionMutationRejected {
      if (mounted) {
        setState(() {
          if (confirming) _status = const PaymentStatus(state: 'rejected');
          _error = confirming
              ? context.tr(
                  'Confirmation was not accepted. Check status before a new review, and use a fresh authenticator code. After too many attempts, wait 15 minutes.',
                )
              : context.tr(
                  'Check recent payments first. A pending checkout or paid bill can’t be repeated. You also need an active authenticator and a current, accepted reference photo.',
                );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (confirming) _status = const PaymentStatus(state: 'unknown');
          _error = confirming
              ? context.tr(
                  'Confirmation outcome is uncertain. Sign in again and check recent payments before starting another checkout. Do not repeat this code.',
                )
              : context.tr(
                  'Payments could not be loaded. Try again, or sign in again if your session has ended.',
                );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepare(PaymentServiceOffer service) => _run(() async {
    final review = await widget.api.review(service.id, expected: service);
    if (!mounted) return;
    setState(() {
      _review = review;
      _preview = null;
      _requestId = review.requestId;
      _status = null;
      _attempted = false;
      _expired = !review.expiresAt.isAfter(DateTime.now());
      _code.clear();
    });
    _expiry?.cancel();
    if (!_expired) {
      _expiry = Timer(review.expiresAt.difference(DateTime.now()), () {
        if (!mounted || _attempted) return;
        setState(() {
          _expired = true;
          _code.clear();
        });
      });
    }
  });

  Future<void> _previewOffer(PaymentServiceOffer service) => _run(() async {
    final preview = await widget.api.preview(service.id);
    if (!mounted) return;
    setState(() {
      _preview = preview;
      _review = null;
      _status = null;
      _requestId = null;
      _code.clear();
    });
  });

  Future<void> _confirm() async {
    final review = _review;
    if (review == null || _attempted || _expired || _hidden) return;
    final code = _code.text.trim();
    _code.clear();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _error = context.tr('Enter a six-digit authenticator code.'),
      );
      return;
    }
    if (!review.expiresAt.isAfter(DateTime.now())) {
      setState(() => _expired = true);
      return;
    }
    setState(() => _attempted = true);
    _expiry?.cancel();
    await _run(() async {
      final status = await widget.api.confirm(review, code);
      if (!mounted) return;
      setState(() {
        _status = status;
        _review = null; // The signed review is single-attempt, never persisted.
      });
    }, confirming: true);
  }

  Future<void> _check(String id) => _run(() async {
    final status = await widget.api.status(id);
    if (!mounted) return;
    setState(() {
      _requestId = id;
      _status = status;
      _review = null;
      _preview = null;
      _attempted = true;
      _code.clear();
    });
    _expiry?.cancel();
  });

  Future<void> _open() async {
    final status = _status;
    final order = status?.order;
    if (_busy ||
        status?.checkoutUrl == null ||
        order == null ||
        order.state != 'awaiting_payment') {
      return;
    }
    if (!order.expiresAt.isAfter(DateTime.now())) {
      setState(
        () => _error = context.tr(
          'This checkout link expired. Check status before you try again.',
        ),
      );
      return;
    }
    // Only an explicit tap opens the external sandbox, after session adoption.
    // The backend URL is checked again at the navigation boundary.
    try {
      final uri = checkedCheckoutUrl(status!.checkoutUrl.toString());
      final opened =
          await (widget.openCheckout?.call(uri) ??
              launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
                webOnlyWindowName: '_blank',
              ));
      if (!opened && mounted) {
        setState(
          () => _error = context.tr(
            'Couldn’t open VNPay. Allow the new tab and try again.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = context.tr(
            'Couldn’t open VNPay. Check status before trying again.',
          ),
        );
      }
    }
  }

  void _catalog() {
    _expiry?.cancel();
    setState(() {
      _review = null;
      _preview = null;
      _status = null;
      _requestId = null;
      _attempted = false;
      _expired = false;
      _error = null;
      _code.clear();
    });
    unawaited(_run(_load));
  }

  /// Highlights a service and brings its bill card into view. Presentation
  /// only: every card stays listed and keeps its own review action.
  void _focusService(String id) {
    setState(() => _focus = id);
    final target = _cardKeys[id]?.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        alignment: .05,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => WorkspaceContent(
    key: ValueKey(
      _status != null
          ? 'payment-status'
          : _review != null
          ? 'payment-review'
          : _preview != null
          ? 'payment-preview'
          : 'payment-catalog',
    ),
    children: [
      if (_status == null && _review == null && _preview == null) ...[
        NenePageIntro(
          title: widget.movies
              ? context.tr('Movie tickets')
              : context.tr('Bills and top-ups'),
          icon: widget.movies
              ? Icons.local_movies_outlined
              : Icons.receipt_long_outlined,
          description: widget.movies
              ? context.tr('Test payments · No tickets or seats')
              : context.tr('Test payment · No charge'),
        ),
        const SizedBox(height: 16),
      ],
      if (_busy) ...[
        LinearProgressIndicator(
          semanticsLabel: context.tr('Loading payments'),
          borderRadius: const BorderRadius.all(Radius.circular(99)),
        ),
        const SizedBox(height: 12),
      ],
      if (_error != null) ...[_Alert(_error!), const SizedBox(height: 16)],
      if (_status != null)
        ..._statusView(context)
      else if (_review != null)
        ..._reviewView(context)
      else if (_preview != null)
        ..._previewView(context)
      else
        ..._catalogView(context),
    ],
  );

  List<Widget> _catalogView(BuildContext context) {
    final config = _configuration;
    final services = [
      ...?config?.services,
    ].where((service) => service.isMovie == widget.movies).toList();
    final recent = _recent
        .where((order) => order.service.isMovie == widget.movies)
        .toList();
    // Picker tiles keep the catalog order; only the cards move a preset first.
    final picker = [...services];
    if (widget.initialService != null) {
      services.sort(
        (a, b) => (a.id == widget.initialService ? 0 : 1).compareTo(
          b.id == widget.initialService ? 0 : 1,
        ),
      );
    }
    return [
      if (config != null && !config.enabled) ...[
        _InfoCard(
          icon: Icons.hourglass_top_rounded,
          title: context.tr('Checkout unavailable'),
          text: context.tr(
            'You can browse offers while checkout is unavailable.',
          ),
        ),
        const SizedBox(height: 24),
      ],
      if (config != null && config.enabled) ...[
        _Note(
          icon: Icons.lock_outline_rounded,
          text: context.tr(
            'Use VNPay test details, an authenticator code and an approved reference photo.',
          ),
        ),
        const SizedBox(height: 16),
      ],
      if (config != null) ...[
        SectionTitle(
          widget.movies
              ? context.tr('Ticket offers')
              : context.tr('Choose a service'),
        ),
        if (!widget.movies && picker.length > 1) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final scaled = MediaQuery.textScalerOf(context).scale(110);
              final tileWidth =
                  (constraints.maxWidth - gap * (picker.length - 1)) /
                  picker.length;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final service in picker)
                    SizedBox(
                      width: tileWidth >= scaled
                          ? tileWidth
                          : constraints.maxWidth,
                      child: _ServiceTile(
                        service: service,
                        selected: _focus == service.id,
                        onTap: () => _focusService(service.id),
                        compact: tileWidth < scaled,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
        if (services.isEmpty)
          _EmptyState(
            icon: widget.movies
                ? Icons.local_movies_outlined
                : Icons.receipt_long_outlined,
            title: context.tr('No offers available'),
            text: context.tr('Refresh to check for offers.'),
          ),
        for (final service in services) ...[
          _OfferCard(
            key: _cardKeys.putIfAbsent(service.id, GlobalKey.new),
            service: service,
            highlighted: !widget.movies && _focus == service.id,
            blocked: _blocked(service),
            action: OutlinedButton(
              style: _tonalButton,
              onPressed:
                  _busy ||
                      (!widget.movies && (!config.enabled || _blocked(service)))
                  ? null
                  : () => widget.movies
                        ? _previewOffer(service)
                        : _prepare(service),
              child: Text(
                widget.movies
                    ? context.tr('View ticket details')
                    : context.tr(
                        'Review ${service.id == 'phone' ? 'phone top-up' : '${service.id} bill'}',
                      ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        SectionTitle(context.tr('Recent payments')),
        if (recent.isEmpty && !_busy)
          _EmptyState(
            icon: Icons.history_rounded,
            title: context.tr('No recent payments'),
            text: widget.movies
                ? context.tr('Your ticket payments will appear here.')
                : context.tr('Your payments will appear here.'),
          )
        else if (recent.isNotEmpty)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, order) in recent.indexed) ...[
                  if (index > 0) const Divider(indent: 72),
                  _HistoryRow(
                    order: order,
                    onTap: _busy ? null : () => _check(order.id),
                  ),
                ],
              ],
            ),
          ),
      ],
      const SizedBox(height: 12),
      Center(
        child: TextButton.icon(
          onPressed: _busy ? null : () => _run(_load),
          icon: const Icon(Icons.refresh_rounded),
          label: Text(context.tr('Refresh services & payments')),
        ),
      ),
    ];
  }

  bool _blocked(PaymentServiceOffer service) => _recent.any(
    (order) =>
        order.service.id == service.id &&
        (order.state == 'awaiting_payment' ||
            (const {'electricity', 'water'}.contains(service.id) &&
                order.state == 'paid')),
  );

  List<Widget> _previewView(BuildContext context) {
    final preview = _preview!;
    return [
      NenePageIntro(
        title: context.tr('Ticket details'),
        icon: Icons.confirmation_number_outlined,
      ),
      const SizedBox(height: 16),
      _Summary(
        service: preview.service,
        rows: [_Row(context.tr('Tickets'), '1 test ticket'), ..._checkoutRows],
      ),
      const SizedBox(height: 16),
      NeneBanner(
        icon: Icons.visibility_outlined,
        title: context.tr('Preview only'),
        body: context.tr('This preview creates no order or seat reservation.'),
      ),
      const SizedBox(height: 16),
      if (!preview.checkoutAvailable)
        _Note(
          icon: Icons.hourglass_top_rounded,
          text: context.tr(
            'You can browse offers. Test checkout isn’t ready yet.',
          ),
        )
      else if (_blocked(preview.service))
        _Note(
          icon: Icons.schedule_rounded,
          warning: true,
          text: context.tr(
            'A checkout is pending. Check it in Recent payments first.',
          ),
        )
      else
        _Note(
          icon: Icons.lock_outline_rounded,
          text: context.tr(
            'Review the details and approve the test payment with your authenticator.',
          ),
        ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed:
            _busy || !preview.checkoutAvailable || _blocked(preview.service)
            ? null
            : () => _prepare(preview.service),
        child: Text(context.tr('Continue to secure checkout')),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: _busy ? null : _catalog,
        child: Text(context.tr('Back to movie offers')),
      ),
    ];
  }

  List<Widget> _reviewView(BuildContext context) {
    final review = _review!;
    return [
      NenePageIntro(
        title: context.tr('Review payment'),
        icon: Icons.receipt_long_outlined,
        description: context.tr('Test payment · No charge'),
      ),
      const SizedBox(height: 16),
      _Summary(service: review.service, rows: _checkoutRows),
      const SizedBox(height: 16),
      NeneSurface(
        tone: NeneSurfaceTone.subtle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const _IconBox(Icons.lock_outline_rounded),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr('Confirm with your authenticator'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              context.tr(
                'Your authenticator authorizes this exact service and amount. VNPay test-bank verification is a separate step.',
              ),
              style: TextStyle(color: NeneColors.muted, fontSize: 13.5),
            ),
            if (_expired) ...[
              const SizedBox(height: 16),
              _Note(
                icon: Icons.timer_off_outlined,
                warning: true,
                text: context.tr(
                  'This review expired. Return to services for a fresh review.',
                ),
              ),
            ] else if (!_attempted) ...[
              const SizedBox(height: 18),
              TextField(
                controller: _code,
                enabled: !_busy && !_hidden,
                keyboardType: TextInputType.number,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 10,
                  fontFeatures: neneTabularFigures,
                ),
                decoration: InputDecoration(
                  labelText: context.tr('Authenticator code'),
                  helperText: context.tr(
                    'Six digits from your authenticator app',
                  ),
                  counterText: '',
                ),
                onSubmitted: (_) {
                  if (!_busy) unawaited(_confirm());
                },
              ),
              SmartOtpButton(
                api: widget.api.security,
                enabled: !_busy && !_hidden,
                label: context.tr('Confirm with Smart OTP'),
                onCode: (code) {
                  if (!mounted) return;
                  _code.text = code;
                  unawaited(_confirm());
                },
              ),
            ],
          ],
        ),
      ),
      if (!_expired && !_attempted) ...[
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy || _hidden ? null : _confirm,
          style: FilledButton.styleFrom(
            backgroundColor: NeneColors.transaction,
          ),
          child: Text(context.tr('Confirm test payment')),
        ),
      ],
      if (!_attempted) ...[
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : _catalog,
          child: Text(context.tr('Back to services')),
        ),
      ],
    ];
  }

  List<Widget> _statusView(BuildContext context) {
    final status = _status!;
    final order = status.order;
    final canOpen =
        status.checkoutUrl != null &&
        order != null &&
        order.expiresAt.isAfter(DateTime.now());
    final reference = _requestId == null
        ? null
        : _Row.custom(
            context.tr('Payment reference'),
            SelectableText(
              _requestId!,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, color: NeneColors.ink),
            ),
          );
    return [
      _StatusHeader(
        state: status.state,
        title: context.tr(_label(status.state)),
        text: switch (status.state) {
          'paid' =>
            (order?.service.isMovie ?? widget.movies)
                ? context.tr('No real ticket or seat was issued.')
                : context.tr('No bill was paid or phone credit added.'),
          'failed' => context.tr(
            'Check the payment status before trying again.',
          ),
          'awaiting_payment' => context.tr(
            'After VNPay, return here and check status.',
          ),
          'rejected' => context.tr(
            'Checkout wasn’t approved. Check status before trying again.',
          ),
          _ => context.tr(
            'Check status before you try again. If you were signed out, check Recent payments after signing in.',
          ),
        },
      ),
      const SizedBox(height: 16),
      if (order != null)
        _Summary(service: order.service, rows: [..._checkoutRows, ?reference])
      else if (reference != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: reference,
          ),
        ),
      if (status.state == 'awaiting_payment') ...[
        const SizedBox(height: 16),
        if (canOpen)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: NeneColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _IconBox(
                      Icons.open_in_new_rounded,
                      background: Colors.white,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('Pay with VNPay'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.tr(
                              'Opens a new tab. Use VNPay test details, then return to check status.',
                            ),
                            style: TextStyle(
                              color: NeneColors.muted,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _open,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(context.tr('Open VNPay')),
                ),
              ],
            ),
          )
        else
          _Note(
            icon: Icons.link_off_rounded,
            warning: true,
            text: context.tr(
              'Checkout link unavailable. Check payment status before you try again.',
            ),
          ),
      ],
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: _busy || _requestId == null
            ? null
            : () => _check(_requestId!),
        icon: const Icon(Icons.refresh),
        label: Text(context.tr('Check payment status')),
      ),
      if (!{'unknown', 'checking'}.contains(status.state)) ...[
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : _catalog,
          child: Text(context.tr('Back to services')),
        ),
      ],
    ];
  }
}

String _label(String state) => switch (state) {
  'paid' => 'Test payment complete',
  'failed' => 'Test payment failed',
  'awaiting_payment' => 'Waiting for payment',
  'rejected' => 'Confirmation not accepted',
  _ => 'Payment status unknown',
};
String _money(String value) =>
    value.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

String _when(DateTime time) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year}, '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Checkout facts shared by every summary: VNPay sandbox, Nene untouched.
const _checkoutRows = [
  _Row('Checkout', 'VNPay test payment'),
  _Row('Nene account', 'No charge'),
];

final _tonalButton = OutlinedButton.styleFrom(
  minimumSize: const Size.fromHeight(48),
  backgroundColor: NeneColors.surfaceSubtle,
  foregroundColor: NeneColors.ink,
  disabledBackgroundColor: NeneColors.line,
  disabledForegroundColor: NeneColors.muted,
  side: BorderSide.none,
);

IconData _serviceIcon(PaymentServiceOffer service) => switch (service.id) {
  'electricity' => Icons.bolt_rounded,
  'water' => Icons.water_drop_outlined,
  'phone' => Icons.phone_iphone_rounded,
  'movie_evening_v1' => Icons.nightlight_outlined,
  _ => Icons.wb_sunny_outlined,
};

String _shortName(PaymentServiceOffer service) => switch (service.id) {
  'electricity' => 'Electricity',
  'water' => 'Water',
  'phone' => 'Phone top-up',
  _ => _serviceName(service),
};

// Service identifiers and the signed offer details remain unchanged.
String _serviceName(PaymentServiceOffer service) => switch (service.name) {
  'Demo electricity bill' => 'Electricity bill',
  'Demo water bill' => 'Water bill',
  'Demo phone top-up' => 'Phone top-up',
  'Demo movie ticket · matinee' => 'Matinee ticket',
  'Demo movie ticket · evening' => 'Evening ticket',
  _ => service.name,
};

String _serviceDescription(PaymentServiceOffer service) => switch (service.id) {
  'movie_matinee_v1' => 'A Pocket of Sunshine · Nene Cinema',
  'movie_evening_v1' => 'The Little Comet · Nene Cinema',
  'phone' => 'Test payment. No phone credit is added.',
  _ => 'Test payment. No bill is paid.',
};

/// Generic, truthful provider line: every biller and cinema is fictional.
String _providerLine(PaymentServiceOffer service) => switch (service.id) {
  'electricity' => 'Test electricity service',
  'water' => 'Test water service',
  'phone' => 'Test mobile service',
  'movie_matinee_v1' => 'Matinee · Nene Cinema',
  'movie_evening_v1' => 'Evening · Nene Cinema',
  _ => 'Fictional service',
};

String _amountLabel(PaymentServiceOffer service) => switch (service.id) {
  'phone' => 'Top-up amount',
  'electricity' || 'water' => 'Amount due',
  _ => 'Ticket price',
};

/// The evening ticket uses a dark surface with reversed icons.
(Color, Color) _serviceColors(PaymentServiceOffer service) =>
    service.id == 'movie_evening_v1'
    ? (NeneColors.brandDeep, Colors.white)
    : (NeneColors.surfaceSubtle, NeneColors.ink);

typedef _Tone = ({String chip, IconData icon, Color fg, Color bg});

_Tone _tone(BuildContext context, String state) {
  final danger = Theme.of(context).colorScheme.error;
  return switch (state) {
    'paid' => (
      chip: context.tr('Paid'),
      icon: Icons.check_circle_rounded,
      fg: NeneColors.positive,
      bg: NeneColors.successSurface,
    ),
    'failed' => (
      chip: context.tr('Failed'),
      icon: Icons.cancel_rounded,
      fg: danger,
      bg: NeneColors.errorSurface,
    ),
    'awaiting_payment' => (
      chip: context.tr('Pending'),
      icon: Icons.schedule_rounded,
      fg: NeneColors.warning,
      bg: NeneColors.warningSurface,
    ),
    'rejected' => (
      chip: context.tr('Not accepted'),
      icon: Icons.block_rounded,
      fg: danger,
      bg: NeneColors.errorSurface,
    ),
    'checking' => (
      chip: context.tr('Checking'),
      icon: Icons.sync_rounded,
      fg: NeneColors.muted,
      bg: NeneColors.line,
    ),
    _ => (
      chip: context.tr('Unknown'),
      icon: Icons.help_outline_rounded,
      fg: NeneColors.muted,
      bg: NeneColors.line,
    ),
  };
}

class _StateChip extends StatelessWidget {
  const _StateChip(this.state);
  final String state;

  @override
  Widget build(BuildContext context) {
    final tone = _tone(context, state);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        context.tr(tone.chip),
        style: TextStyle(
          color: tone.fg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _IconBox extends StatelessWidget {
  const _IconBox(
    this.icon, {
    this.size = 44,
    this.background = NeneColors.surfaceSubtle,
    this.color = NeneColors.ink,
  });
  final IconData icon;
  final double size;
  final Color background, color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(icon, color: color, size: size * .5),
  );
}

class _ServiceIcon extends StatelessWidget {
  const _ServiceIcon(this.service, {this.size = 44});
  final PaymentServiceOffer service;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (background, color) = _serviceColors(service);
    return _IconBox(
      _serviceIcon(service),
      size: size,
      background: background,
      color: color,
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.service,
    required this.selected,
    required this.onTap,
    required this.compact,
  });
  final PaymentServiceOffer service;
  final bool selected, compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? NeneColors.brandTint : NeneColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? NeneColors.brandDeep : NeneColors.line,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: compact
              ? const EdgeInsets.all(12)
              : const EdgeInsets.all(10),
          child: Flex(
            direction: compact ? Axis.horizontal : Axis.vertical,
            children: [
              _IconBox(
                _serviceIcon(service),
                background: selected
                    ? Colors.transparent
                    : NeneColors.surfaceSubtle,
                color: selected ? NeneColors.brandDeep : NeneColors.ink,
              ),
              if (compact) ...[
                const SizedBox(width: 12),
                Expanded(child: _label(context)),
              ] else ...[
                const SizedBox(height: 8),
                _label(context),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _label(BuildContext context) => Text(
    context.tr(_shortName(service)),
    textAlign: compact ? TextAlign.start : TextAlign.center,
    style: TextStyle(
      fontSize: 13,
      height: 1.2,
      fontWeight: FontWeight.w500,
      color: selected ? NeneColors.brandDeep : NeneColors.ink,
    ),
  );
}

/// One catalog card: a bill/top-up, or a movie offer with a ticket band.
class _OfferCard extends StatelessWidget {
  const _OfferCard({
    super.key,
    required this.service,
    required this.highlighted,
    required this.blocked,
    required this.action,
  });
  final PaymentServiceOffer service;
  final bool highlighted, blocked;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final movie = service.isMovie;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: highlighted || movie ? 1 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: highlighted ? NeneColors.ink : NeneColors.line,
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (movie) _TicketBand(service),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (movie)
                  Text(
                    context.tr(_serviceName(service)),
                    style: Theme.of(context).textTheme.titleMedium,
                  )
                else
                  _ServiceHeader(service),
                const SizedBox(height: 14),
                _PaymentAmount(service: service, featured: false),
                if (movie) ...[
                  const SizedBox(height: 12),
                  Text(
                    context.tr(_serviceDescription(service)),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (blocked) ...[
                  const SizedBox(height: 12),
                  _Note(
                    icon: Icons.info_outline_rounded,
                    warning: true,
                    text: context.tr(
                      'Check this payment under Recent payments.',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Header band that makes a movie offer read like a ticket.
class _TicketBand extends StatelessWidget {
  const _TicketBand(this.service);
  final PaymentServiceOffer service;

  @override
  Widget build(BuildContext context) {
    final (background, accent) = _serviceColors(service);
    final evening = service.id == 'movie_evening_v1';
    final text = evening ? Colors.white : NeneColors.ink;
    return Container(
      color: background,
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: evening
                  ? Colors.white.withValues(alpha: .14)
                  : Colors.white.withValues(alpha: .75),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(_serviceIcon(service), color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  evening
                      ? context.tr('Evening session')
                      : context.tr('Matinee session'),
                  style: TextStyle(
                    color: text,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('Nene Cinema · 1 test ticket'),
                  style: TextStyle(
                    color: evening
                        ? Colors.white.withValues(alpha: .8)
                        : NeneColors.muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.local_movies_outlined,
            size: 40,
            color: accent.withValues(alpha: .35),
          ),
        ],
      ),
    );
  }
}

class _ServiceHeader extends StatelessWidget {
  const _ServiceHeader(this.service);
  final PaymentServiceOffer service;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _ServiceIcon(service),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(_serviceName(service)),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              context.tr(_providerLine(service)),
              style: const TextStyle(color: NeneColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Review/status summary: service header, label/value rows, description.
class _Summary extends StatelessWidget {
  const _Summary({required this.service, required this.rows});
  final PaymentServiceOffer service;
  final List<_Row> rows;

  @override
  Widget build(BuildContext context) => NeneSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PaymentAmount(service: service),
        const SizedBox(height: 16),
        _ServiceHeader(service),
        const Padding(padding: EdgeInsets.only(top: 12), child: Divider()),
        ...rows,
        const SizedBox(height: 8),
        Text(
          context.tr(_serviceDescription(service)),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

class _PaymentAmount extends StatelessWidget {
  const _PaymentAmount({required this.service, this.featured = true});

  final PaymentServiceOffer service;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      context.tr(
        featured
            ? (service.isMovie ? 'Price' : 'Amount')
            : _amountLabel(service),
      ),
      style: Theme.of(context).textTheme.bodySmall,
    );
    final value = NeneAmount(
      '${_money(service.amountMinor)} VND',
      currency: 'VND',
      style: TextStyle(
        color: NeneColors.ink,
        fontSize: featured ? 31 : 21,
        fontWeight: FontWeight.w700,
        letterSpacing: featured ? -.6 : -.3,
        fontFeatures: neneTabularFigures,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: featured ? NeneColors.brandTint : NeneColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (featured ||
                constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(220)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [label, const SizedBox(height: 2), value],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: label),
                const SizedBox(width: 12),
                Flexible(child: value),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value) : child = null;
  const _Row.custom(this.label, Widget this.child) : value = null;
  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Text(
          context.tr(label),
          style: const TextStyle(color: NeneColors.muted),
        ),
        const SizedBox(width: 16),
        Expanded(
          child:
              child ??
              Text(
                context.tr(value!),
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  fontFeatures: neneTabularFigures,
                ),
              ),
        ),
      ],
    ),
  );
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({
    required this.state,
    required this.title,
    required this.text,
  });
  final String state, title, text;

  @override
  Widget build(BuildContext context) {
    final tone = _tone(context, state);
    return NeneSurface(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      tone: NeneSurfaceTone.subtle,
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: tone.bg, shape: BoxShape.circle),
            child: Icon(tone.icon, color: tone.fg, size: 34),
          ),
          const SizedBox(height: 14),
          _StateChip(state),
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: NeneColors.muted),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.order, required this.onTap});
  final PaymentOrder order;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          _ServiceIcon(order.service, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(_serviceName(order.service)),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StateChip(order.state),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _when(order.createdAt),
                        style: const TextStyle(
                          color: NeneColors.muted,
                          fontSize: 12.5,
                          fontFeatures: neneTabularFigures,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_money(order.service.amountMinor)} VND',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFeatures: neneTabularFigures,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.text,
  });
  final IconData icon;
  final String title, text;

  @override
  Widget build(BuildContext context) => NeneSurface(
    tone: NeneSurfaceTone.subtle,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _IconBox(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                text,
                style: const TextStyle(color: NeneColors.muted, fontSize: 13.5),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.text,
  });
  final IconData icon;
  final String title, text;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          _IconBox(icon, size: 48),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: NeneColors.muted, fontSize: 13),
          ),
        ],
      ),
    ),
  );
}

/// Small inline note with semantic warning emphasis.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.warning = false});
  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: warning ? NeneColors.warningSurface : NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: warning ? NeneColors.warning : NeneColors.ink,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
      ],
    ),
  );
}

class _Alert extends StatelessWidget {
  const _Alert(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final danger = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: NeneColors.errorSurface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, size: 20, color: danger),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
          ],
        ),
      ),
    );
  }
}
