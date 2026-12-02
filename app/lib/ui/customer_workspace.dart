import 'assistant_screen.dart';
import 'payments_screen.dart';
import '../data/payments_api.dart';
import '../assistant_controller.dart';
import '../data/assistant_api.dart';
import 'branch_map_screen.dart';
import '../data/branches_api.dart';
import 'savings_policy_screen.dart';
import 'confirmation_screen.dart';
import '../data/confirmation_api.dart';
import 'demo_account_screen.dart';
import 'account_history_screen.dart';
import '../data/account_history_api.dart';
import '../data/demo_accounts_api.dart';
import '../data/savings_policy_api.dart';
import 'security_screen.dart';
import '../data/security_api.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import '../customer_flow_controller.dart';
import '../data/banking_repository.dart';
import '../data/face_check.dart';
import '../data/identity_repository.dart';
import '../data/reference_photo_source.dart';
import '../data/user_profile.dart';
import '../l10n/nene_language.dart';
import '../session_controller.dart';
import 'language_dialog.dart';
import 'nene_brand.dart';
import 'nene_components.dart';
import 'identity_reference_screen.dart';
import 'sign_out_dialog.dart';

enum _Page {
  home,
  accounts,
  services,
  branches,
  assistant,
  assistantAccounts,
  contact,
  create,
  search,
  detail,
  editCustomer,
  identity,
  security,
  savingsPolicy,
  demoAccount,
  history,
  confirmation,
  payments,
  profile,
}

/// All protected pages live below the session branch, so signing out/expiring
/// disposes the entire workspace instead of leaving protected Navigator routes.
class CustomerWorkspace extends StatefulWidget {
  const CustomerWorkspace({
    super.key,
    required this.session,
    required this.repository,
    this.identity,
    this.photos,
    this.faceCheck,
    this.security,
    this.savingsPolicy,
    this.demoAccounts,
    this.history,
    this.branches,
    this.assistant,
    this.onLanguageChanged,
  });

  final SessionController session;
  final BankingRepository repository;
  final IdentityRepository? identity;
  final ReferencePhotoSource? photos;
  final FaceCheck? faceCheck;
  final SecurityApi? security;
  final SavingsPolicyApi? savingsPolicy;
  final DemoAccountsApi? demoAccounts;
  final AccountHistoryApi? history;
  final BranchesApi? branches;
  final AssistantApi? assistant;
  final ValueChanged<NeneLanguage>? onLanguageChanged;

  @override
  State<CustomerWorkspace> createState() => _CustomerWorkspaceState();
}

class _CustomerWorkspaceState extends State<CustomerWorkspace> {
  late final CustomerFlowController _flow;
  _Page _page = _Page.home;
  String? _customerId;
  String? _notice;
  BankAccount? _historyAccount;
  BankAccount? _confirmationAccount;
  bool _sendDemoMoney = false;
  bool _interbank = false;
  CashOperation? _cashOperation;
  AssistantController? _assistant;
  AssistantAction? _assistantAction;
  bool _assistantDestination = false;
  String? _paymentService;
  bool _moviePayments = false;
  bool _hideBalance = false;
  _Page _tabOrigin = _Page.home;
  String? _focusedAccountId;

  @override
  void initState() {
    super.initState();
    _flow = CustomerFlowController(
      session: widget.session,
      repository: widget.repository,
    );
    if (widget.session.profile!.role == AppRole.customer) {
      if (widget.assistant != null) {
        _assistant = AssistantController(
          session: widget.session,
          api: widget.assistant!,
        );
      }
      unawaited(_flow.loadAccounts());
    }
  }

  @override
  void dispose() {
    _assistant?.dispose();
    _flow.dispose();
    super.dispose();
  }

  // Customer tabs plus the officer-only Customers and Rates tabs.
  static const _tabPages = {
    _Page.home,
    _Page.accounts,
    _Page.services,
    _Page.assistant,
    _Page.profile,
    _Page.search,
    _Page.savingsPolicy,
  };

  void _go(_Page page, {String? notice}) {
    FocusScope.of(context).unfocus();
    setState(() {
      // Sub-pages return to the tab they were opened from.
      if (_tabPages.contains(page)) _tabOrigin = page;
      _page = page;
      _notice = notice;
    });
    if (page == _Page.search && _flow.customers == null && !_flow.searching) {
      unawaited(_flow.search(_flow.searchQuery));
    }
  }

  void _openCustomer(String id) {
    _customerId = id;
    _go(_Page.detail);
    unawaited(_flow.loadCustomer(id));
  }

  void _back() {
    if (_page == _Page.confirmation) unawaited(_flow.loadAccounts());
    if (_page == _Page.assistantAccounts ||
        (_assistantDestination &&
            (_page == _Page.history ||
                _page == _Page.confirmation ||
                _page == _Page.payments))) {
      _assistantDestination = false;
      _go(_Page.assistant);
      return;
    }
    if (_page == _Page.demoAccount) {
      _openCustomer(_customerId!);
      return;
    }
    if (_page == _Page.editCustomer ||
        (_page == _Page.identity &&
            widget.session.profile?.role == AppRole.officer)) {
      _go(_Page.detail);
    } else if (_page == _Page.detail) {
      _go(_Page.search);
    } else {
      // A tab page goes Home; a sub-page returns to its originating tab.
      _go(_tabPages.contains(_page) ? _Page.home : _tabOrigin);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _flow,
    builder: (context, _) {
      final profile = widget.session.profile;
      if (profile == null) return const SizedBox.shrink();
      final busy =
          _flow.creating || _flow.savingContact || _flow.savingCustomer;
      final canBack =
          _page != _Page.home &&
          !busy &&
          !(_page == _Page.create && _flow.hasCreationAttempt);
      final customer = profile.role == AppRole.customer;
      final tabs = customer
          ? [
              _Page.home,
              _Page.accounts,
              if (widget.security != null || widget.branches != null)
                _Page.services,
              if (_assistant != null) _Page.assistant,
              _Page.profile,
            ]
          : [
              _Page.home,
              _Page.search,
              if (widget.savingsPolicy != null) _Page.savingsPolicy,
              _Page.profile,
            ];
      final tabIndex = tabs.indexOf(_page);
      return PopScope(
        canPop: _page == _Page.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && canBack) _back();
        },
        child: Scaffold(
          bottomNavigationBar: tabIndex < 0
              ? null
              : DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x0C000000),
                        offset: Offset(0, -5),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Divider(),
                      Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: nenePageWidth,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NavigationBar(
                                height:
                                    (NavigationBarTheme.of(context).height ??
                                        64.0) +
                                    (MediaQuery.textScalerOf(
                                              context,
                                            ).scale(22) -
                                            22)
                                        .clamp(0.0, 40.0),
                                selectedIndex: tabIndex,
                                onDestinationSelected: (index) {
                                  final destination = tabs[index];
                                  if (destination == _Page.accounts) {
                                    _openAccounts();
                                  } else {
                                    _go(destination);
                                  }
                                },
                                destinations: [
                                  for (final tab in tabs)
                                    switch (tab) {
                                      _Page.assistant => NavigationDestination(
                                        icon: Icon(Icons.chat_bubble_outline),
                                        selectedIcon: Icon(Icons.chat_bubble),
                                        label: context.tr('Assistant'),
                                      ),
                                      _Page.accounts => NavigationDestination(
                                        icon: Icon(
                                          Icons.account_balance_wallet_outlined,
                                        ),
                                        selectedIcon: Icon(
                                          Icons.account_balance_wallet,
                                        ),
                                        label: context.tr('Accounts'),
                                      ),
                                      _Page.services => NavigationDestination(
                                        icon: Icon(Icons.grid_view_outlined),
                                        selectedIcon: Icon(
                                          Icons.grid_view_rounded,
                                        ),
                                        label: context.tr('Services'),
                                      ),
                                      _Page.search => NavigationDestination(
                                        icon: Icon(Icons.people_outline),
                                        selectedIcon: Icon(Icons.people),
                                        label: context.tr('Customers'),
                                      ),
                                      _Page.savingsPolicy =>
                                        NavigationDestination(
                                          icon: Icon(Icons.percent_rounded),
                                          label: context.tr('Rates'),
                                        ),
                                      _Page.profile => NavigationDestination(
                                        icon: Icon(Icons.person_outline),
                                        selectedIcon: Icon(Icons.person),
                                        label: context.tr('Profile'),
                                      ),
                                      _ => NavigationDestination(
                                        icon: Icon(Icons.home_outlined),
                                        selectedIcon: Icon(Icons.home),
                                        label: context.tr('Home'),
                                      ),
                                    },
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          body: _WorkspaceBody(
            page: _page,
            header: AppBar(
              automaticallyImplyLeading: false,
              primary: false,
              centerTitle: tabIndex < 0,
              leading: canBack && tabIndex < 0
                  ? IconButton(
                      tooltip: context.tr('Back'),
                      onPressed: _back,
                      icon: const Icon(Icons.arrow_back),
                    )
                  : null,
              title: NeneLogo(
                size: tabIndex < 0 ? 22 : 25,
                wordmark: tabIndex >= 0,
              ),
              actions: [
                if (customer &&
                    (_page == _Page.home || _page == _Page.accounts))
                  IconButton(
                    tooltip: context.tr('Refresh accounts'),
                    onPressed: _flow.loadingAccounts
                        ? null
                        : _flow.loadAccounts,
                    icon: const Icon(Icons.refresh_rounded, size: 22),
                  ),
              ],
            ),
            child: switch (_page) {
              _Page.home =>
                customer ? _customerHome(profile) : _officerHome(profile),
              _Page.accounts => _accountsPage(),
              _Page.services => _servicesPage(),
              _Page.profile => _profilePage(profile),
              _Page.assistant => AssistantScreen(
                controller: _assistant!,
                onAction: _openAssistantAction,
              ),
              _Page.assistantAccounts => _assistantAccounts(),
              _Page.payments =>
                widget.security == null
                    ? WorkspaceContent(
                        children: [
                          Text(
                            context.tr(
                              'This feature isn’t available right now.',
                            ),
                          ),
                        ],
                      )
                    : PaymentsScreen(
                        api: PaymentsApi(widget.security!),
                        initialService: _paymentService,
                        movies: _moviePayments,
                      ),
              _Page.branches => BranchMapScreen(
                session: widget.session,
                api: widget.branches!,
              ),
              _Page.contact => ContactForm(
                key: const ValueKey('own-contact'),
                profile: profile,
                flow: _flow,
                onSaved: () => _go(
                  _Page.profile,
                  notice: context.tr('Contact details saved.'),
                ),
              ),
              _Page.create => CreateCustomerForm(
                flow: _flow,
                onCreated: (customer) {
                  _customerId = customer.id;
                  _go(
                    _Page.detail,
                    notice: context.tr(
                      'Customer created. Share their sign-in details privately.',
                    ),
                  );
                },
              ),
              _Page.search => _SearchCustomers(
                flow: _flow,
                onOpen: _openCustomer,
              ),
              _Page.detail => _detail(),
              _Page.confirmation => ConfirmationScreen(
                key: ValueKey(_confirmationAccount!.id),
                api: ConfirmationApi(
                  widget.security!,
                  sendMoney: _sendDemoMoney,
                  cashOperation: _cashOperation,
                  interbank: _interbank,
                ),
                account: _confirmationAccount!,
                photos: widget.photos,
              ),
              _Page.history => AccountHistoryScreen(
                key: ValueKey(_historyAccount!.id),
                session: widget.session,
                api: widget.history!,
                account: _historyAccount!,
              ),
              _Page.demoAccount => DemoAccountScreen(
                session: widget.session,
                api: widget.demoAccounts!,
                customerId: _customerId!,
                customerName: _flow.selectedCustomer!.displayName,
                onDone: () => _openCustomer(_customerId!),
              ),
              _Page.savingsPolicy => SavingsPolicyScreen(
                session: widget.session,
                api: widget.savingsPolicy!,
              ),
              _Page.security => SecurityScreen(api: widget.security!),
              _Page.identity => IdentityReferenceScreen(
                key: ValueKey(_customerId ?? profile.id),
                session: widget.session,
                repository: widget.identity!,
                photos: widget.photos ?? DeviceReferencePhotoSource(),
                faceCheck: widget.faceCheck ?? createDeviceFaceCheck(),
                customerId: profile.role == AppRole.officer
                    ? _customerId
                    : null,
              ),
              _Page.editCustomer => _OfficerEditForm(
                key: ValueKey(_flow.selectedCustomer!.id),
                customer: _flow.selectedCustomer!,
                flow: _flow,
                onSaved: () => _go(
                  _Page.detail,
                  notice: context.tr('Requested changes saved.'),
                ),
              ),
            },
          ),
        ),
      );
    },
  );

  /// The customer's main everyday account: the first active VND checking one.
  BankAccount? get _primaryAccount {
    for (final account in _flow.accounts ?? const <BankAccount>[]) {
      if (account.type == 'checking' &&
          account.currency == 'VND' &&
          account.status == 'active') {
        return account;
      }
    }
    return null;
  }

  bool _canMoveMoney(BankAccount account) =>
      widget.security != null &&
      account.currency == 'VND' &&
      account.status == 'active';

  void _openConfirmation(
    BankAccount account, {
    bool interbank = false,
    CashOperation? cash,
  }) {
    _confirmationAccount = account;
    _sendDemoMoney = true;
    _interbank = interbank;
    _cashOperation = cash;
    _go(_Page.confirmation);
  }

  void _openHistory(BankAccount account) {
    _historyAccount = account;
    _go(_Page.history);
  }

  void _openAccounts({BankAccount? account}) {
    _focusedAccountId = account?.id;
    _go(_Page.accounts);
  }

  void _openPayments({String? service, bool movies = false}) {
    _paymentService = service;
    _moviePayments = movies;
    _assistantDestination = false;
    _go(_Page.payments);
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return context.tr('Good morning');
    if (hour < 18) return context.tr('Good afternoon');
    return context.tr('Good evening');
  }

  Widget _header(
    UserProfile profile, {
    String? subtitle,
    bool compact = false,
  }) {
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subtitle != null) ...[
                Text(
                  subtitle,
                  style: text.bodySmall?.copyWith(color: NeneColors.muted),
                ),
                const SizedBox(height: 5),
              ],
              Semantics(
                header: true,
                child: Text(
                  profile.displayName,
                  style: compact
                      ? text.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        )
                      : text.headlineMedium,
                ),
              ),
            ],
          ),
        ),
        if (!compact || MediaQuery.textScalerOf(context).scale(14) <= 21) ...[
          const SizedBox(width: 16),
          NeneAvatar(profile.displayName, size: compact ? 38 : 42),
        ],
      ],
    );
  }

  bool get _hasAccounts =>
      _flow.accountsError == null && (_flow.accounts?.isNotEmpty ?? false);

  Widget? _accountReadState() {
    if (_flow.accountsError case final error?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Message(error, error: true),
          TextButton(
            onPressed: _flow.loadAccounts,
            child: Text(context.tr('Retry accounts')),
          ),
        ],
      );
    }
    if (_flow.loadingAccounts && _flow.accounts == null) {
      return _Loading(context.tr('Loading your accounts'));
    }
    if (_flow.accounts?.isEmpty == true) {
      return _Message(
        context.tr('No accounts yet. Contact your bank officer.'),
      );
    }
    return null;
  }

  Widget _customerHome(UserProfile profile) {
    final primary = _hasAccounts ? _primaryAccount : null;
    final otherAccounts = _hasAccounts
        ? _flow.accounts!.where((account) => account.id != primary?.id).take(3)
        : const <BankAccount>[];
    final actions = <Widget>[
      if (primary != null && _canMoveMoney(primary))
        _HomeShortcut(
          emphasized: true,
          onPressed: () => _openConfirmation(primary),
          icon: Icons.north_east_rounded,
          label: context.tr('Transfer'),
        ),
      if (primary != null && widget.history != null)
        _HomeShortcut(
          onPressed: () => _openHistory(primary),
          icon: Icons.history_rounded,
          label: context.tr('History'),
        ),
      if (_hasAccounts && widget.security != null)
        _HomeShortcut(
          onPressed: _openPayments,
          icon: Icons.receipt_long_outlined,
          label: context.tr('Bills'),
        ),
    ];
    return _WorkspaceOverview(
      key: const ValueKey(_Page.home),
      heading: _header(profile, subtitle: _greeting, compact: true),
      highlight: primary == null
          ? null
          : BalanceCard(
              account: primary,
              hidden: _hideBalance,
              onToggleHidden: () =>
                  setState(() => _hideBalance = !_hideBalance),
            ),
      children: [
        if (_notice != null) ...[
          _Message(_notice!),
          const SizedBox(height: 16),
        ],
        ?_accountReadState(),
        if (actions.isNotEmpty) ...[
          _OverviewShortcuts(actions),
          const SizedBox(height: 24),
        ],
        if (_hasAccounts) ...[
          SectionTitle(
            context.tr('Your accounts'),
            trailing: otherAccounts.isEmpty
                ? null
                : TextButton(
                    onPressed: _openAccounts,
                    child: Text(context.tr('View accounts')),
                  ),
          ),
          _actionGroup([
            if (primary != null) _checkingOverviewTile(primary),
            for (final account in otherAccounts) _accountOverviewTile(account),
          ]),
        ],
        const SizedBox(height: 22),
        Text(
          context.tr('Test funds only'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _checkingOverviewTile(BankAccount account) {
    final text = Theme.of(context).textTheme;
    return ListTile(
      leading: _IconBadge(_accountIcon(account.type)),
      title: Text(context.tr(account.typeLabel), style: text.titleMedium),
      subtitle: Text(
        account.accountNumber,
        style: text.bodySmall?.copyWith(fontFeatures: neneTabularFigures),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr('Copy account number'),
            onPressed: () {
              unawaited(
                Clipboard.setData(ClipboardData(text: account.accountNumber)),
              );
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(context.tr('Account number copied'))),
              );
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
          ),
          const Icon(Icons.chevron_right, size: 18),
        ],
      ),
      onTap: () => _openAccounts(account: account),
    );
  }

  Widget _accountOverviewTile(BankAccount account) {
    final mortgage = account.type == 'mortgage';
    final due = account.monthlyDueMinor;
    final amount = mortgage
        ? (due == null ? null : account.amountLabel(due))
        : account.balanceLabel;

    return ListTile(
      leading: _IconBadge(_accountIcon(account.type)),
      title: Text(
        context.tr(account.typeLabel),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Wrap(
        spacing: 10,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            mortgage ? context.tr('Monthly repayment') : context.tr('Balance'),
          ),
          if (_hideBalance)
            Semantics(
              label: context.tr('Balance hidden'),
              child: const Text('••••••'),
            )
          else if (amount != null)
            NeneAmount(
              amount,
              currency: account.currency,
              style: const TextStyle(
                color: NeneColors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                fontFeatures: neneTabularFigures,
              ),
            ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right, size: 19),
      onTap: () => _openAccounts(account: account),
      subtitleTextStyle: Theme.of(context).textTheme.bodySmall,
    );
  }

  Widget _accountsPage() {
    final checking = _primaryAccount;
    final accounts = _hasAccounts ? _flow.accounts! : const <BankAccount>[];
    final selected =
        accounts
            .where((account) => account.id == _focusedAccountId)
            .firstOrNull ??
        (_hasAccounts ? checking : null) ??
        accounts.firstOrNull;
    final accountLabelCounts = <String, int>{};
    for (final account in accounts) {
      accountLabelCounts.update(
        account.typeLabel,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    return _WorkspaceOverview(
      key: const ValueKey(_Page.accounts),
      heading: _overviewTitle('Your accounts'),
      highlight: accounts.length < 2
          ? null
          : NeneSurface(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final account in accounts)
                    ChoiceChip(
                      label: Text(
                        [
                          context.tr(switch (account.type) {
                            'checking' => 'Everyday',
                            'saving' => 'Savings',
                            'mortgage' => 'Mortgage',
                            _ => account.typeLabel,
                          }),
                          if (accountLabelCounts[account.typeLabel]! > 1)
                            account.accountNumber,
                        ].join(' · '),
                      ),
                      selected: account.id == selected?.id,
                      selectedColor: NeneColors.ink,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: account.id == selected?.id
                            ? Colors.white
                            : NeneColors.ink,
                      ),
                      showCheckmark: false,
                      side: BorderSide(
                        color: account.id == selected?.id
                            ? NeneColors.ink
                            : NeneColors.border,
                      ),
                      onSelected: (_) =>
                          setState(() => _focusedAccountId = account.id),
                    ),
                ],
              ),
            ),
      children: [
        ?_accountReadState(),
        if (selected != null)
          AccountCard(
            selected,
            actions: [
              if (widget.history != null)
                TextButton.icon(
                  onPressed: () => _openHistory(selected),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text(context.tr('History')),
                ),
              if (_canMoveMoney(selected) &&
                  (selected.type == 'saving' ||
                      selected.id == checking?.id)) ...[
                TextButton.icon(
                  onPressed: () =>
                      _openConfirmation(selected, cash: CashOperation.deposit),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.tr('Deposit')),
                ),
                TextButton.icon(
                  onPressed: () => _openConfirmation(
                    selected,
                    cash: CashOperation.withdrawal,
                  ),
                  icon: const Icon(Icons.remove_rounded, size: 18),
                  label: Text(context.tr('Withdraw')),
                ),
              ],
            ],
          ),
      ],
    );
  }

  Widget _servicesPage() {
    final primary = _hasAccounts ? _primaryAccount : null;
    final canMove = primary != null && _canMoveMoney(primary);
    return WorkspaceContent(
      key: const ValueKey(_Page.services),
      children: [
        _overviewTitle('Services'),
        const SizedBox(height: 16),
        if (widget.security != null) ...[
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: NeneColors.brandDeep,
              foregroundColor: Colors.white,
              elevation: 2,
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
            ),
            onPressed: canMove ? () => _openConfirmation(primary) : null,
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 28,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: canMove ? Colors.white24 : Colors.transparent,
                    ),
                    child: Icon(
                      Icons.north_east_rounded,
                      size: 16,
                      color: canMove ? Colors.white : NeneColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(context.tr('Transfer'))),
                if (canMove) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, size: 17),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          _actionGroup([
            _serviceRow(
              Icons.account_balance_outlined,
              'Other bank',
              canMove
                  ? () => _openConfirmation(primary, interbank: true)
                  : null,
            ),
          ]),
          const SizedBox(height: 18),
          SectionTitle(context.tr('Cash')),
          _actionGroup([
            _serviceRow(
              Icons.south_west_rounded,
              'Deposit',
              canMove
                  ? () =>
                        _openConfirmation(primary, cash: CashOperation.deposit)
                  : null,
            ),
            _serviceRow(
              Icons.payments_outlined,
              'Withdraw',
              canMove
                  ? () => _openConfirmation(
                      primary,
                      cash: CashOperation.withdrawal,
                    )
                  : null,
            ),
          ]),
          const SizedBox(height: 18),
          SectionTitle(context.tr('Payments')),
          _actionGroup([
            _serviceRow(
              Icons.receipt_long_outlined,
              'Bills',
              _hasAccounts ? () => _openPayments() : null,
            ),
            _serviceRow(
              Icons.phone_iphone_rounded,
              'Top-up',
              _hasAccounts ? () => _openPayments(service: 'phone') : null,
            ),
            _serviceRow(
              Icons.local_movies_outlined,
              'Movies',
              _hasAccounts ? () => _openPayments(movies: true) : null,
            ),
          ]),
        ],
        if (widget.branches != null) ...[
          if (widget.security != null) const SizedBox(height: 16),
          _actionGroup([
            _serviceRow(
              Icons.location_on_outlined,
              'Offices',
              () => _go(_Page.branches),
            ),
          ]),
        ],
      ],
    );
  }

  Widget _serviceRow(IconData icon, String title, VoidCallback? onTap) =>
      _overviewRow(icon, title, onTap: onTap, enabled: onTap != null);

  Widget _overviewRow(
    IconData icon,
    String title, {
    Widget? subtitle,
    VoidCallback? onTap,
    bool enabled = true,
  }) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    minTileHeight: 48,
    iconColor: NeneColors.muted,
    leading: Icon(icon, size: 20),
    title: Text(
      context.tr(title),
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: enabled ? NeneColors.ink : NeneColors.muted,
      ),
    ),
    subtitle: subtitle,
    trailing: onTap == null ? null : const Icon(Icons.chevron_right, size: 17),
    enabled: enabled,
    onTap: onTap,
  );

  Widget _overviewTitle(String title) => Semantics(
    header: true,
    child: Text(
      context.tr(title),
      style: Theme.of(context).textTheme.headlineMedium,
    ),
  );

  Widget _actionGroup(List<Widget> actions) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, action) in actions.indexed) ...[
          if (index > 0) const Divider(indent: 66, endIndent: 12),
          action,
        ],
      ],
    ),
  );

  Widget _officerHome(UserProfile profile) => _WorkspaceOverview(
    key: const ValueKey(_Page.home),
    heading: _header(profile, subtitle: context.tr('Officer workspace')),
    highlight: Card(
      color: NeneColors.brandDeep,
      elevation: 4,
      shadowColor: const Color(0x44154B53),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 18,
        leading: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const SizedBox.square(
              dimension: 44,
              child: Icon(
                Icons.manage_search_rounded,
                color: NeneColors.brandTint,
              ),
            ),
          ),
        ),
        title: Text(
          context.tr('Find a customer'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          context.tr('Search by name or sign-in email.'),
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: NeneColors.brandTint),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: NeneColors.brandTint,
        ),
        onTap: () => _go(_Page.search),
      ),
    ),
    children: [
      if (_notice != null) ...[_Message(_notice!), const SizedBox(height: 16)],
      SectionTitle(context.tr('Customer tasks')),
      _actionGroup([
        ActionTile(
          icon: Icons.person_add_alt_1_outlined,
          title: context.tr('Create customer'),
          body: context.tr('Open a profile and a checking account.'),
          onTap: () => _go(_Page.create),
        ),
      ]),
      if (widget.savingsPolicy != null) ...[
        const SizedBox(height: 20),
        SectionTitle(context.tr('Bank policy')),
        _actionGroup([
          ActionTile(
            icon: Icons.percent_rounded,
            title: context.tr('Manage savings rate'),
            body: context.tr('Set the annual rate used in estimates.'),
            onTap: () => _go(_Page.savingsPolicy),
          ),
        ]),
      ],
    ],
  );

  Widget _profilePage(UserProfile profile) => WorkspaceContent(
    key: const ValueKey(_Page.profile),
    children: [
      _overviewTitle('Your profile'),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (MediaQuery.textScalerOf(context).scale(14) <= 21) ...[
                NeneAvatar(profile.displayName),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      profile.email ?? context.tr('Not provided'),
                      style: _profileDetailStyle,
                    ),
                    if (profile.role == AppRole.officer) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.tr('Bank officer'),
                        style: _profileDetailStyle,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      if (_notice != null) ...[const SizedBox(height: 18), _Message(_notice!)],
      if (profile.role == AppRole.customer) ...[
        const SizedBox(height: 18),
        SectionTitle(context.tr('Contact information')),
        _actionGroup([
          _overviewRow(
            Icons.call_outlined,
            'Phone',
            subtitle: SelectableText(
              profile.phone ?? context.tr('Not provided'),
              style: _profileDetailStyle,
            ),
          ),
          _overviewRow(
            Icons.location_on_outlined,
            'Address',
            subtitle: SelectableText(
              profile.address ?? context.tr('Not provided'),
              style: _profileDetailStyle,
            ),
          ),
        ]),
      ],
      if (profile.role == AppRole.customer ||
          widget.onLanguageChanged != null) ...[
        const SizedBox(height: 18),
        SectionTitle(context.tr('Settings')),
        _profileSettings(customer: profile.role == AppRole.customer),
      ],
      const SizedBox(height: 18),
      OutlinedButton.icon(
        onPressed: () => confirmSignOut(context, widget.session.signOut),
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
        ),
        icon: const Icon(Icons.logout, size: 20),
        label: Text(context.tr('Sign out of Nene')),
      ),
    ],
  );

  TextStyle? get _profileDetailStyle =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(color: NeneColors.muted);

  Widget _profileSettings({required bool customer}) => _actionGroup([
    if (customer)
      _overviewRow(
        Icons.edit_outlined,
        'Edit contact details',
        onTap: () {
          _flow.clearContactError();
          _go(_Page.contact);
        },
      ),
    if (customer && widget.security != null)
      _overviewRow(
        Icons.verified_user_outlined,
        'Transaction security',
        onTap: () => _go(_Page.security),
      ),
    if (customer && widget.identity != null)
      _overviewRow(
        Icons.portrait_outlined,
        'Identity reference',
        onTap: () => _go(_Page.identity),
      ),
    if (widget.onLanguageChanged case final change?)
      _overviewRow(
        Icons.language_outlined,
        'Language',
        subtitle: Text(
          NeneLanguage.of(context).label,
          style: _profileDetailStyle,
        ),
        onTap: () => chooseNeneLanguage(context, change),
      ),
  ]);

  void _openAssistantAction(AssistantAction action) {
    if (action.activity == AssistantActivity.bills ||
        action.activity == AssistantActivity.phone ||
        action.activity == AssistantActivity.movieTickets) {
      _assistantDestination = true;
      _moviePayments = action.activity == AssistantActivity.movieTickets;
      _paymentService = switch (action.activity) {
        AssistantActivity.phone => 'phone',
        AssistantActivity.bills => 'electricity',
        _ => null,
      };
      _go(_Page.payments);
      return;
    }
    _assistantAction = action;
    _go(_Page.assistantAccounts);
    if (action.activity != AssistantActivity.history || !_hasAccounts) {
      unawaited(_flow.loadAccounts());
    }
  }

  Widget _assistantHistory(AssistantAction action) {
    final api = widget.history;
    final account =
        _primaryAccount ??
        _flow.accounts?.where((item) => item.status == 'active').firstOrNull;
    if (api != null && account != null && _hasAccounts) {
      return AccountHistoryScreen(
        key: ValueKey(account.id),
        session: widget.session,
        api: api,
        account: account,
        initialMonth: action.month,
      );
    }
    return WorkspaceContent(
      children: [
        NenePageIntro(title: context.tr('Transaction history')),
        if (api == null)
          _Message(context.tr('This feature isn’t available right now.'))
        else if (_flow.loadingAccounts || _flow.accountsError != null)
          ?_accountReadState()
        else
          _EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            title: context.tr('No accounts available'),
            body: context.tr('Return to the assistant and try another task.'),
          ),
      ],
    );
  }

  Widget _assistantAccounts() {
    final action = _assistantAction!;
    if (action.activity == AssistantActivity.history) {
      return _assistantHistory(action);
    }
    final available = widget.security != null;
    final accounts = (_flow.accounts ?? <BankAccount>[])
        .where(
          (a) =>
              a.status == 'active' &&
              a.currency == 'VND' &&
              ([
                    AssistantActivity.transfer,
                    AssistantActivity.interbankTransfer,
                  ].contains(action.activity)
                  ? a.type == 'checking'
                  : ['checking', 'saving'].contains(a.type)),
        )
        .toList();
    return WorkspaceContent(
      children: [
        NenePageIntro(
          title: context.tr('Choose your account'),
          description: context.tr(
            'Choose an account to continue. You’ll review the details first.',
          ),
        ),
        if (!available)
          _Message(context.tr('This feature isn’t available right now.')),
        if (available && _flow.loadingAccounts)
          _Loading(context.tr('Loading your accounts')),
        if (available && _flow.accountsError != null) ...[
          _Message(_flow.accountsError!, error: true),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _flow.loadingAccounts ? null : _flow.loadAccounts,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(context.tr('Retry accounts')),
          ),
        ],
        if (available &&
            !_flow.loadingAccounts &&
            _flow.accountsError == null) ...[
          if (accounts.isEmpty)
            _EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: context.tr('No accounts available'),
              body: context.tr('Return to the assistant and try another task.'),
            ),
          for (final account in accounts) ...[
            _TapCard(
              leading: _IconBadge(_accountIcon(account.type)),
              // Width goes to the label so "Type · number" stays on one line.
              chevron: false,
              onTap: () {
                _assistantDestination = true;
                _confirmationAccount = account;
                _sendDemoMoney = true;
                _interbank =
                    action.activity == AssistantActivity.interbankTransfer;
                _cashOperation = switch (action.activity) {
                  AssistantActivity.deposit => CashOperation.deposit,
                  AssistantActivity.withdrawal => CashOperation.withdrawal,
                  _ => null,
                };
                _go(_Page.confirmation);
              },
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: context.tr(account.typeLabel),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                        text: ' · ${account.accountNumber}',
                        style: const TextStyle(
                          color: NeneColors.muted,
                          fontSize: 13.5,
                          fontFeatures: neneTabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }

  Widget _detail() {
    final customer = _flow.selectedCustomer;
    return WorkspaceContent(
      children: [
        NenePageIntro(title: context.tr('Customer details')),
        if (_notice != null) ...[
          _Message(_notice!),
          const SizedBox(height: 16),
        ],
        if (_flow.loadingCustomer) _Loading(context.tr('Loading customer')),
        if (_flow.customerError != null) ...[
          _Message(_flow.customerError!, error: true),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _flow.loadCustomer(_customerId!),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(context.tr('Retry customer')),
          ),
        ],
        if (customer != null) ...[
          NeneSurface(
            tone: NeneSurfaceTone.subtle,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    NeneAvatar(customer.displayName, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customer.displayName,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            customer.email ?? context.tr('Not provided'),
                            style: const TextStyle(color: NeneColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(),
                ),
                _Info(
                  context.tr('Phone'),
                  customer.phone ?? context.tr('Not provided'),
                ),
                _Info(
                  context.tr('Address'),
                  customer.address ?? context.tr('Not provided'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Message(
            context.tr('Transfers are locked until the customer is set up.'),
          ),
          const SizedBox(height: 24),
          SectionTitle(context.tr('Accounts')),
          if (customer.accounts.isEmpty)
            _EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: context.tr('No linked accounts.'),
              body: context.tr(
                'Accounts opened for this customer appear here.',
              ),
            )
          else
            for (final account in customer.accounts) ...[
              AccountCard(account),
              const SizedBox(height: 12),
            ],
          const SizedBox(height: 12),
          SectionTitle(context.tr('Officer actions')),
          _actionGroup([
            ActionTile(
              icon: Icons.edit_note_rounded,
              title: context.tr('Make a requested change'),
              body: context.tr('Edit the customer’s name, phone or address.'),
              emphasized: true,
              onTap: () {
                _flow.clearCustomerSaveError();
                _go(_Page.editCustomer);
              },
            ),
            if (widget.identity != null)
              ActionTile(
                icon: Icons.portrait_outlined,
                title: context.tr('Review reference photo'),
                body: context.tr('Capture or review the customer’s photo.'),
                onTap: () => _go(_Page.identity),
              ),
            if (widget.demoAccounts != null)
              ActionTile(
                icon: Icons.add_card_outlined,
                title: context.tr('Add test account'),
                body: context.tr(
                  'Open a savings or mortgage account for testing.',
                ),
                onTap: () => _go(_Page.demoAccount),
              ),
          ]),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => _go(_Page.search),
            icon: const Icon(Icons.manage_search_rounded),
            label: Text(context.tr('Find another customer')),
          ),
        ],
      ],
    );
  }
}

class ContactForm extends StatefulWidget {
  const ContactForm({
    super.key,
    required this.profile,
    required this.flow,
    required this.onSaved,
  });
  final UserProfile profile;
  final CustomerFlowController flow;
  final VoidCallback onSaved;

  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: widget.profile.phone);
  late final _address = TextEditingController(text: widget.profile.address);

  Future<void> _save() async {
    if (!_form.currentState!.validate() || widget.flow.savingContact) return;
    FocusScope.of(context).unfocus();
    final saved = await widget.flow.saveContact(
      _nullable(_phone.text),
      _nullable(_address.text),
    );
    if (mounted && saved) widget.onSaved();
  }

  @override
  void dispose() {
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspaceContent(
    children: [
      NenePageIntro(
        title: context.tr('Edit contact details'),
        description: context.tr('Leave a field blank to remove it.'),
      ),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FormCard(
              children: [
                _ContactFields(
                  phone: _phone,
                  address: _address,
                  enabled: !widget.flow.savingContact,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Note(
              Icons.support_agent_outlined,
              context.tr('Ask your bank officer to fix your name or email.'),
            ),
            if (widget.flow.contactError != null) ...[
              const SizedBox(height: 16),
              _Message(widget.flow.contactError!, error: true),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: widget.flow.savingContact ? null : _save,
              child: Text(
                widget.flow.savingContact
                    ? context.tr('Saving…')
                    : context.tr('Save contact details'),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class CreateCustomerForm extends StatefulWidget {
  const CreateCustomerForm({
    super.key,
    required this.flow,
    required this.onCreated,
  });
  final CustomerFlowController flow;
  final ValueChanged<CustomerDetail> onCreated;

  @override
  State<CreateCustomerForm> createState() => _CreateCustomerFormState();
}

class _CreateCustomerFormState extends State<CreateCustomerForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _password = TextEditingController();
  CustomerDraft? _review;
  bool _hidePassword = true;

  void _prepareReview() {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _review = CustomerDraft(
        email: _email.text.trim().toLowerCase(),
        displayName: _name.text.trim(),
        phone: _nullable(_phone.text),
        address: _nullable(_address.text),
        initialPassword: _password.text,
      );
    });
  }

  Future<void> _create() async {
    if (widget.flow.creating) return;
    final pendingDraft = _review;
    _password.clear();
    final result = await widget.flow.createCustomer(pendingDraft);
    if (!mounted) return;
    if (result != null) {
      _review = null;
      _name.clear();
      _email.clear();
      _phone.clear();
      _address.clear();
      widget.onCreated(result);
    } else if (widget.flow.hasCreationAttempt) {
      // The controller now owns the only body needed for an exact retry.
      setState(() => _review = null);
    }
  }

  void _edit() {
    widget.flow.correctCreation();
    setState(() => _review = null);
  }

  @override
  void dispose() {
    _review = null;
    for (final field in [_name, _email, _phone, _address, _password]) {
      field.clear();
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reviewing = _review != null || widget.flow.hasCreationAttempt;
    return WorkspaceContent(
      key: ValueKey(reviewing ? 'creation-review' : 'creation-fields'),
      children: [
        NenePageIntro(
          title: reviewing
              ? context.tr('Review customer')
              : context.tr('Create customer'),
          description: reviewing
              ? context.tr('Check the details before you confirm.')
              : context.tr('Set up a profile and checking account.'),
        ),
        _Steps(reviewing ? 1 : 0),
        const SizedBox(height: 20),
        _Message(
          context.tr(
            'To unlock transfers, approve the reference photo and have the customer set up an authenticator.',
          ),
        ),
        const SizedBox(height: 16),
        if (reviewing) ...[
          NeneSurface(
            tone: NeneSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryRow(context.tr('Name'), _name.text.trim()),
                const Divider(),
                _SummaryRow(
                  context.tr('Sign-in email'),
                  _email.text.trim().toLowerCase(),
                ),
                const Divider(),
                _SummaryRow(
                  context.tr('Phone'),
                  _nullable(_phone.text) ?? context.tr('Not provided'),
                ),
                const Divider(),
                _SummaryRow(
                  context.tr('Address'),
                  _nullable(_address.text) ?? context.tr('Not provided'),
                ),
                const Divider(),
                _SummaryRow(
                  context.tr('Initial password'),
                  context.tr('Set · hidden'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Note(
            Icons.privacy_tip_outlined,
            context.tr(
              'Use test details. Share the sign-in privately, as Nene sends no invitation.',
            ),
          ),
          if (widget.flow.creationError != null) ...[
            const SizedBox(height: 16),
            _Message(widget.flow.creationError!, error: true),
          ],
          if (widget.flow.hasCreationAttempt) ...[
            const SizedBox(height: 12),
            _Note(
              Icons.warning_amber_rounded,
              context.tr(
                'Stay signed in while we create the customer. If you sign out, search by email before retrying.',
              ),
              caution: true,
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: widget.flow.creating ? null : _create,
            child: Text(
              widget.flow.creating
                  ? context.tr('Creating customer…')
                  : widget.flow.hasCreationAttempt
                  ? context.tr('Retry same request')
                  : context.tr('Confirm and create'),
            ),
          ),
          if (!widget.flow.creating &&
              (!widget.flow.hasCreationAttempt ||
                  widget.flow.canCorrectCreation)) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: _edit,
              child: Text(context.tr('Edit details')),
            ),
          ],
        ] else
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FormCard(
                  title: context.tr('Personal details'),
                  children: [
                    _NameField(controller: _name),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _email,
                      decoration: InputDecoration(
                        labelText: context.tr('Sign-in email'),
                        helperText: context.tr(
                          'The customer signs in with this email.',
                        ),
                        prefixIcon: Icon(Icons.alternate_email_rounded),
                        suffixIcon: NeneClearTextButton(controller: _email),
                        counterText: '',
                      ),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLength: 254,
                      validator: (value) =>
                          value != null &&
                              RegExp(
                                r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                              ).hasMatch(value.trim()) &&
                              !_hasControl(value)
                          ? null
                          : context.tr('Enter a valid email address.'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _FormCard(
                  title: context.tr('Contact'),
                  children: [_ContactFields(phone: _phone, address: _address)],
                ),
                const SizedBox(height: 16),
                _FormCard(
                  title: context.tr('Sign-in'),
                  children: [
                    TextFormField(
                      controller: _password,
                      obscureText: _hidePassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.visiblePassword,
                      textInputAction: TextInputAction.done,
                      maxLength: 128,
                      decoration: InputDecoration(
                        labelText: context.tr('Initial password'),
                        helperText: context.tr('Use 12–128 characters.'),
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            NeneClearTextButton(controller: _password),
                            IconButton(
                              tooltip: _hidePassword
                                  ? context.tr('Show password')
                                  : context.tr('Hide password'),
                              onPressed: () => setState(
                                () => _hidePassword = !_hidePassword,
                              ),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            ),
                          ],
                        ),
                      ),
                      validator: (value) =>
                          value != null &&
                              value.length >= 12 &&
                              value.length <= 128 &&
                              !_hasControl(value)
                          ? null
                          : context.tr(
                              'Enter 12–128 characters without control characters.',
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _prepareReview,
                  child: Text(context.tr('Review customer')),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SearchCustomers extends StatefulWidget {
  const _SearchCustomers({required this.flow, required this.onOpen});
  final CustomerFlowController flow;
  final ValueChanged<String> onOpen;

  @override
  State<_SearchCustomers> createState() => _SearchCustomersState();
}

class _SearchCustomersState extends State<_SearchCustomers> {
  late final _query = TextEditingController(text: widget.flow.searchQuery);

  void _search() {
    FocusScope.of(context).unfocus();
    unawaited(widget.flow.search(_query.text));
  }

  void _clearSearch() {
    _query.clear();
    unawaited(widget.flow.search(''));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flow = widget.flow;
    final customers = flow.customers;
    final hasQuery = flow.searchQuery.isNotEmpty;
    final loadingLabel = hasQuery ? 'Searching customers' : 'Loading customers';
    final text = Theme.of(context).textTheme;
    return WorkspaceContent(
      children: [
        NenePageIntro(title: context.tr('Customer directory')),
        NeneSurface(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _query,
                builder: (context, value, _) => TextField(
                  controller: _query,
                  decoration: InputDecoration(
                    labelText: context.tr('Name or email'),
                    prefixIcon: Icon(Icons.search_rounded),
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: context.tr('Clear search'),
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close_rounded),
                          ),
                    counterText: '',
                  ),
                  textInputAction: TextInputAction.search,
                  maxLength: 100,
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: flow.searching ? null : _search,
                child: Text(context.tr('Search customers')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (customers == null) ...[
          if (flow.searching)
            _Loading(context.tr(loadingLabel))
          else if (flow.searchError case final error?) ...[
            _Message(error, error: true),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _search,
              child: Text(context.tr('Retry customers')),
            ),
          ],
        ] else if (customers.isEmpty)
          _EmptyState(
            icon: Icons.person_search_outlined,
            title: context.tr(
              hasQuery ? 'No customers found' : 'No customers yet',
            ),
            body: context.tr(
              hasQuery
                  ? 'Check the name or email and try again.'
                  : 'New customers will appear here.',
            ),
          )
        else ...[
          SectionTitle(
            context.tr(hasQuery ? 'Search results' : 'Customer list'),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, customer) in customers.indexed) ...[
                  if (index > 0) const Divider(indent: 72, endIndent: 14),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    minVerticalPadding: 12,
                    leading: NeneAvatar(customer.displayName, size: 40),
                    title: Text(customer.displayName, style: text.titleMedium),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.email ?? context.tr('No email available'),
                          style: text.bodySmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.tr('View customer'),
                          style: text.labelMedium?.copyWith(
                            color: NeneColors.brandDeep,
                          ),
                        ),
                      ],
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: NeneColors.muted,
                    ),
                    onTap: () => widget.onOpen(customer.id),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (flow.searchError case final error?) ...[
            _Message(error, error: true),
            const SizedBox(height: 12),
          ],
          if (flow.hasMoreCustomers)
            OutlinedButton(
              onPressed: flow.searching ? null : flow.loadMoreCustomers,
              child: Text(
                context.tr(flow.searching ? loadingLabel : 'Load more'),
              ),
            ),
        ],
      ],
    );
  }
}

class _OfficerEditForm extends StatefulWidget {
  const _OfficerEditForm({
    super.key,
    required this.customer,
    required this.flow,
    required this.onSaved,
  });
  final CustomerDetail customer;
  final CustomerFlowController flow;
  final VoidCallback onSaved;

  @override
  State<_OfficerEditForm> createState() => _OfficerEditFormState();
}

class _OfficerEditFormState extends State<_OfficerEditForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer.displayName);
  late final _phone = TextEditingController(text: widget.customer.phone);
  late final _address = TextEditingController(text: widget.customer.address);
  final _reason = TextEditingController();

  Future<void> _save() async {
    if (!_form.currentState!.validate() || widget.flow.savingCustomer) return;
    FocusScope.of(context).unfocus();
    final saved = await widget.flow.saveCustomer(
      displayName: _name.text.trim(),
      phone: _nullable(_phone.text),
      address: _nullable(_address.text),
      requestReason: _reason.text.trim(),
    );
    if (mounted && saved) widget.onSaved();
  }

  @override
  void dispose() {
    for (final field in [_name, _phone, _address, _reason]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspaceContent(
    children: [
      NenePageIntro(
        title: context.tr('Requested profile change'),
        description: context.tr(
          'Make only the changes the customer requested.',
        ),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: NeneColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _IconBadge(Icons.lock_outline_rounded, light: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Sign-in email'),
                    style: TextStyle(color: NeneColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    widget.customer.email ?? context.tr('Not provided'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr('The sign-in email can’t be changed here.'),
                    style: TextStyle(color: NeneColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FormCard(
              title: context.tr('Requested details'),
              children: [
                _NameField(
                  controller: _name,
                  enabled: !widget.flow.savingCustomer,
                ),
                const SizedBox(height: 16),
                _ContactFields(
                  phone: _phone,
                  address: _address,
                  enabled: !widget.flow.savingCustomer,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _FormCard(
              title: context.tr('Customer request'),
              children: [
                TextFormField(
                  controller: _reason,
                  enabled: !widget.flow.savingCustomer,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: context.tr('Customer request / reason'),
                    helperText: context.tr(
                      'Describe the requested change (5–500 characters).',
                    ),
                    helperMaxLines: 4,
                    prefixIcon: Icon(Icons.notes_rounded),
                    suffixIcon: NeneClearTextButton(
                      controller: _reason,
                      enabled: !widget.flow.savingCustomer,
                    ),
                  ),
                  validator: (value) =>
                      value != null &&
                          value.trim().length >= 5 &&
                          value.trim().length <= 500 &&
                          !_hasControl(value)
                      ? null
                      : context.tr('Enter a reason of 5–500 characters.'),
                ),
              ],
            ),
            if (widget.flow.customerSaveError != null) ...[
              const SizedBox(height: 16),
              _Message(widget.flow.customerSaveError!, error: true),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: widget.flow.savingCustomer ? null : _save,
              child: Text(
                widget.flow.savingCustomer
                    ? context.tr('Saving…')
                    : context.tr('Save requested changes'),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ContactFields extends StatelessWidget {
  const _ContactFields({
    required this.phone,
    required this.address,
    this.enabled = true,
  });
  final TextEditingController phone;
  final TextEditingController address;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        controller: phone,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: context.tr('Phone (optional)'),
          helperText: context.tr('Digits, spaces, +, (, ) or -.'),
          prefixIcon: Icon(Icons.phone_outlined),
          suffixIcon: NeneClearTextButton(controller: phone, enabled: enabled),
          counterText: '',
        ),
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        maxLength: 32,
        validator: (value) {
          final text = value?.trim() ?? '';
          if (text.isEmpty) return null;
          return text.length >= 5 &&
                  text.length <= 32 &&
                  RegExp(r'[0-9]').hasMatch(text) &&
                  RegExp(r'^\+?[0-9 ()-]+$').hasMatch(text)
              ? null
              : context.tr(
                  'Use 5–32 characters: digits, spaces, +, (, ) or -.',
                );
        },
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: address,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: context.tr('Address (optional)'),
          prefixIcon: Icon(Icons.home_outlined),
          suffixIcon: NeneClearTextButton(
            controller: address,
            enabled: enabled,
          ),
        ),
        textInputAction: TextInputAction.next,
        maxLength: 300,
        validator: (value) =>
            value == null || (value.trim().length <= 300 && !_hasControl(value))
            ? null
            : context.tr(
                'Use up to 300 characters without control characters.',
              ),
      ),
    ],
  );
}

class _NameField extends StatelessWidget {
  const _NameField({required this.controller, this.enabled = true});
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    enabled: enabled,
    decoration: InputDecoration(
      labelText: context.tr('Full name'),
      prefixIcon: Icon(Icons.person_outline_rounded),
      suffixIcon: NeneClearTextButton(controller: controller, enabled: enabled),
      counterText: '',
    ),
    textInputAction: TextInputAction.next,
    maxLength: 120,
    validator: (value) =>
        value != null &&
            value.trim().isNotEmpty &&
            value.trim().length <= 120 &&
            !_hasControl(value)
        ? null
        : context.tr('Enter a name of 1–120 characters.'),
  );
}

class AccountCard extends StatelessWidget {
  const AccountCard(this.account, {super.key, this.actions = const []});
  final BankAccount account;
  final List<Widget> actions;

  IconData get _icon => switch (account.type) {
    'saving' => Icons.savings_outlined,
    'mortgage' => Icons.home_work_outlined,
    _ => Icons.account_balance_wallet_outlined,
  };

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: NeneColors.muted, fontSize: 13);
    const amount = TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      fontFeatures: neneTabularFigures,
    );
    final mortgage = account.type == 'mortgage';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: NeneColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(_icon, size: 20, color: NeneColors.ink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(account.typeLabel),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SelectableText(
                            account.accountNumber,
                            style: muted.copyWith(
                              letterSpacing: 0.8,
                              fontFeatures: neneTabularFigures,
                            ),
                          ),
                          _AccountStatus(account.status),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            DecoratedBox(
              decoration: BoxDecoration(
                color: NeneColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: mortgage
                    ? _MortgageRepayment(
                        account,
                        key: ValueKey(account.id),
                        labelStyle: muted,
                        amountStyle: amount,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(context.tr('Balance'), style: muted),
                          const SizedBox(height: 3),
                          NeneAmount(
                            account.balanceLabel,
                            currency: account.currency,
                            style: amount,
                          ),
                        ],
                      ),
              ),
            ),
            if (mortgage) ...[
              const SizedBox(height: 12),
              if (account.nextDueOn != null)
                Text(
                  context.tr('Next due: {date}', {'date': account.nextDueOn!}),
                ),
              if (account.principalRemainingMinor != null)
                Text(
                  context.tr('Principal remaining: {amount}', {
                    'amount': account.amountLabel(
                      account.principalRemainingMinor!,
                    ),
                  }),
                  style: muted,
                ),
              Text(context.tr('Repayments are view only.'), style: muted),
            ],
            if (account.type == 'saving') ...[
              const SizedBox(height: 12),
              const Divider(),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.annualRateBps == null
                          ? context.tr('Savings rate unavailable')
                          : context.tr('Annual rate: {rate}%', {
                              'rate': (account.annualRateBps! / 100)
                                  .toStringAsFixed(2),
                            }),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account.monthlyProfitMinor == null
                          ? context.tr('Monthly estimate unavailable')
                          : context.tr('Estimated monthly profit: {amount}', {
                              'amount': account.amountLabel(
                                account.monthlyProfitMinor!,
                              ),
                            }),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.tr('An estimate. No interest has been paid.'),
                      style: muted,
                    ),
                  ],
                ),
              ),
            ],
            if (account.isDemo) ...[
              const SizedBox(height: 10),
              Text(
                mortgage
                    ? context.tr('Sample schedule · No loan issued')
                    : context.tr('Test account'),
                style: muted,
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Divider(),
              TextButtonTheme(
                data: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                  ),
                ),
                child: Wrap(children: actions),
              ),
            ] else
              const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// Switches between the stored monthly amount and the backend-derived two-week
/// equivalent (same yearly total over 26 payments). The toggle is hidden when
/// the response has no two-week amount, e.g. from an older API.
class _MortgageRepayment extends StatefulWidget {
  const _MortgageRepayment(
    this.account, {
    super.key,
    required this.labelStyle,
    required this.amountStyle,
  });
  final BankAccount account;
  final TextStyle labelStyle, amountStyle;

  @override
  State<_MortgageRepayment> createState() => _MortgageRepaymentState();
}

class _MortgageRepaymentState extends State<_MortgageRepayment> {
  static const _twoWeekOption = 'Every 2 weeks';
  var _twoWeeks = false;

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final monthly = account.monthlyDueMinor;
    final twoWeek = monthly == null ? null : account.biweeklyDueMinor;
    final showTwoWeeks = _twoWeeks && twoWeek != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (twoWeek != null) ...[
          LayoutBuilder(
            builder: (context, constraints) =>
                _toggle(context, constraints.maxWidth),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          context.tr(
            showTwoWeeks ? 'Repayment every 2 weeks' : 'Monthly repayment',
          ),
          style: widget.labelStyle,
        ),
        const SizedBox(height: 2),
        Text(
          monthly == null
              ? context.tr('Repayment schedule unavailable')
              : account.amountLabel(showTwoWeeks ? twoWeek : monthly),
          style: widget.amountStyle,
        ),
        if (showTwoWeeks) ...[
          const SizedBox(height: 4),
          Text(
            context.tr('Same yearly total over 26 payments, rounded up.'),
            style: widget.labelStyle,
          ),
        ],
      ],
    );
  }

  Widget _toggle(BuildContext context, double width) {
    // Stack the segments when large text would not fit them side by side.
    final label = TextPainter(
      text: TextSpan(
        text: context.tr(_twoWeekOption),
        style: Theme.of(context).textTheme.labelLarge,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      maxLines: 1,
    )..layout();
    final sideBySide = 2 * (label.width + 32) <= width;
    label.dispose();
    final toggle = SegmentedButton<bool>(
      direction: sideBySide ? Axis.horizontal : Axis.vertical,
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        foregroundColor: NeneColors.muted,
        selectedForegroundColor: NeneColors.brandDeep,
        selectedBackgroundColor: NeneColors.brandTint,
        side: const BorderSide(color: NeneColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      segments: [
        ButtonSegment(value: false, label: Text(context.tr('Monthly'))),
        ButtonSegment(value: true, label: Text(context.tr(_twoWeekOption))),
      ],
      selected: {_twoWeeks},
      onSelectionChanged: (selection) =>
          setState(() => _twoWeeks = selection.single),
    );
    // Stacked segments use the full card width so labels keep clear margins.
    return sideBySide
        ? toggle
        : SizedBox(width: double.infinity, child: toggle);
  }
}

class _AccountStatus extends StatelessWidget {
  const _AccountStatus(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final active = status == 'active';
    final color = active ? NeneColors.positive : NeneColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, color: color, size: 6),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            active ? context.tr('Active') : status,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _OverviewShortcuts extends StatelessWidget {
  const _OverviewShortcuts(this.actions);

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 10.0;
      final width = constraints.maxWidth;
      final minimumWidth = 56 + MediaQuery.textScalerOf(context).scale(32);
      final columns = ((width + gap) / (minimumWidth + gap)).floor().clamp(
        1,
        actions.length,
      );
      final itemWidth = (width - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final action in actions)
            SizedBox(width: itemWidth, child: action),
        ],
      );
    },
  );
}

class _HomeShortcut extends StatelessWidget {
  const _HomeShortcut({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.emphasized = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      textStyle: Theme.of(context).textTheme.titleSmall,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: emphasized ? NeneColors.brandTint : NeneColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(15),
          ),
          child: SizedBox.square(
            dimension: 48,
            child: Icon(
              icon,
              size: 22,
              color: emphasized ? NeneColors.brandDeep : NeneColors.muted,
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(label, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _WorkspaceBody extends StatefulWidget {
  const _WorkspaceBody({
    required this.page,
    required this.header,
    required this.child,
  });

  final _Page page;
  final AppBar header;
  final Widget child;

  @override
  State<_WorkspaceBody> createState() => _WorkspaceBodyState();
}

class _WorkspaceBodyState extends State<_WorkspaceBody> {
  bool _collapsed = false;

  @override
  void didUpdateWidget(_WorkspaceBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page != oldWidget.page) _collapsed = false;
  }

  bool _onUserScroll(UserScrollNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 ||
        metrics.axisDirection != AxisDirection.down ||
        notification.direction == ScrollDirection.idle) {
      return false;
    }
    final collapse = notification.direction == ScrollDirection.reverse;
    if (collapse == _collapsed) return false;
    // Keep the toolbar reachable on pages too short to scroll back once hidden.
    if (collapse &&
        metrics.maxScrollExtent - metrics.minScrollExtent <=
            widget.header.preferredSize.height) {
      return false;
    }
    setState(() => _collapsed = collapse);
    return false;
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value:
        Theme.of(context).appBarTheme.systemOverlayStyle ??
        SystemUiOverlayStyle.dark,
    child: Stack(
      fit: StackFit.expand,
      children: [
        PositionedDirectional(
          top: 0,
          start: 0,
          end: 0,
          height: MediaQuery.paddingOf(context).top,
          child: ColoredBox(
            color:
                widget.header.backgroundColor ??
                Theme.of(context).appBarTheme.backgroundColor ??
                NeneColors.surface,
          ),
        ),
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              ClipRect(
                child: AnimatedAlign(
                  alignment: Alignment.bottomCenter,
                  heightFactor: _collapsed ? 0 : 1,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  child: ExcludeFocus(
                    excluding: _collapsed,
                    child: ExcludeSemantics(
                      excluding: _collapsed,
                      child: IgnorePointer(
                        ignoring: _collapsed,
                        child: SizedBox(
                          height: widget.header.preferredSize.height,
                          child: widget.header,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: NotificationListener<UserScrollNotification>(
                  onNotification: _onUserScroll,
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _WorkspaceOverview extends StatelessWidget {
  const _WorkspaceOverview({
    super.key,
    required this.heading,
    this.highlight,
    required this.children,
  });

  final Widget heading;
  final Widget? highlight;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => WorkspaceContent(
    children: [
      heading,
      if (highlight != null) ...[const SizedBox(height: 18), highlight!],
      const SizedBox(height: 18),
      ...children,
    ],
  );
}

class WorkspaceContent extends StatelessWidget {
  const WorkspaceContent({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: nenePageWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(color: NeneColors.muted)),
        const SizedBox(height: 5),
        SelectableText(value),
      ],
    ),
  );
}

/// Tinted banner: pale teal with an info icon, or soft red for errors.
class _Message extends StatelessWidget {
  const _Message(this.text, {this.error = false});
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        decoration: BoxDecoration(
          color: error ? NeneColors.errorSurface : NeneColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
              size: 20,
              color: error ? errorColor : NeneColors.ink,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr(text),
                style: TextStyle(
                  color: error ? errorColor : NeneColors.ink,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            semanticsLabel: label,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: NeneColors.muted),
        ),
      ],
    ),
  );
}

/// White card that groups related form fields under an optional title.
class _FormCard extends StatelessWidget {
  const _FormCard({this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => NeneSurface(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
        ],
        ...children,
      ],
    ),
  );
}

/// Secondary guidance with a leading icon; [caution] tints it apricot.
class _Note extends StatelessWidget {
  const _Note(this.icon, this.text, {this.caution = false});
  final IconData icon;
  final String text;
  final bool caution;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: caution ? 20 : 18,
          color: caution ? NeneColors.ink : NeneColors.muted,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: caution ? NeneColors.ink : NeneColors.muted,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
    if (!caution) return row;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: NeneColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: row,
    );
  }
}

/// Two-step progress for customer creation: details, then review.
class _Steps extends StatelessWidget {
  const _Steps(this.current);
  final int current;

  static const _labels = ['Details', 'Review'];

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('Step {step} of 2: {label}', {
      'step': current + 1,
      'label': context.tr(_labels[current]),
    }),
    child: ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < _labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= current ? NeneColors.ink : NeneColors.line,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${i + 1}. ${context.tr(_labels[i])}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: i == current ? NeneColors.ink : NeneColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Label/value line of a review summary. Label and value share one line when
/// both fit; otherwise the value moves below its label instead of breaking
/// mid-word (long emails, enlarged text).
class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);
  final String label;
  final String value;

  static const _gap = 16.0;
  static const _labelStyle = TextStyle(color: NeneColors.muted);
  static const _valueStyle = TextStyle(fontWeight: FontWeight.w600);

  double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final inline =
            _width(context, label, _labelStyle) +
                _gap +
                _width(context, value, _valueStyle) <=
            constraints.maxWidth;
        if (!inline) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: _labelStyle),
              const SizedBox(height: 4),
              Text(value, style: _valueStyle),
            ],
          );
        }
        return Row(
          children: [
            Text(label, style: _labelStyle),
            const SizedBox(width: _gap),
            Expanded(
              child: Text(value, textAlign: TextAlign.end, style: _valueStyle),
            ),
          ],
        );
      },
    ),
  );
}

/// Centered icon, title and hint for empty or not-yet-started lists.
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: NeneColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, size: 30, color: NeneColors.ink),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: NeneColors.muted, fontSize: 13.5),
        ),
      ],
    ),
  );
}

/// Tappable white card row with a leading visual and a trailing chevron.
class _TapCard extends StatelessWidget {
  const _TapCard({
    required this.leading,
    required this.onTap,
    required this.children,
    this.chevron = true,
  });
  final Widget leading;
  final VoidCallback onTap;
  final List<Widget> children;
  final bool chevron;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: NeneColors.line),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children,
                  ),
                ),
                if (chevron) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, color: NeneColors.muted),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tinted rounded-square icon container used across the workspace.
class _IconBadge extends StatelessWidget {
  const _IconBadge(this.icon, {this.light = false});
  final IconData icon;
  final bool light;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: light ? Colors.white : NeneColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: NeneColors.ink),
  );
}

IconData _accountIcon(String type) => switch (type) {
  'saving' => Icons.savings_outlined,
  'mortgage' => Icons.home_work_outlined,
  _ => Icons.account_balance_wallet_outlined,
};

String? _nullable(String text) => text.trim().isEmpty ? null : text.trim();
bool _hasControl(String text) => RegExp(r'[\x00-\x1f\x7f]').hasMatch(text);
