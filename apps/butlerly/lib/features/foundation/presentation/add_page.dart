import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/design_system/components/butlerly_action_group.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_action_card.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/foundation/presentation/contextual_pages.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AddPage extends StatelessWidget {
  const AddPage({this.onLocalFileImport, super.key});

  final Future<void> Function(BuildContext context)? onLocalFileImport;

  @override
  Widget build(BuildContext context) {
    final layoutMode = effectiveButlerlyLayoutMode(
      context,
      MediaQuery.sizeOf(context).width,
    );
    final desktop = layoutMode == ButlerlyLayoutMode.wide;
    final resumeCsv =
        AppLockWorkspace.handoffsOf(context, listen: true)?.hasCsvSelection ==
        true;
    final actions = <ButlerlyActionItem>[
      ButlerlyActionItem(
        icon: Icons.add_card_outlined,
        title: context.l10n.text('addTransactionManually'),
        subtitle: context.l10n.text('addTransactionManuallySubtitle'),
        onTap: () => context.push('/transactions/add'),
      ),
      ButlerlyActionItem(
        icon: Icons.receipt_long_outlined,
        title: context.l10n.text(
          desktop ? 'desktopAddFromReceipt' : 'addTransactionFromReceipt',
        ),
        subtitle: context.l10n.text('addTransactionFromReceiptSubtitle'),
        onTap: () => context.push('/receipts/capture'),
      ),
      ButlerlyActionItem(
        icon: Icons.document_scanner_outlined,
        title: context.l10n.text('addTransactionFromStatement'),
        subtitle: context.l10n.text('addTransactionFromStatementSubtitle'),
        onTap: () => context.push('/statements'),
      ),
      ButlerlyActionItem(
        icon: Icons.file_open_outlined,
        title: context.l10n.text(
          resumeCsv
              ? 'appLockResumeCsv'
              : (desktop
                    ? 'desktopImportLocalFile'
                    : 'addTransactionFromLocalFile'),
        ),
        subtitle: context.l10n.text('addTransactionFromLocalFileSubtitle'),
        onTap: () => (onLocalFileImport ?? startLocalFileImport)(context),
      ),
    ];
    final createPaymentSource = ButlerlyActionItem(
      icon: Icons.account_balance_wallet_outlined,
      title: context.l10n.text('addPaymentSource'),
      subtitle: context.l10n.text('paymentSourcesSubtitle'),
      onTap: () => context.push('/payment-sources?create=true'),
    );

    final manageBudgets = ButlerlyActionItem(
      icon: Icons.savings_outlined,
      title: context.l10n.text('budgets'),
      subtitle: context.l10n.text('budgetsMonthlyDescription'),
      onTap: () => context.push('/budgets'),
    );

    final sections = [
      (
        title: context.l10n.text('addRecord'),
        actions: actions.take(2).toList(),
      ),
      (
        title: context.l10n.text('addImport'),
        actions: actions.skip(2).toList(),
      ),
      (
        title: context.l10n.text('addManage'),
        actions: [
          desktop
              ? createPaymentSource
              : ButlerlyActionItem(
                  icon: Icons.account_balance_wallet_outlined,
                  title: context.l10n.text('paymentSources'),
                  subtitle: context.l10n.text('paymentSourcesSubtitle'),
                  onTap: () => context.push('/payment-sources'),
                ),
          manageBudgets,
        ],
      ),
    ];

    return ButlerlyPage(
      title: context.l10n.text('add'),
      subtitle: context.l10n.text('addSubtitle'),
      fullWidth: desktop,
      padding: const EdgeInsets.fromLTRB(
        ButlerlySize.contentGutter,
        ButlerlySpacing.cardGap,
        ButlerlySize.contentGutter,
        ButlerlySpacing.large,
      ),
      children: [
        if (desktop)
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ButlerlySize.wideTaskGridMaxWidth,
              ),
              child: Row(
                key: const ValueKey('desktop-add-three-columns'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, section) in sections.indexed) ...[
                    if (index > 0)
                      const SizedBox(width: ButlerlySpacing.cardGap),
                    Expanded(
                      child: Column(
                        key: ValueKey(
                          index == 0
                              ? 'desktop-add-actions'
                              : 'desktop-add-actions-$index',
                        ),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: ButlerlySpacing.small,
                            ),
                            child: Text(
                              section.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          for (final action in section.actions) ...[
                            ButlerlyDesktopActionCard(action: action),
                            const SizedBox(height: ButlerlySpacing.cardGap),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          for (final (index, section) in sections.indexed) ...[
            Padding(
              padding: EdgeInsets.only(
                top: index == 0
                    ? ButlerlySpacing.none
                    : ButlerlySpacing.cardGap,
                bottom: ButlerlySpacing.small,
              ),
              child: Text(
                section.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            ButlerlyActionGroup(actions: section.actions),
          ],
        const SizedBox(height: ButlerlySpacing.structural),
      ],
    );
  }
}
