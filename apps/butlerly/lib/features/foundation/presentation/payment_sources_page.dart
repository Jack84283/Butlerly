import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/local_ocr_service.dart';
import 'package:butlerly/core/evidence/platform_ocr_recognizer.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_issuer_autocomplete.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_payment_source_icon.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/foundation/presentation/payment_source_display.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

Future<List<PaymentSource>?> _listPaymentSourcesForDuplicateCheck(
  FinanceServices finance,
) async {
  try {
    final result = await finance.listPaymentSources();
    return switch (result) {
      ApplicationSuccess<List<PaymentSource>>(:final value) => value,
      ApplicationFailure<List<PaymentSource>>() => null,
    };
  } catch (_) {
    return null;
  }
}

bool _samePaymentSource(PaymentSource left, PaymentSource right) =>
    left.id == right.id &&
    left.name == right.name &&
    left.type == right.type &&
    left.status == right.status &&
    left.displayIdentity == right.displayIdentity &&
    left.lastFour == right.lastFour &&
    left.issuer == right.issuer &&
    left.network == right.network &&
    left.currency == right.currency &&
    left.note == right.note;

class PaymentSourcesPage extends StatefulWidget {
  const PaymentSourcesPage({
    this.ocrRecognizer,
    this.openCreateOnStart = false,
    super.key,
  });

  final OcrRecognizer? ocrRecognizer;
  final bool openCreateOnStart;

  @override
  State<PaymentSourcesPage> createState() => _PaymentSourcesPageState();
}

class _PaymentSourcesPageState extends State<PaymentSourcesPage> {
  late Future<List<PaymentSource>> _sources;
  bool _desktopEditorOpen = false;
  bool _desktopCommitting = false;
  PaymentSource? _desktopSelected;
  CardScanResult? _desktopScanned;
  int _editorRevision = 0;

  bool _isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 900;

  void _openDesktopEditor({PaymentSource? existing, CardScanResult? scanned}) {
    if (_desktopCommitting) return;
    setState(() {
      _desktopEditorOpen = true;
      _desktopSelected = existing;
      _desktopScanned = scanned;
      _editorRevision++;
    });
  }

  FinanceServices? get _finance => services.isRegistered<FinanceServices>()
      ? services<FinanceServices>()
      : null;

  @override
  void initState() {
    super.initState();
    workspaceRestoreChanges.addListener(_onWorkspaceRestored);
    _sources = _load();
    if (widget.openCreateOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _add();
      });
    }
  }

  @override
  void dispose() {
    workspaceRestoreChanges.removeListener(_onWorkspaceRestored);
    super.dispose();
  }

  void _onWorkspaceRestored() {
    if (!mounted) return;
    // A previously selected payment source or open editor may contain stale
    // values from the pre-Restore database. Reload instead of saving that
    // object back over restored rows.
    setState(() {
      _desktopEditorOpen = false;
      _desktopSelected = null;
      _desktopScanned = null;
      _editorRevision++;
      _sources = _load();
    });
  }

  Future<List<PaymentSource>> _load() async {
    final finance = _finance;
    if (finance == null) return const [];
    final result = await finance.listPaymentSources();
    return switch (result) {
      ApplicationSuccess<List<PaymentSource>>(:final value) => value,
      ApplicationFailure<List<PaymentSource>>() => throw StateError(
        'Payment sources could not be loaded.',
      ),
    };
  }

  void _refresh() {
    final reload = _load();
    setState(() {
      _sources = reload;
    });
  }

  Future<void> _add() async {
    if (_isDesktop(context)) {
      _openDesktopEditor();
    } else {
      await _edit();
    }
  }

  Future<void> _scanCard() async {
    try {
      final String? path;
      if (_isDesktop(context)) {
        final image = await files.openFile(
          acceptedTypeGroups: [
            files.XTypeGroup(
              label: context.l10n.text('receiptImages'),
              extensions: ['jpg', 'jpeg', 'png', 'heic', 'webp'],
            ),
          ],
        );
        path = image?.path;
      } else {
        final image = await ImagePicker().pickImage(source: ImageSource.camera);
        path = image?.path;
      }
      if (path == null || !mounted) return;
      final recognizer =
          widget.ocrRecognizer ??
          (services.isRegistered<OcrRecognizer>()
              ? services<OcrRecognizer>()
              : platformOcrRecognizer());
      final document = await recognizer.recognize(
        OcrRequest(
          source: OcrSource(path: path, kind: OcrSourceKind.image),
          intent: OcrIntent.paymentCard,
        ),
      );
      if (document.text.trim().isEmpty) {
        throw const FormatException('No readable card details were found.');
      }
      final result = CardTextParser.parse(document.text, document.observations);
      if (!mounted) return;
      if (_isDesktop(context)) {
        _openDesktopEditor(scanned: result);
      } else {
        await _edit(scanned: result);
      }
    } on FormatException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage(context.l10n.text('cardScanFailed'));
    }
  }

  void _showMessage(
    String message, {
    ButlerlyToastStatus status = ButlerlyToastStatus.error,
  }) {
    switch (status) {
      case ButlerlyToastStatus.success:
        ButlerlyToast.success(context, message);
      case ButlerlyToastStatus.information:
        ButlerlyToast.info(context, message);
      case ButlerlyToastStatus.warning:
        ButlerlyToast.warning(context, message);
      case ButlerlyToastStatus.error:
        ButlerlyToast.transientError(context, message);
    }
  }

  Future<void> _edit({PaymentSource? existing, CardScanResult? scanned}) async {
    final finance = _finance;
    if (finance == null) return;
    final name = TextEditingController(text: existing?.name);
    final detectedNetwork = paymentNetworkFromText(scanned?.issuer);
    final issuer = TextEditingController(
      text:
          existing?.issuer ??
          (detectedNetwork == null ? scanned?.issuer : null),
    );
    final lastFour = TextEditingController(
      text: existing?.lastFour ?? scanned?.lastFour,
    );
    final currency = TextEditingController(text: existing?.currency ?? 'USD');
    final note = TextEditingController(text: existing?.note);
    var type = existing?.type ?? scanned?.type ?? PaymentSourceType.account;
    String? network = existing?.network ?? detectedNetwork;
    final locale = Localizations.localeOf(context);
    final typeLabelsResult = await finance.loadReferenceData.labels(
      type: 'payment_source_type',
      locale: locale.languageCode == 'zh' ? 'zh-Hans' : locale.languageCode,
    );
    if (!mounted) return;
    final typeLabels =
        typeLabelsResult is ApplicationSuccess<Map<String, String>>
        ? typeLabelsResult.value
        : const <String, String>{};
    var saving = false;
    var committing = false;
    String? errorKey;
    Future<void> save(BuildContext context, StateSetter setDialogState) async {
      if (saving) return;
      final route = ModalRoute.of(context);
      setDialogState(() {
        saving = true;
        errorKey = null;
      });
      try {
        final draftName = name.text;
        if (draftName.trim().isEmpty) {
          errorKey = 'paymentSourceNameRequired';
          return;
        }
        final safeLastFour = lastFour.text.trim();
        final validLastFour = RegExp(r'^\d{4}$').hasMatch(safeLastFour);
        if ((paymentSourceRequiresLastFour(type) && !validLastFour) ||
            (safeLastFour.isNotEmpty && !validLastFour)) {
          _showMessage(
            context.l10n.text('invalidLastFour'),
            status: ButlerlyToastStatus.warning,
          );
          return;
        }
        final draft = PaymentSource(
          id:
              existing?.id ??
              PaymentSourceId(
                'source-${DateTime.now().microsecondsSinceEpoch}',
              ),
          name: draftName,
          type: type,
          displayIdentity: draftName,
          lastFour: safeLastFour.isEmpty ? null : safeLastFour,
          issuer: issuer.text.trim().isEmpty ? null : issuer.text.trim(),
          network: network,
          currency: currency.text.trim().toUpperCase(),
          note: note.text.trim().isEmpty ? null : note.text.trim(),
          status: existing?.status ?? PaymentSourceStatus.active,
        );
        if (existing != null && _samePaymentSource(existing, draft)) {
          Navigator.pop(context, false);
          return;
        }
        final listed = await _listPaymentSourcesForDuplicateCheck(finance);
        if (!context.mounted || route?.isCurrent != true) return;
        if (listed == null) {
          errorKey = 'paymentSourceDuplicateCheckFailed';
          return;
        }
        final hasDuplicate = listed.any(
          (source) =>
              source.id != existing?.id &&
              source.status == PaymentSourceStatus.active &&
              safeLastFour.isNotEmpty &&
              source.lastFour == safeLastFour &&
              source.type == draft.type &&
              (source.issuer ?? '').trim().toLowerCase() ==
                  (draft.issuer ?? '').toLowerCase(),
        );
        if (hasDuplicate) {
          final reuse = await showButlerlyBottomSheet<bool>(
            context: context,
            builder: (dialogContext) => ButlerlySheet(
              title: Text(dialogContext.l10n.text('duplicatePaymentSource')),
              content: Text(
                dialogContext.l10n.text('duplicatePaymentSourceBody'),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(dialogContext.l10n.text('useExisting')),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(dialogContext.l10n.text('createAnyway')),
                ),
              ],
            ),
          );
          if (!context.mounted || route?.isCurrent != true) return;
          if (reuse == true) Navigator.pop(context);
          if (reuse != false) return;
        }
        final guard = _PaymentSourceCommitPopEntry();
        route!.registerPopEntry(guard);
        setDialogState(() => committing = true);
        bool persisted;
        try {
          persisted =
              await finance.savePaymentSource(draft)
                  is ApplicationSuccess<PaymentSource>;
        } catch (_) {
          persisted = false;
        } finally {
          route.unregisterPopEntry(guard);
          guard.canPopNotifier.dispose();
        }
        if (persisted) {
          notifyPaymentSourceChanged();
          if (mounted) _refresh();
          if (context.mounted && route.isCurrent) {
            Navigator.pop(context, true);
          }
        } else {
          errorKey = 'paymentSourceSaveFailed';
        }
      } finally {
        if (context.mounted && route?.isActive == true) {
          setDialogState(() {
            saving = false;
            committing = false;
          });
        }
      }
    }

    final saved = await showButlerlyBottomSheet<bool>(
      context: context,
      // Flutter's drag dismissal calls pop directly, bypassing PopScope.
      enableDrag: false,
      onHandleDismiss: (context) {
        final route = ModalRoute.of(context);
        if (!committing &&
            route?.isCurrent == true &&
            route?.popDisposition == RoutePopDisposition.pop) {
          Navigator.pop(context);
        }
      },
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => ButlerlySheet(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text(
                  existing == null ? 'addPaymentSource' : 'editPaymentSource',
                ),
              ),
              if (errorKey case final key?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    context.l10n.text(key),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
          content: ExcludeFocus(
            excluding: saving,
            child: IgnorePointer(
              ignoring: saving,
              child: ButlerlyCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      inputFormatters: AppLockWorkspace.textInputFormatters(
                        context,
                      ),
                      controller: name,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('name'),
                      ),
                    ),
                    const SizedBox(height: ButlerlySpacing.small),
                    ButlerlyIssuerAutocomplete(
                      controller: issuer,
                      label: context.l10n.text('issuer'),
                    ),
                    const SizedBox(height: ButlerlySpacing.small),
                    TextField(
                      inputFormatters: AppLockWorkspace.textInputFormatters(
                        context,
                      ),
                      controller: lastFour,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('lastFour'),
                      ),
                    ),
                    const SizedBox(height: ButlerlySpacing.small),
                    TextField(
                      inputFormatters: AppLockWorkspace.textInputFormatters(
                        context,
                      ),
                      controller: currency,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('currency'),
                      ),
                    ),
                    const SizedBox(height: ButlerlySpacing.small),
                    TextField(
                      inputFormatters: AppLockWorkspace.textInputFormatters(
                        context,
                      ),
                      controller: note,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: context.l10n.text('notesOptional'),
                      ),
                    ),
                    const SizedBox(height: ButlerlySpacing.small),
                    ButlerlySelectField<PaymentSourceType>(
                      label: context.l10n.text('type'),
                      value: type,
                      entries: [
                        for (final value in PaymentSourceType.values)
                          DropdownMenuEntry(
                            value: value,
                            label:
                                typeLabels['payment_source_type.${value.name}'] ??
                                _typeLabel(context, value),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            if (value != type) network = null;
                            type = value;
                          });
                        }
                      },
                    ),
                    if (type == PaymentSourceType.card ||
                        type == PaymentSourceType.debitCard ||
                        type == PaymentSourceType.wallet) ...[
                      const SizedBox(height: ButlerlySpacing.small),
                      ButlerlySelectField<String>(
                        label: context.l10n.text(
                          type == PaymentSourceType.wallet
                              ? 'walletProvider'
                              : 'cardNetwork',
                        ),
                        value: network ?? '',
                        leadingIcon: _selectedPaymentProviderIcon(
                          type,
                          network,
                        ),
                        entries: _paymentProviderEntries(context, type),
                        onChanged: (value) => setDialogState(
                          () => network = value == '' ? null : value,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: committing
                  ? null
                  : () {
                      if (!committing) Navigator.pop(context);
                    },
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed: saving ? null : () => save(context, setDialogState),
              child: Text(context.l10n.text(committing ? 'saving' : 'save')),
            ),
          ],
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      name.dispose();
      issuer.dispose();
      lastFour.dispose();
      currency.dispose();
      note.dispose();
    });
    if (mounted && saved == true) {
      _showMessage(
        context.l10n.text(
          existing == null
              ? 'paymentSourceCreatedSuccess'
              : 'paymentSourceUpdatedSuccess',
        ),
        status: ButlerlyToastStatus.success,
      );
    }
  }

  Future<void> _openSource(PaymentSource value) async {
    if (_isDesktop(context)) {
      _openDesktopEditor(existing: value);
    } else {
      await _edit(existing: value);
    }
  }

  Widget _desktopWorkspace(List<PaymentSource> values) {
    final headers = [
      context.l10n.text('name'),
      context.l10n.text('type'),
      context.l10n.text('issuer'),
      context.l10n.text('lastFour'),
      context.l10n.text('currency'),
      context.l10n.text('status'),
    ];
    final table = Container(
      key: const ValueKey('payment-sources-outer-card'),
      decoration: BoxDecoration(
        color: context.colors.cardSurface,
        borderRadius: BorderRadius.circular(ButlerlyRadius.card),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.text('paymentSources'),
            style: ButlerlyTypography.cardTitle(
              Theme.of(context).textTheme.titleLarge ?? const TextStyle(),
            ).copyWith(color: context.colors.primaryText),
          ),
          const SizedBox(height: ButlerlySpacing.compact),
          ButlerlyDesktopInnerCard(
            child: LayoutBuilder(
              builder: (context, constraints) {
                const minimumTableWidth = 660.0;
                final content = SizedBox(
                  width: constraints.maxWidth < minimumTableWidth
                      ? minimumTableWidth
                      : constraints.maxWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          for (var index = 0; index < headers.length; index++)
                            Expanded(
                              flex: index == 0 ? 3 : 2,
                              child: Text(
                                headers[index],
                                style: ButlerlyTableTokens.headerTextStyle(
                                  context,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(
                        height: ButlerlyTableTokens.headerToRowsGap,
                      ),
                      Divider(
                        height: ButlerlyTableTokens.dividerThickness,
                        thickness: ButlerlyTableTokens.dividerThickness,
                        color: ButlerlyTableTokens.dividerColor(context),
                      ),
                      for (final source in values) ...[
                        Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: () => _openDesktopEditor(existing: source),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical:
                                    ButlerlyTableTokens.rowVerticalPadding,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Row(
                                      children: [
                                        ButlerlyPaymentSourceIcon(
                                          source: source,
                                          size: 24,
                                        ),
                                        const SizedBox(
                                          width: ButlerlySpacing.compact,
                                        ),
                                        Flexible(
                                          child: Text(
                                            paymentSourceDisplayLabel(source),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      _typeLabel(context, source.type),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(source.issuer ?? '—'),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(source.lastFour ?? '—'),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(source.currency ?? '—'),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      _statusLabel(context, source.status),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Divider(
                          height: ButlerlyTableTokens.dividerThickness,
                          thickness: ButlerlyTableTokens.dividerThickness,
                          color: ButlerlyTableTokens.dividerColor(context),
                        ),
                      ],
                    ],
                  ),
                );
                if (constraints.maxWidth >= minimumTableWidth) return content;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: content,
                );
              },
            ),
          ),
        ],
      ),
    );
    if (!_desktopEditorOpen) return table;
    return Row(
      key: const ValueKey('desktop-payment-source-workspace'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: table),
        const SizedBox(width: ButlerlySpacing.cardGap),
        Expanded(
          flex: 2,
          child: _DesktopPaymentSourceEditor(
            key: ValueKey('desktop-payment-editor-$_editorRevision'),
            finance: _finance!,
            existing: _desktopSelected,
            scanned: _desktopScanned,
            onCancel: () => setState(() => _desktopEditorOpen = false),
            onCommitChanged: (value) {
              if (mounted) setState(() => _desktopCommitting = value);
            },
            onSaved: (changed) {
              final created = _desktopSelected == null;
              setState(() => _desktopEditorOpen = false);
              if (!changed) return;
              _refresh();
              _showMessage(
                context.l10n.text(
                  created
                      ? 'paymentSourceCreatedSuccess'
                      : 'paymentSourceUpdatedSuccess',
                ),
                status: ButlerlyToastStatus.success,
              );
            },
            onError: _showMessage,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ButlerlyPage(
    title: context.l10n.text('paymentSources'),
    fullWidth: _isDesktop(context),
    actions: [
      IconButton(
        onPressed: _desktopCommitting ? null : _add,
        icon: const Icon(Icons.add_card_outlined),
        tooltip: context.l10n.text('addPaymentSource'),
      ),
      IconButton(
        onPressed: _desktopCommitting ? null : _scanCard,
        icon: const Icon(Icons.document_scanner_outlined),
        tooltip: context.l10n.text('scanCard'),
      ),
    ],
    children: [
      if (_finance == null)
        ButlerlyEmptyState(
          icon: Icons.storage_outlined,
          title: context.l10n.text('paymentSourcesUnavailable'),
          message: context.l10n.text('dataPreserved'),
        )
      else
        FutureBuilder<List<PaymentSource>>(
          future: _sources,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const ButlerlyLoadingState();
            }
            if (snapshot.hasError) {
              return ButlerlyErrorState(
                title: context.l10n.text('paymentSourcesLoadError'),
                message: context.l10n.text('paymentSourcesLoadError'),
                preserved: context.l10n.text('dataPreserved'),
                actionLabel: context.l10n.text('tryAgain'),
                onAction: _refresh,
              );
            }
            final values = snapshot.requireData;
            if (_isDesktop(context)) {
              return _desktopWorkspace(values);
            }
            if (values.isEmpty) {
              return ButlerlyEmptyState(
                icon: Icons.account_balance_wallet_outlined,
                title: context.l10n.text('noPaymentSourcesYet'),
                message: context.l10n.text('paymentSourcesBody'),
                actionLabel: context.l10n.text('addPaymentSource'),
                onAction: _add,
              );
            }
            return ButlerlyCard(
              padding: EdgeInsets.zero,
              child: ButlerlySeparatedList(
                children: values
                    .map(
                      (value) => ListTile(
                        minVerticalPadding: ButlerlySpacing.small,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: ButlerlySpacing.standard,
                          vertical: ButlerlySpacing.compact,
                        ),
                        leading: ButlerlyPaymentSourceIcon(source: value),
                        title: Text(paymentSourceDisplayLabel(value)),
                        subtitle: Text(
                          [
                            _typeLabel(context, value.type),
                            if (value.issuer != null) value.issuer!,
                            if (value.currency != null) value.currency!,
                            _statusLabel(context, value.status),
                          ].join(' · '),
                        ),
                        onTap: () => _openSource(value),
                        trailing: IconButton(
                          tooltip: context.l10n.text(
                            value.status == PaymentSourceStatus.active
                                ? 'archivePaymentSource'
                                : 'reactivatePaymentSource',
                          ),
                          icon: Icon(
                            value.status == PaymentSourceStatus.active
                                ? Icons.archive_outlined
                                : Icons.unarchive_outlined,
                          ),
                          onPressed: () async {
                            if (value.status == PaymentSourceStatus.active) {
                              final result = await _finance!
                                  .archivePaymentSource(value.id.value);
                              if (result is ApplicationSuccess<PaymentSource>) {
                                notifyPaymentSourceChanged();
                              }
                              if (!context.mounted) return;
                              if (result is ApplicationFailure<PaymentSource>) {
                                ButlerlyToast.transientError(
                                  context,
                                  context.l10n.text(
                                    'paymentSourceArchiveFailed',
                                  ),
                                );
                                return;
                              }
                            } else {
                              final result = await _finance!.savePaymentSource(
                                PaymentSource(
                                  id: value.id,
                                  name: value.name,
                                  type: value.type,
                                  status: PaymentSourceStatus.active,
                                  displayIdentity: value.displayIdentity,
                                  lastFour: value.lastFour,
                                  issuer: value.issuer,
                                  network: value.network,
                                  currency: value.currency,
                                  note: value.note,
                                ),
                              );
                              if (result
                                  is! ApplicationSuccess<PaymentSource>) {
                                if (context.mounted) {
                                  _showMessage(
                                    context.l10n.text(
                                      'paymentSourceSaveFailed',
                                    ),
                                  );
                                }
                                return;
                              }
                              notifyPaymentSourceChanged();
                            }
                            if (context.mounted) {
                              _refresh();
                              _showMessage(
                                context.l10n.text(
                                  value.status == PaymentSourceStatus.active
                                      ? 'paymentSourceArchivedSuccess'
                                      : 'paymentSourceReactivatedSuccess',
                                ),
                                status: ButlerlyToastStatus.success,
                              );
                            }
                          },
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            );
          },
        ),
    ],
  );
}

class _PaymentSourceCommitPopEntry extends PopEntry<Object?> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(false);
}

class _DesktopPaymentSourceEditor extends StatefulWidget {
  const _DesktopPaymentSourceEditor({
    required this.finance,
    required this.existing,
    required this.scanned,
    required this.onCancel,
    required this.onCommitChanged,
    required this.onSaved,
    required this.onError,
    super.key,
  });

  final FinanceServices finance;
  final PaymentSource? existing;
  final CardScanResult? scanned;
  final VoidCallback onCancel;
  final ValueChanged<bool> onCommitChanged;
  final ValueChanged<bool> onSaved;
  final ValueChanged<String> onError;

  @override
  State<_DesktopPaymentSourceEditor> createState() =>
      _DesktopPaymentSourceEditorState();
}

class _DesktopPaymentSourceEditorState
    extends State<_DesktopPaymentSourceEditor> {
  late final TextEditingController _name;
  late final TextEditingController _issuer;
  late final TextEditingController _lastFour;
  late final TextEditingController _currency;
  late final TextEditingController _note;
  late PaymentSourceType _type;
  String? _network;
  bool _saving = false;
  bool _committing = false;
  bool _cancelled = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final scanned = widget.scanned;
    final detectedNetwork = paymentNetworkFromText(scanned?.issuer);
    _name = TextEditingController(text: existing?.name);
    _issuer = TextEditingController(
      text:
          existing?.issuer ??
          (detectedNetwork == null ? scanned?.issuer : null),
    );
    _lastFour = TextEditingController(
      text: existing?.lastFour ?? scanned?.lastFour,
    );
    _currency = TextEditingController(text: existing?.currency ?? 'USD');
    _note = TextEditingController(text: existing?.note);
    _type = existing?.type ?? scanned?.type ?? PaymentSourceType.account;
    _network = existing?.network ?? detectedNetwork;
    _active =
        existing?.status == null ||
        existing!.status == PaymentSourceStatus.active;
  }

  @override
  void dispose() {
    _name.dispose();
    _issuer.dispose();
    _lastFour.dispose();
    _currency.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final route = ModalRoute.of(context);
    final safeLastFour = _lastFour.text.trim();
    final validLastFour = RegExp(r'^\d{4}$').hasMatch(safeLastFour);
    if ((paymentSourceRequiresLastFour(_type) && !validLastFour) ||
        (safeLastFour.isNotEmpty && !validLastFour)) {
      widget.onError(context.l10n.text('invalidLastFour'));
      return;
    }
    if (_name.text.trim().isEmpty) {
      widget.onError(context.l10n.text('paymentSourceNameRequired'));
      return;
    }
    final draft = PaymentSource(
      id:
          widget.existing?.id ??
          PaymentSourceId('source-${DateTime.now().microsecondsSinceEpoch}'),
      name: _name.text,
      type: _type,
      displayIdentity: _name.text,
      lastFour: safeLastFour.isEmpty ? null : safeLastFour,
      issuer: _issuer.text.trim().isEmpty ? null : _issuer.text.trim(),
      network: _network,
      currency: _currency.text.trim().toUpperCase(),
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      status: _active
          ? PaymentSourceStatus.active
          : PaymentSourceStatus.archived,
    );
    final existing = widget.existing;
    if (existing != null && _samePaymentSource(existing, draft)) {
      widget.onSaved(false);
      return;
    }
    setState(() => _saving = true);
    try {
      final listed = await _listPaymentSourcesForDuplicateCheck(widget.finance);
      if (!mounted || _cancelled || route?.isCurrent == false) return;
      if (listed == null) {
        widget.onError(context.l10n.text('paymentSourceDuplicateCheckFailed'));
        return;
      }
      final hasDuplicate = listed.any(
        (source) =>
            source.id != widget.existing?.id &&
            source.status == PaymentSourceStatus.active &&
            safeLastFour.isNotEmpty &&
            source.lastFour == safeLastFour &&
            source.type == _type &&
            (source.issuer ?? '').trim().toLowerCase() ==
                _issuer.text.trim().toLowerCase(),
      );
      if (hasDuplicate) {
        final createAnyway = await showButlerlyConfirmationSheet(
          context: context,
          title: context.l10n.text('duplicatePaymentSource'),
          message: context.l10n.text('duplicatePaymentSourceBody'),
          cancelLabel: context.l10n.text('useExisting'),
          confirmLabel: context.l10n.text('createAnyway'),
        );
        if (!mounted ||
            _cancelled ||
            route?.isCurrent == false ||
            createAnyway != true) {
          return;
        }
      }
      setState(() => _committing = true);
      final onCommitChanged = widget.onCommitChanged;
      onCommitChanged(true);
      try {
        final result = await widget.finance.savePaymentSource(draft);
        if (result is ApplicationSuccess<PaymentSource>) {
          notifyPaymentSourceChanged();
          if (mounted) widget.onSaved(true);
        } else if (mounted) {
          widget.onError(context.l10n.text('paymentSourceSaveFailed'));
        }
      } finally {
        onCommitChanged(false);
      }
    } catch (_) {
      if (mounted) widget.onError(context.l10n.text('paymentSourceSaveFailed'));
    } finally {
      if (mounted && !_cancelled) {
        setState(() {
          _saving = false;
          _committing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: ButlerlySpacing.small);
    return ButlerlyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.text(
              widget.existing == null
                  ? 'addPaymentSource'
                  : 'editPaymentSource',
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: ButlerlySpacing.small),
          ExcludeFocus(
            excluding: _saving,
            child: IgnorePointer(
              ignoring: _saving,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    controller: _name,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('name'),
                    ),
                  ),
                  gap,
                  ButlerlyIssuerAutocomplete(
                    controller: _issuer,
                    label: context.l10n.text('issuer'),
                  ),
                  gap,
                  TextField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    controller: _lastFour,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('lastFour'),
                    ),
                  ),
                  gap,
                  TextField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    controller: _currency,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('currency'),
                    ),
                  ),
                  gap,
                  TextField(
                    inputFormatters: AppLockWorkspace.textInputFormatters(
                      context,
                    ),
                    controller: _note,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: context.l10n.text('notesOptional'),
                    ),
                  ),
                  gap,
                  ButlerlySelectField<PaymentSourceType>(
                    label: context.l10n.text('type'),
                    value: _type,
                    entries: [
                      for (final type in PaymentSourceType.values)
                        DropdownMenuEntry(
                          value: type,
                          label: _typeLabel(context, type),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          if (_type != value) _network = null;
                          _type = value;
                        });
                      }
                    },
                  ),
                  if (_type == PaymentSourceType.card ||
                      _type == PaymentSourceType.debitCard ||
                      _type == PaymentSourceType.wallet) ...[
                    gap,
                    ButlerlySelectField<String>(
                      label: context.l10n.text(
                        _type == PaymentSourceType.wallet
                            ? 'walletProvider'
                            : 'cardNetwork',
                      ),
                      value: _network ?? '',
                      leadingIcon: _selectedPaymentProviderIcon(
                        _type,
                        _network,
                      ),
                      entries: _paymentProviderEntries(context, _type),
                      onChanged: (value) =>
                          setState(() => _network = value == '' ? null : value),
                    ),
                  ],
                  const SizedBox(height: ButlerlySpacing.small),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.l10n.text('paymentSourceStatusActive')),
                    value: _active,
                    onChanged: (value) => setState(() => _active = value),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.small),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ButlerlyCancelButton(
                onPressed: _committing
                    ? null
                    : () {
                        if (_committing) return;
                        _cancelled = true;
                        widget.onCancel();
                      },
                child: Text(context.l10n.text('cancel')),
              ),
              const SizedBox(width: ButlerlySpacing.compact),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(context.l10n.text(_committing ? 'saving' : 'save')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Use the same branded options on compact and desktop payment-source forms.
List<DropdownMenuEntry<String>> _paymentProviderEntries(
  BuildContext context,
  PaymentSourceType type,
) => [
  DropdownMenuEntry(value: '', label: context.l10n.text('notSet')),
  for (final entry
      in (type == PaymentSourceType.wallet
              ? walletPaymentProviderLabels
              : cardPaymentNetworkLabels)
          .entries)
    DropdownMenuEntry(
      value: entry.key,
      label: switch (entry.key) {
        'alipay' => context.l10n.text('alipayBrand'),
        'wechatPay' => context.l10n.text('wechatPayBrand'),
        _ => entry.value,
      },
      leadingIcon: ButlerlyPaymentMarkIcon(mark: entry.key, size: 24),
    ),
];

Widget? _selectedPaymentProviderIcon(PaymentSourceType type, String? network) {
  if (network == null) return null;
  final supported = type == PaymentSourceType.wallet
      ? walletPaymentProviderLabels.containsKey(network)
      : cardPaymentNetworkLabels.containsKey(network);
  return supported ? ButlerlyPaymentMarkIcon(mark: network, size: 24) : null;
}

String _typeLabel(BuildContext context, PaymentSourceType value) =>
    context.l10n.text('paymentSourceType${_enumSuffix(value.name)}');

String _statusLabel(BuildContext context, PaymentSourceStatus value) =>
    context.l10n.text('paymentSourceStatus${_enumSuffix(value.name)}');

String _enumSuffix(String value) =>
    '${value[0].toUpperCase()}${value.substring(1)}';
