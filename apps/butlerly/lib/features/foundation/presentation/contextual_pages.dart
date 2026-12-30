import 'package:butlerly/app/session/app_lock_handoffs.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/import/butlerly_csv_template.dart';
import 'package:butlerly/core/import/csv_template_downloader.dart';
import 'package:butlerly/core/import/local_csv_importer.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

Future<void> startLocalFileImport(
  BuildContext context, {
  ValueChanged<bool>? onImportingChanged,
}) async {
  final handoffs = AppLockWorkspace.handoffsOf(context);
  final session = handoffs?.session;
  final generation = session?.workspaceGeneration;
  bool canContinue() =>
      context.mounted &&
      (session == null ||
          (session.workspaceGeneration == generation &&
              session.canShowWorkspace));
  Future<bool> waitForVisibleWorkspace() async {
    if (!context.mounted) return false;
    if (session != null && !await session.waitForWorkspace(generation!)) {
      return false;
    }
    return canContinue();
  }

  if (!canContinue()) return;

  Future<void> showImportMessage(String title, String message) async {
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(title),
        content: Text(
          message.isEmpty ? context.l10n.text('noResults') : message,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('done')),
          ),
        ],
      ),
    );
  }

  Future<SelectedCsv?> pickCsv() async {
    final sourceLanguage = Localizations.localeOf(context).languageCode;
    final kind = await showButlerlyBottomSheet<ButlerlyCsvKind>(
      context: context,
      builder: (sheetContext) => ButlerlySheet(
        title: Text(sheetContext.l10n.text('csvChooseType')),
        content: Text(sheetContext.l10n.text('csvTemplateRequired')),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(sheetContext),
            child: Text(sheetContext.l10n.text('cancel')),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(sheetContext, ButlerlyCsvKind.receipts),
            child: Text(sheetContext.l10n.text('csvReceipts')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(sheetContext, ButlerlyCsvKind.transactions),
            child: Text(sheetContext.l10n.text('csvTransactions')),
          ),
        ],
      ),
    );
    if (kind == null || !context.mounted || !canContinue()) return null;
    final group = XTypeGroup(
      label: context.l10n.text('csvFileType'),
      extensions: ['csv'],
      mimeTypes: ['text/csv'],
      uniformTypeIdentifiers: ['public.comma-separated-values-text'],
    );
    final request = handoffs?.beginCsvSelection();
    if (handoffs != null && request == null) return null;
    var heldForResume = false;
    try {
      final file = await openFile(acceptedTypeGroups: [group]);
      if (file == null) return null;
      final selected = (file: file, kind: kind, languageCode: sourceLanguage);
      if (await waitForVisibleWorkspace()) {
        return request == null || handoffs!.isCurrentCsvSelection(request)
            ? selected
            : null;
      }
      if (request != null && session!.workspaceGeneration != generation) {
        handoffs!.holdCsvSelection(request, selected);
        heldForResume = true;
      }
      return null;
    } finally {
      if (request != null && !heldForResume) {
        handoffs!.finishCsvSelection(request);
      }
    }
  }

  Future<SelectedCsv?> resumeCsv(SelectedCsv pending) async {
    final review = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('appLockResumeCsv')),
        content: Text(pending.file.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.text('appLockReviewCsv')),
          ),
        ],
      ),
    );
    if (review == null ||
        !canContinue() ||
        !handoffs!.takeCsvSelection(pending)) {
      return null;
    }
    return review ? pending : null;
  }

  try {
    final pending = handoffs?.csvSelection;
    final selection = pending == null
        ? await pickCsv()
        : await resumeCsv(pending);
    if (selection == null || !canContinue()) return;
    final (:file, :kind, languageCode: sourceLanguage) = selection;
    onImportingChanged?.call(true);
    final finance = services<FinanceServices>();
    final preferencesResult = await finance.loadUserPreference();
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    final defaultCurrency =
        preferencesResult is ApplicationSuccess<UserPreference?>
        ? preferencesResult.value?.baseCurrency.value
        : null;
    final importer = LocalCsvImporter(finance);
    final preview = await importer.previewTemplate(
      file,
      kind: kind,
      languageCode: sourceLanguage,
      defaultCurrency: defaultCurrency,
    );
    if (context.mounted) onImportingChanged?.call(false);
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    if (preview.rows.isEmpty ||
        preview.validCount == 0 ||
        preview.errors.isNotEmpty) {
      await showImportMessage(
        context.l10n.text('importValidation'),
        preview.errors.join('\n'),
      );
      return;
    }
    final sources = await finance.listPaymentSources();
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    final activeSources = sources is ApplicationSuccess<List<PaymentSource>>
        ? sources.value
              .where((value) => value.status == PaymentSourceStatus.active)
              .toList()
        : const <PaymentSource>[];
    final duplicateCandidates = await importer.findDuplicates(preview);
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    final decision = await showButlerlyBottomSheet<_CsvImportDecision>(
      context: context,
      builder: (context) => _StatementPreviewSheet(
        preview: preview,
        sources: activeSources,
        duplicateCandidates: duplicateCandidates,
      ),
    );
    if (decision == null || !canContinue()) return;
    onImportingChanged?.call(true);
    final summary = await importer.commitPreview(
      preview,
      sourceId: file.name,
      sourceLanguage: sourceLanguage,
      paymentSourceId: decision.paymentSourceId?.isEmpty == true
          ? null
          : decision.paymentSourceId,
      confirmedDuplicateTokens: decision.confirmedDuplicateTokens,
    );
    if (summary.imported > 0) notifyTransactionChanged();
    if (context.mounted) onImportingChanged?.call(false);
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('importSummary')),
        content: Text(
          context.l10n.text('importSummaryBody', {
            'imported': '${summary.imported}',
            'duplicates': '${summary.duplicates}',
            'failed': '${summary.failed}',
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('done')),
          ),
        ],
      ),
    );
  } catch (_) {
    if (context.mounted) onImportingChanged?.call(false);
    if (!await waitForVisibleWorkspace() || !context.mounted) return;
    await showImportMessage(
      context.l10n.text('importFromFile'),
      context.l10n.text('importFailed'),
    );
  }
}

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        TextButton(
          onPressed: () => context.go('/'),
          child: Text(context.l10n.text('skip')),
        ),
        const ButlerlyContextHelpButton(articleId: 'ch-2'),
      ],
    ),
    body: SafeArea(
      child: ButlerlyResponsiveBody(
        contentKey: const ValueKey('welcome-content'),
        child: ListView(
          padding: const EdgeInsets.all(ButlerlySpacing.section),
          children: [
            Align(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: context.colors.brand,
                  borderRadius: BorderRadius.circular(ButlerlyRadius.large),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: Colors.white,
                  size: 40,
                ),
              ),
            ),
            const SizedBox(height: ButlerlySpacing.section),
            Text(
              context.l10n.text('welcomeTitle'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: ButlerlySpacing.compact),
            Text(
              context.l10n.text('welcomeSubtitle'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: ButlerlySpacing.large),
            _WelcomeValue(
              icon: Icons.lock_outline_rounded,
              title: context.l10n.text('privateByDefault'),
              body: context.l10n.text('privateByDefaultBody'),
            ),
            const SizedBox(height: ButlerlySpacing.small),
            _WelcomeValue(
              icon: Icons.cloud_off_outlined,
              title: context.l10n.text('worksOffline'),
              body: context.l10n.text('worksOfflineBody'),
            ),
            const SizedBox(height: ButlerlySpacing.small),
            _WelcomeValue(
              icon: Icons.auto_awesome_outlined,
              title: context.l10n.text('optionalAssistance'),
              body: context.l10n.text('optionalAssistanceBody'),
            ),
            const SizedBox(height: ButlerlySpacing.large),
            FilledButton(
              onPressed: () => context.go('/'),
              child: Text(context.l10n.text('getStarted')),
            ),
          ],
        ),
      ),
    ),
  );
}

class _WelcomeValue extends StatelessWidget {
  const _WelcomeValue({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => ButlerlyCard(
    child: Row(
      children: [
        Container(
          width: ButlerlySize.preferredTarget,
          height: ButlerlySize.preferredTarget,
          decoration: BoxDecoration(
            color: context.colors.brand.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
          ),
          child: Icon(icon, color: context.colors.brandStrong),
        ),
        const SizedBox(width: ButlerlySpacing.standard),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              Text(body, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    ),
  );
}

class ImportExportPage extends StatefulWidget {
  const ImportExportPage({super.key});

  @override
  State<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends State<ImportExportPage> {
  bool _importing = false;

  Future<void> _importCsv() async {
    await startLocalFileImport(
      context,
      onImportingChanged: (value) {
        if (mounted) setState(() => _importing = value);
      },
    );
  }

  Future<void> _downloadCsvTemplate(
    ButlerlyCsvKind kind, {
    required String languageCode,
  }) async {
    try {
      final saved = await downloadButlerlyCsvTemplate(
        kind,
        languageCode: languageCode,
      );
      if (!mounted || !saved) return;
      ButlerlyToast.success(context, context.l10n.text('csvTemplateSaved'));
    } catch (_) {
      if (!mounted) return;
      await _showImportMessage(
        context.l10n.text('csvDownloadTemplate'),
        context.l10n.text('csvTemplateDownloadFailed'),
      );
    }
  }

  Future<void> _showCsvTemplateGuide(ButlerlyCsvKind kind) async {
    final language = await showButlerlyBottomSheet<String>(
      context: context,
      builder: (sheetContext) {
        final appLanguage = Localizations.localeOf(sheetContext).languageCode;
        final example = ButlerlyCsvTemplate.exampleValues(
          kind,
          languageCode: appLanguage,
        );
        final sample = kind == ButlerlyCsvKind.receipts
            ? '${example[0]} · ${example[1]} · ${example[2]}'
            : '${example[0]} · ${example[1]} · ${example[2]}';
        return ButlerlySheet(
          title: Text(sheetContext.l10n.text('csvDownloadTemplate')),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sheetContext.l10n.text(
                  kind == ButlerlyCsvKind.receipts
                      ? 'csvGuideReceiptRequired'
                      : 'csvGuideTransactionRequired',
                ),
              ),
              const SizedBox(height: ButlerlySpacing.compact),
              Text(sheetContext.l10n.text('csvGuideCommon')),
              const SizedBox(height: ButlerlySpacing.compact),
              if (kind == ButlerlyCsvKind.transactions) ...[
                Text(sheetContext.l10n.text('csvGuideTypes')),
                const SizedBox(height: ButlerlySpacing.compact),
              ],
              Text(sheetContext.l10n.text('csvGuideOptional')),
              const SizedBox(height: ButlerlySpacing.compact),
              Text('${sheetContext.l10n.text('csvGuideExample')}: $sample'),
              const SizedBox(height: ButlerlySpacing.standard),
              Text(
                sheetContext.l10n.text('csvChooseTemplateLanguage'),
                style: Theme.of(sheetContext).textTheme.titleSmall,
              ),
              for (final code in ButlerlyCsvTemplate.languages)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.translate_outlined),
                  title: Text(switch (code) {
                    'zh' => '简体中文',
                    'es' => 'Español',
                    _ => 'English',
                  }),
                  subtitle: Text(
                    ButlerlyCsvTemplate.displayHeaders(
                      kind,
                      languageCode: code,
                    ).take(5).join(' · '),
                  ),
                  trailing: const Icon(Icons.download_outlined),
                  onTap: () => Navigator.pop(sheetContext, code),
                ),
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(sheetContext),
              child: Text(sheetContext.l10n.text('cancel')),
            ),
          ],
        );
      },
    );
    if (!mounted || language == null) return;
    await _downloadCsvTemplate(kind, languageCode: language);
  }

  Future<void> _showImportMessage(String title, String message) async {
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(title),
        content: Text(
          message.isEmpty ? context.l10n.text('noResults') : message,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('done')),
          ),
        ],
      ),
    );
  }

  Future<void> _addNotificationTransaction() async {
    final sources = await services<FinanceServices>().listPaymentSources();
    if (!mounted) return;
    final activeSources = sources is ApplicationSuccess<List<PaymentSource>>
        ? sources.value
              .where((value) => value.status == PaymentSourceStatus.active)
              .toList()
        : const <PaymentSource>[];
    final command = await showButlerlyBottomSheet<PaymentTransactionCommand>(
      context: context,
      builder: (context) => _SinglePaymentSheet(sources: activeSources),
    );
    if (command == null || !mounted) return;
    setState(() => _importing = true);
    final result = await services<FinanceServices>().createPaymentTransaction(
      command,
    );
    if (!mounted) return;
    setState(() => _importing = false);
    if (result is ApplicationSuccess<TransactionDto>) {
      notifyTransactionChanged();
    }
    await _showImportMessage(
      result is ApplicationSuccess<TransactionDto>
          ? context.l10n.text('save')
          : context.l10n.text('paymentSourceSaveFailed'),
      result is ApplicationSuccess<TransactionDto>
          ? context.l10n.text('notificationSaved')
          : context.l10n.text('notificationSaveFailed'),
    );
  }

  void _openReceiptFlow(BuildContext context) {
    context.push('/add');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.l10n.text('importExport')),
      actions: const [ButlerlyContextHelpButton(articleId: 'ch-10')],
    ),
    body: ButlerlyResponsiveBody(
      contentKey: const ValueKey('import-export-content'),
      child: ListView(
        padding: const EdgeInsets.all(ButlerlySpacing.standard),
        children: [
          ButlerlyOfflineBanner(
            message: context.l10n.text('importOfflineBanner'),
          ),
          if (_importing) const LinearProgressIndicator(),
          ButlerlySectionHeader(title: context.l10n.text('importData')),
          _ActionRow(
            icon: Icons.file_open_outlined,
            title: context.l10n.text(
              AppLockWorkspace.handoffsOf(
                        context,
                        listen: true,
                      )?.hasCsvSelection ==
                      true
                  ? 'appLockResumeCsv'
                  : 'importFromFile',
            ),
            subtitle: context.l10n.text('importFromFileBody'),
            onTap: _importing ? () {} : _importCsv,
          ),
          _ActionRow(
            icon: Icons.download_outlined,
            title: context.l10n.text('csvDownloadTransactionsTemplate'),
            subtitle: context.l10n.text('csvTransactionsTemplateDescription'),
            onTap: _importing
                ? () {}
                : () => _showCsvTemplateGuide(ButlerlyCsvKind.transactions),
          ),
          _ActionRow(
            icon: Icons.download_outlined,
            title: context.l10n.text('csvDownloadReceiptsTemplate'),
            subtitle: context.l10n.text('csvReceiptsTemplateDescription'),
            onTap: _importing
                ? () {}
                : () => _showCsvTemplateGuide(ButlerlyCsvKind.receipts),
          ),
          _ActionRow(
            icon: Icons.image_outlined,
            title: context.l10n.text('importReceipts'),
            subtitle: context.l10n.text('importReceiptsBody'),
            onTap: () => _openReceiptFlow(context),
          ),
          _ActionRow(
            icon: Icons.credit_card_outlined,
            title: context.l10n.text('addPaymentTransaction'),
            subtitle: context.l10n.text('addPaymentTransactionBody'),
            onTap: () => context.push('/add'),
          ),
          _ActionRow(
            icon: Icons.notifications_none_outlined,
            title: context.l10n.text('addPaymentNotification'),
            subtitle: context.l10n.text('addPaymentNotificationBody'),
            onTap: _importing ? () {} : _addNotificationTransaction,
          ),
          ButlerlySectionHeader(title: context.l10n.text('importExport')),
          _ActionRow(
            icon: Icons.file_download_outlined,
            title: context.l10n.text('exportToFile'),
            subtitle: context.l10n.text('exportToFileBody'),
            onTap: () => context.push('/privacy-data'),
          ),
        ],
      ),
    ),
  );
}

class _SinglePaymentSheet extends StatefulWidget {
  const _SinglePaymentSheet({required this.sources});

  final List<PaymentSource> sources;

  @override
  State<_SinglePaymentSheet> createState() => _SinglePaymentSheetState();
}

class _SinglePaymentSheetState extends State<_SinglePaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _currency = TextEditingController(text: 'USD');
  String _direction = 'expense';
  String? _sourceId;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _currency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    title: Text(context.l10n.text('addPaymentNotification')),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            inputFormatters: AppLockWorkspace.textInputFormatters(context),
            controller: _amount,
            decoration: InputDecoration(labelText: context.l10n.text('amount')),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => double.tryParse(value ?? '') == null
                ? context.l10n.text('invalidAmount')
                : null,
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          TextFormField(
            inputFormatters: AppLockWorkspace.textInputFormatters(context),
            controller: _currency,
            decoration: InputDecoration(
              labelText: context.l10n.text('currency'),
            ),
            validator: (value) => value == null || value.trim().length != 3
                ? context.l10n.text('currencyThreeLetters')
                : null,
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          TextFormField(
            inputFormatters: AppLockWorkspace.textInputFormatters(context),
            controller: _description,
            decoration: InputDecoration(
              labelText: context.l10n.text('merchantDescription'),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter a description.'
                : null,
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: ButlerlyDirectionFilter(
                value: _direction == 'income'
                    ? TransactionDirection.income
                    : TransactionDirection.expense,
                label: context.l10n.text('direction'),
                anyLabel: context.l10n.text('clear'),
                onChanged: (value) => setState(
                  () => _direction = value == TransactionDirection.income
                      ? 'income'
                      : 'expense',
                ),
              ),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.standard),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: ButlerlyPaymentSourceSelector(
                value: _sourceId,
                label: context.l10n.text('paymentSource'),
                clearLabel: context.l10n.text('unassigned'),
                sources: widget.sources,
                onChanged: (value) => setState(() => _sourceId = value),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.text('cancel')),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          final token = DateTime.now().microsecondsSinceEpoch;
          Navigator.pop(
            context,
            PaymentTransactionCommand(
              id: 'notification-$token',
              provenanceId: 'notification-provenance-$token',
              sourceId: 'user-notification',
              originalRepresentation: _description.text.trim(),
              money: Money(
                amount: DecimalValue.parse(_amount.text.trim()),
                currency: CurrencyCode(_currency.text.trim().toUpperCase()),
              ),
              direction: _direction == 'income'
                  ? TransactionDirection.income
                  : TransactionDirection.expense,
              transactionDate: _isoDate(DateTime.now()),
              description: _description.text.trim(),
              paymentSourceId: _sourceId?.isEmpty == true ? null : _sourceId,
              sourceType: TransactionSourceType.integration,
              provenanceSourceType: ProvenanceSourceType.integration,
            ),
          );
        },
        child: Text(context.l10n.text('save')),
      ),
    ],
  );
}

String _isoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

final class _CsvImportDecision {
  const _CsvImportDecision({
    required this.paymentSourceId,
    required this.confirmedDuplicateTokens,
  });

  final String? paymentSourceId;
  final Map<int, String> confirmedDuplicateTokens;
}

class _StatementPreviewSheet extends StatefulWidget {
  const _StatementPreviewSheet({
    required this.preview,
    required this.sources,
    required this.duplicateCandidates,
  });

  final CsvStatementPreview preview;
  final List<PaymentSource> sources;
  final Map<int, List<DuplicateTransactionCandidate>> duplicateCandidates;

  @override
  State<_StatementPreviewSheet> createState() => _StatementPreviewSheetState();
}

class _StatementPreviewSheetState extends State<_StatementPreviewSheet> {
  String? _sourceId;
  final Map<int, String> _confirmedDuplicateTokens = {};

  @override
  Widget build(BuildContext context) => ButlerlySheet(
    title: Text(
      context.l10n.text(
        widget.preview.templateKind == ButlerlyCsvKind.receipts
            ? 'csvReviewReceipts'
            : 'csvReviewTransactions',
      ),
    ),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.text('validRowsReady', {
            'count': '${widget.preview.validCount}',
          }),
        ),
        if (widget.preview.rows.any((row) => row.usedDefaultCurrency)) ...[
          const SizedBox(height: ButlerlySpacing.compact),
          Text(
            context.l10n.text('csvDefaultCurrencyApplied', {
              'count':
                  '${widget.preview.rows.where((row) => row.usedDefaultCurrency).length}',
              'currency': widget.preview.rows
                  .firstWhere((row) => row.usedDefaultCurrency)
                  .currency,
            }),
          ),
        ],
        if (widget.preview.errors.isNotEmpty) ...[
          const SizedBox(height: ButlerlySpacing.compact),
          Text(
            context.l10n.text('rowsNeedCorrection', {
              'count': '${widget.preview.errors.length}',
            }),
          ),
        ],
        const SizedBox(height: ButlerlySpacing.small),
        ButlerlyPaymentSourceSelector(
          value: _sourceId,
          label: context.l10n.text('paymentSource'),
          clearLabel: context.l10n.text('unassigned'),
          sources: widget.sources,
          onChanged: (value) => setState(() {
            _sourceId = value;
            _confirmedDuplicateTokens.clear();
          }),
        ),
        const SizedBox(height: ButlerlySpacing.small),
        for (final row in widget.preview.rows.take(8))
          ListTile(
            dense: true,
            title: Text(row.description),
            subtitle: Text('${row.date} · ${row.currency} ${row.amount}'),
            trailing: row.isValid
                ? Icon(
                    widget.duplicateCandidates.containsKey(row.rowNumber)
                        ? Icons.warning_amber_outlined
                        : Icons.check_circle_outline,
                    color: widget.duplicateCandidates.containsKey(row.rowNumber)
                        ? context.colors.warning
                        : context.colors.success,
                  )
                : Icon(Icons.error_outline, color: context.colors.warning),
          ),
        if (widget.duplicateCandidates.isNotEmpty) ...[
          const SizedBox(height: ButlerlySpacing.standard),
          Text(
            context.l10n.text('possibleDuplicates'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: ButlerlySpacing.compact),
          for (final entry in widget.duplicateCandidates.entries)
            Builder(
              builder: (context) {
                final row = widget.preview.rows.firstWhere(
                  (value) => value.rowNumber == entry.key,
                );
                final existing = entry.value.first.transaction;
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _confirmedDuplicateTokens.containsKey(entry.key),
                  title: Text(row.description),
                  subtitle: Text(
                    '${row.date} · ${row.currency} ${row.amount}\n'
                    '${context.l10n.text('possibleDuplicates')}: '
                    '${existing.transactionDate} · '
                    '${existing.currency} ${existing.amount} · '
                    '${existing.rawCounterparty ?? existing.description ?? existing.id}',
                  ),
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        _confirmedDuplicateTokens[entry.key] =
                            LocalCsvImporter.duplicateConfirmationToken(
                              row,
                              entry.value,
                              paymentSourceId: _sourceId,
                            );
                      } else {
                        _confirmedDuplicateTokens.remove(entry.key);
                      }
                    });
                  },
                );
              },
            ),
        ],
      ],
    ),
    actions: [
      ButlerlyCancelButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.text('cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          _CsvImportDecision(
            paymentSourceId: _sourceId,
            confirmedDuplicateTokens: Map.unmodifiable(
              _confirmedDuplicateTokens,
            ),
          ),
        ),
        child: Text(context.l10n.text('importValidRows')),
      ),
    ],
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: ButlerlySpacing.small),
    child: ButlerlyCard(
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: context.colors.interactive),
          const SizedBox(width: ButlerlySpacing.standard),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.bodyLarge),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    ),
  );
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.l10n.text('notifications')),
      actions: const [ButlerlyContextHelpButton(articleId: 'ch-3')],
    ),
    body: ButlerlyResponsiveBody(
      contentKey: const ValueKey('notifications-content'),
      child: ButlerlyEmptyState(
        icon: Icons.notifications_none_rounded,
        title: context.l10n.text('noNotifications'),
        message: context.l10n.text('noNotificationsBody'),
      ),
    ),
  );
}

class AssistantUnavailablePage extends StatelessWidget {
  const AssistantUnavailablePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.l10n.text('assistant')),
      actions: const [ButlerlyContextHelpButton(articleId: 'ch-25')],
    ),
    body: ButlerlyResponsiveBody(
      contentKey: const ValueKey('assistant-unavailable-content'),
      child: ButlerlyEmptyState(
        icon: Icons.auto_awesome_outlined,
        title: context.l10n.text('assistantUnavailable'),
        message: context.l10n.text('assistantUnavailableBody'),
        actionLabel: context.l10n.text('searchRecords'),
        onAction: () => context.push('/search'),
      ),
    ),
  );
}

class ReceiptDetailPage extends StatelessWidget {
  const ReceiptDetailPage({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.l10n.text('receiptDetail')),
      actions: const [ButlerlyContextHelpButton(articleId: 'ch-9')],
    ),
    body: ButlerlyResponsiveBody(
      contentKey: const ValueKey('receipt-detail-content'),
      child: ListView(
        padding: const EdgeInsets.all(ButlerlySpacing.standard),
        children: [
          Text(
            context.l10n.text('sourceData'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: ButlerlySpacing.small),
          ButlerlySourcePreview(
            title: name,
            subtitle: context.l10n.text('receiptPreview'),
          ),
          ButlerlySectionHeader(
            title: context.l10n.text('extractedSourceText'),
          ),
          ButlerlyCard(
            child: Text(context.l10n.text('extractedTextUnavailable')),
          ),
        ],
      ),
    ),
  );
}
