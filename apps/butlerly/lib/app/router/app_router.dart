import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/analysis/presentation/analysis_page.dart';
import 'package:butlerly/features/analysis/presentation/analysis_search_selection.dart';
import 'package:butlerly/features/budgets/presentation/budgets_page.dart';
import 'package:butlerly/features/desktop/presentation/desktop_home_page.dart';
import 'package:butlerly/features/financial_profile/presentation/financial_profile_page.dart';
import 'package:butlerly/features/foundation/presentation/add_page.dart';
import 'package:butlerly/features/foundation/presentation/butlerly_launch_page.dart';
import 'package:butlerly/features/foundation/presentation/contextual_pages.dart';
import 'package:butlerly/features/foundation/presentation/home_page.dart';
import 'package:butlerly/features/foundation/presentation/legal_licenses_page.dart';
import 'package:butlerly/features/foundation/presentation/master_data_page.dart';
import 'package:butlerly/features/foundation/presentation/payment_sources_page.dart';
import 'package:butlerly/features/foundation/presentation/privacy_data_page.dart';
import 'package:butlerly/features/foundation/presentation/receipt_capture_page.dart';
import 'package:butlerly/features/foundation/presentation/review_page.dart';
import 'package:butlerly/features/foundation/presentation/search_page.dart';
import 'package:butlerly/features/foundation/presentation/settings_page.dart';
import 'package:butlerly/features/foundation/presentation/statement_capture_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/features/foundation/presentation/transactions_page.dart';
import 'package:butlerly/features/help/presentation/help_faq_page.dart';
import 'package:butlerly/features/insights/presentation/insights_page.dart';
import 'package:butlerly/features/tools/presentation/payment_settlements_page.dart';
import 'package:butlerly/features/tools/presentation/rules_page.dart';
import 'package:butlerly/features/tools/presentation/tools_page.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final _primaryShellVisibility = PrimaryShellVisibilityController();

PrimaryShellNavigatorObserver _primaryObserver(int branchIndex) =>
    PrimaryShellNavigatorObserver(
      branchIndex: branchIndex,
      controller: _primaryShellVisibility,
      onPop: branchIndex == 1 ? notifyTransactionChanged : null,
    );

NoTransitionPage<void> _primaryPage(
  String name,
  Widget child, {
  LocalKey? key,
}) => NoTransitionPage<void>(
  key: key,
  name: '$primaryShellRouteNamePrefix$name',
  child: child,
);

Widget _responsiveStateScaffold({
  required Key contentKey,
  required Widget child,
  String? helpArticleId,
  void Function(BuildContext)? onHelpPressed,
}) => Scaffold(
  appBar: helpArticleId == null
      ? null
      : AppBar(
          automaticallyImplyLeading: false,
          actions: [
            Builder(
              builder: (buttonContext) => ButlerlyContextHelpButton(
                articleId: helpArticleId,
                onPressed: onHelpPressed == null
                    ? null
                    : () => onHelpPressed(buttonContext),
              ),
            ),
          ],
        ),
  body: ButlerlyResponsiveBody(contentKey: contentKey, child: child),
);

final appRouter = GoRouter(
  initialLocation: '/launch',
  overridePlatformDefaultLocation: true,
  routes: [
    GoRoute(path: '/launch', builder: (_, _) => const ButlerlyLaunchPage()),
    GoRoute(path: '/welcome', builder: (_, _) => const WelcomePage()),
    // Help is a standalone document surface: do not reserve the desktop
    // navigation rail or other application-shell panels around it.
    GoRoute(
      path: '/help',
      builder: (_, state) =>
          HelpFaqPage(articleId: state.uri.queryParameters['article']),
    ),

    // The application shell remains mounted while the content route changes.
    // Wide mode uses it for both primary destinations and normal secondary
    // workflows; Compact and Medium keep their focused-page behavior.
    ShellRoute(
      builder: (context, state, child) =>
          AdaptiveShell(location: state.uri.toString(), child: child),
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) => PrimaryNavigationShell(
            navigationShell: navigationShell,
            visibilityController: _primaryShellVisibility,
          ),
          branches: [
            StatefulShellBranch(
              observers: [_primaryObserver(0)],
              routes: [
                GoRoute(
                  path: '/',
                  pageBuilder: (context, state) =>
                      _primaryPage('home', const _HomeLayoutSwitch()),
                ),
              ],
            ),
            StatefulShellBranch(
              observers: [_primaryObserver(1)],
              routes: [
                GoRoute(
                  path: '/transactions',
                  pageBuilder: (context, state) {
                    final parameters = state.uri.queryParameters;
                    final query = ListTransactionsQuery(
                      transactionIds: _queryIds(parameters['ids']),
                      from: _queryDate(parameters['from']),
                      to: _queryDate(parameters['to']),
                      categoryId: parameters['category'],
                      includeUndated: parameters['includeUndated'] == 'true',
                    );
                    return _primaryPage(
                      'transactions',
                      TransactionsPage(query: query),
                      key: ValueKey('transactions:${state.uri.query}'),
                    );
                  },
                ),
              ],
            ),
            StatefulShellBranch(
              observers: [_primaryObserver(2)],
              routes: [
                GoRoute(
                  path: '/add',
                  pageBuilder: (context, state) =>
                      _primaryPage('add', const AddPage()),
                ),
              ],
            ),
            StatefulShellBranch(
              observers: [_primaryObserver(3)],
              routes: [
                GoRoute(
                  path: '/tools',
                  pageBuilder: (context, state) =>
                      _primaryPage('tools', const ToolsPage()),
                ),
              ],
            ),
            StatefulShellBranch(
              observers: [_primaryObserver(4)],
              routes: [
                GoRoute(
                  path: '/settings',
                  pageBuilder: (context, state) => _primaryPage(
                    'more',
                    SettingsPage(
                      initialSection: state.uri.queryParameters['section'],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        GoRoute(
          path: '/legal-licenses',
          builder: (_, _) => const LegalLicensesPage(),
        ),
        GoRoute(
          path: '/review',
          builder: (context, state) => ReviewPage(
            showPossibleDuplicates:
                state.uri.queryParameters['view'] == 'duplicates',
            showUncategorized:
                state.uri.queryParameters['view'] == 'uncategorized',
            showNeedsReview: state.uri.queryParameters['view'] == 'needsReview',
            showReviewOverview: state.uri.queryParameters['view'] == 'overview',
            reviewScope: _reviewScope(state.uri.queryParameters),
            reviewReason: _reviewReason(state.uri.queryParameters),
            invalidReviewReason:
                state.uri.queryParameters.containsKey('reason') &&
                _reviewReason(state.uri.queryParameters) == null,
          ),
        ),
        GoRoute(
          path: '/search',
          builder: (_, state) {
            final parameters = state.uri.queryParameters;
            final locked = parameters['locked'] == 'true';
            final hasInitialQuery =
                locked ||
                const {
                  'ids',
                  'from',
                  'to',
                  'timeZoneId',
                  'category',
                  'paymentSource',
                  'currency',
                  'direction',
                  'uncategorized',
                  'includeUndated',
                }.any(parameters.containsKey);
            return SearchPage(
              initialQuery: hasInitialQuery
                  ? ListTransactionsQuery(
                      transactionIds: _queryIds(parameters['ids']),
                      from: _queryDate(parameters['from']),
                      to: _queryDate(parameters['to']),
                      timeZoneId: parameters['timeZoneId'],
                      categoryId: parameters['category'],
                      paymentSourceId: parameters['paymentSource'],
                      currency: parameters['currency'],
                      direction: _queryDirection(parameters['direction']),
                      uncategorized: parameters['uncategorized'] == 'true',
                      includeUndated: parameters['includeUndated'] == 'true',
                    )
                  : null,
              readOnly: locked,
              selectedMerchantId: locked ? parameters['merchant'] : null,
              selectedSubcategoryId: locked ? parameters['subcategory'] : null,
              analysisSelection: state.extra is AnalysisSearchSelection
                  ? state.extra! as AnalysisSearchSelection
                  : null,
              analysisRuleId: parameters['analysisRule'],
              analysisDimension:
                  parameters['category'] ??
                  parameters['merchant'] ??
                  parameters['subcategory'],
              insightRuleId: parameters['insightRule'],
              insightDimension: parameters['insightDimension'],
            );
          },
        ),
        GoRoute(path: '/budgets', builder: (_, _) => const BudgetsPage()),
        GoRoute(
          path: '/financial-profile',
          builder: (_, state) => FinancialProfilePage(
            onboarding: state.uri.queryParameters['onboarding'] == 'true',
          ),
        ),
        GoRoute(
          path: '/analysis',
          builder: (_, state) => AnalysisPage(
            initialMonth: _queryInitialMonth(state.uri.queryParameters),
            initialRange: _queryRange(state.uri.queryParameters),
          ),
        ),
        GoRoute(
          path: '/insights',
          builder: (_, state) => InsightsPage(
            initialMonth: _queryInitialMonth(state.uri.queryParameters),
            initialRange: _queryRange(state.uri.queryParameters),
          ),
        ),
        GoRoute(
          path: '/transactions/add',
          builder: (context, state) => services.isRegistered<FinanceServices>()
              ? TransactionEditorPage(finance: services<FinanceServices>())
              : _responsiveStateScaffold(
                  contentKey: const ValueKey(
                    'transaction-storage-unavailable-content',
                  ),
                  child: ButlerlyEmptyState(
                    icon: Icons.storage_outlined,
                    title: context.l10n.text('localStorageUnavailable'),
                    message: context.l10n.text('dataPreserved'),
                  ),
                ),
        ),
        GoRoute(
          path: '/payment-settlements',
          builder: (_, _) => const Scaffold(body: PaymentSettlementsPage()),
        ),
        GoRoute(
          path: '/payment-sources',
          builder: (_, state) => PaymentSourcesPage(
            openCreateOnStart: state.uri.queryParameters['create'] == 'true',
          ),
        ),
        GoRoute(
          path: '/import-export',
          builder: (_, _) => const ImportExportPage(),
        ),
        GoRoute(
          path: '/receipts/capture',
          builder: (_, _) => const ReceiptCapturePage(),
        ),
        GoRoute(
          path: '/statements',
          builder: (context, state) => services.isRegistered<FinanceServices>()
              ? StatementCapturePage(
                  initialStatementId: state.uri.queryParameters['statementId'],
                )
              : _responsiveStateScaffold(
                  contentKey: const ValueKey(
                    'statement-storage-unavailable-content',
                  ),
                  child: ButlerlyEmptyState(
                    icon: Icons.storage_outlined,
                    title: context.l10n.text('localStorageUnavailable'),
                    message: context.l10n.text('dataPreserved'),
                  ),
                ),
        ),
        GoRoute(
          path: '/privacy-data',
          builder: (_, state) => PrivacyDataPage(
            section: switch (state.uri.queryParameters['section']) {
              'backup' => PrivacyDataSection.backup,
              'manage' => PrivacyDataSection.manage,
              _ => PrivacyDataSection.all,
            },
          ),
        ),
        GoRoute(
          path: '/master-data',
          builder: (_, _) => const MasterDataPage(),
        ),
        GoRoute(
          path: '/rules',
          builder: (_, _) => const Scaffold(body: RulesPage()),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, _) => const NotificationsPage(),
        ),
        GoRoute(
          path: '/assistant',
          builder: (_, _) => const AssistantUnavailablePage(),
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => _responsiveStateScaffold(
    contentKey: const ValueKey('router-error-content'),
    helpArticleId: 'guide.getting-started',
    // Unknown paths have no valid GoRouter match to push from. Open Help
    // as a local route so Back returns to the original error screen.
    onHelpPressed: (buttonContext) {
      Navigator.of(buttonContext).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const HelpFaqPage(articleId: 'guide.getting-started'),
        ),
      );
    },
    child: ButlerlyErrorState(
      title: context.l10n.text('pageUnavailable'),
      message: context.l10n.text('pageUnavailableBody'),
      preserved: context.l10n.text('dataPreserved'),
      actionLabel: context.l10n.text('tryAgain'),
      onAction: () => context.go('/'),
    ),
  ),
);

DateTime? _queryDate(String? value) =>
    value == null ? null : DateTime.tryParse(value);

ReviewPeriodScope _reviewScope(Map<String, String> parameters) {
  final from = parameters['from'];
  final to = parameters['to'];
  final timeZoneId = parameters['timeZoneId'];
  if (from == null && to == null && timeZoneId == null) {
    return const ReviewPeriodScope.unscoped();
  }
  if (from == null || to == null || timeZoneId == null) {
    return const ReviewPeriodScope.invalid();
  }
  return ReviewPeriodScope.fromDateValues(
    startDate: from,
    endDate: to,
    timeZoneId: timeZoneId,
  );
}

ReviewIssueReason? _reviewReason(Map<String, String> parameters) {
  final value = parameters['reason'];
  if (value == null) return null;
  for (final reason in ReviewIssueReason.values) {
    if (reason.name == value) return reason;
  }
  return null;
}

DateTime? _queryMonth(String? value) {
  if (value == null || !RegExp(r'^\d{4}-\d{2}$').hasMatch(value)) return null;
  final date = DateTime.tryParse('$value-01');
  return date == null ? null : DateTime(date.year, date.month, 1);
}

DateTime? _queryInitialMonth(Map<String, String> parameters) =>
    _queryMonth(parameters['month']);

DateTimeRange? _queryRange(Map<String, String> parameters) {
  final from = _queryDate(parameters['from']);
  final to = _queryDate(parameters['to']);
  if (from == null || to == null || from.isAfter(to)) return null;
  return DateTimeRange(start: from, end: to);
}

List<String>? _queryIds(String? value) =>
    value?.split(',').where((id) => id.isNotEmpty).toList(growable: false);

TransactionDirection? _queryDirection(String? value) {
  if (value == null) return null;
  for (final direction in TransactionDirection.values) {
    if (direction.name == value) return direction;
  }
  return null;
}

/// Resolves the desktop/device Home split after the route is mounted.
/// This avoids inherited layout/theme lookups during GoRouter page creation.
class _HomeLayoutSwitch extends StatelessWidget {
  const _HomeLayoutSwitch();

  @override
  Widget build(BuildContext context) {
    return _desktopHomeEnabled(context)
        ? const DesktopHomePage()
        : const HomePage();
  }
}

/// Wide uses the desktop Home on all platforms, including iPad.
bool _desktopHomeEnabled(BuildContext context) =>
    effectiveButlerlyLayoutMode(context, MediaQuery.sizeOf(context).width) ==
    ButlerlyLayoutMode.wide;
