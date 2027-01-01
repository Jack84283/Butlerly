import 'dart:async';

import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/core/evidence/evidence_mutation_lock.dart';
import 'package:butlerly/core/evidence/local_evidence_store.dart';
import 'package:butlerly/core/evidence/platform_ocr_recognizer.dart';
import 'package:butlerly/core/evidence/statement_extractor.dart';
import 'package:butlerly/core/evidence/statement_source_matcher.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_panel_footer.dart';
import 'package:butlerly/design_system/components/butlerly_desktop_table_body.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_responsive_body.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_inner_card.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:butlerly/features/desktop/presentation/desktop_transaction_detail_split_view.dart';
import 'package:butlerly/features/foundation/presentation/payment_source_display.dart';
import 'package:butlerly/features/foundation/presentation/reconciliation_labels.dart';
import 'package:butlerly/features/foundation/presentation/statement_labels.dart';
import 'package:butlerly/features/foundation/presentation/transaction_change_notifier.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/features/foundation/presentation/transaction_row.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

sealed class StatementReconciliationDecision {
  const StatementReconciliationDecision();
}

final class LinkStatementReconciliation
    extends StatementReconciliationDecision {
  const LinkStatementReconciliation(this.transactionId);
  final String transactionId;
}

final class CreateStatementSeparately extends StatementReconciliationDecision {
  const CreateStatementSeparately();
}

final class CancelStatementReconciliation
    extends StatementReconciliationDecision {
  const CancelStatementReconciliation();
}

XTypeGroup statementFileTypeGroupForPlatform(TargetPlatform platform) {
  if (platform == TargetPlatform.iOS) {
    return const XTypeGroup(
      label: 'Statement',
      uniformTypeIdentifiers: ['com.adobe.pdf', 'public.image'],
    );
  }
  return const XTypeGroup(
    label: 'Statement',
    extensions: ['jpg', 'jpeg', 'png', 'heic', 'heif'],
  );
}

@visibleForTesting
String statementImportReviewRoute(StatementImportSummary summary) {
  if (summary.possibleDuplicates > 0) {
    return '/review?view=duplicates';
  }
  return '/review?view=needsReview';
}

ButlerlyToastHandle? _showTransientStatementMessage(
  BuildContext context,
  String message, {
  required ButlerlyToastStatus status,
  Future<void> Function()? retryAction,
}) {
  final actionLabel = retryAction == null ? null : context.l10n.text('retry');
  final duration = retryAction == null
      ? ButlerlyToast.transientDuration
      : const Duration(seconds: 4);
  if (retryAction != null) {
    return ButlerlyToast.ownedTransient(
      context,
      message,
      status: status,
      duration: duration,
      actionLabel: actionLabel,
      onAction: () {
        if (!context.mounted) return;
        unawaited(retryAction());
      },
    );
  }
  switch (status) {
    case ButlerlyToastStatus.success:
      ButlerlyToast.success(context, message, duration: duration);
    case ButlerlyToastStatus.information:
      ButlerlyToast.info(context, message, duration: duration);
    case ButlerlyToastStatus.warning:
      ButlerlyToast.warning(context, message, duration: duration);
    case ButlerlyToastStatus.error:
      ButlerlyToast.transientError(context, message, duration: duration);
  }
  return null;
}

class CaptureRecoveryActions extends StatelessWidget {
  const CaptureRecoveryActions({
    required this.fileName,
    required this.onRepair,
    required this.onDismiss,
    super.key,
  });

  final String fileName;
  final VoidCallback onRepair;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    if (!fileName.endsWith('.json')) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          onPressed: onRepair,
          child: Text(context.l10n.text('captureRecoveryRepair')),
        ),
        TextButton(
          onPressed: onDismiss,
          child: Text(context.l10n.text('captureRecoveryDismiss')),
        ),
      ],
    );
  }
}

class StatementCapturePage extends StatefulWidget {
  const StatementCapturePage({
    this.pickImage,
    this.pickFile,
    this.ocrRecognizer,
    this.initialStatementId,
    this.loadInitialData,
    super.key,
  });

  final Future<XFile?> Function(ImageSource source)? pickImage;
  final Future<XFile?> Function()? pickFile;
  final OcrRecognizer? ocrRecognizer;
  final String? initialStatementId;
  final Future<void> Function()? loadInitialData;
  @override
  State<StatementCapturePage> createState() => _StatementCapturePageState();
}

Future<String?> _statementCurrencyInputValue(String? existing) async {
  final code = existing?.trim().toUpperCase();
  if (code != null && RegExp(r'^[A-Z]{3}$').hasMatch(code)) return code;
  if (!services.isRegistered<FinanceServices>()) return null;
  final result = await services<FinanceServices>().loadUserPreference();
  return switch (result) {
    ApplicationSuccess<UserPreference?>(:final value) =>
      value?.baseCurrency.value,
    ApplicationFailure<UserPreference?>() => null,
  };
}

String _statementStatusLabel(BuildContext context, String? statusKey) {
  if (statusKey == null || statusKey.trim().isEmpty) return '';
  return switch (statusKey) {
    'statementNoText' => context.l10n.text('statementNoText'),
    'statementNoRows' => context.l10n.text('statementNoRows'),
    'statementUnresolvedEvidence' => context.l10n.text(
      'statementUnresolvedEvidence',
    ),
    'statementProcessingFailed' => context.l10n.text(
      'statementProcessingFailed',
    ),
    _ => context.l10n.text('needsReview'),
  };
}

String? _statementReconciliationKey(StatementExtraction? extraction) =>
    switch (extraction?.reconciliation?.status) {
      StatementReconciliationStatus.matched => 'statementReconciliationMatched',
      StatementReconciliationStatus.mismatch =>
        'statementReconciliationMismatch',
      StatementReconciliationStatus.insufficientInformation =>
        'statementReconciliationInsufficient',
      null => null,
    };

String _statementRowStatusLabel(
  BuildContext context,
  StatementRowStatus status,
) => switch (status) {
  StatementRowStatus.pending => context.l10n.text('statementInProgress'),
  StatementRowStatus.unresolved => context.l10n.text('statementNeedsReview'),
  StatementRowStatus.deferred => context.l10n.text('reviewLater'),
  StatementRowStatus.skipped => context.l10n.text('statementSkipped'),
  StatementRowStatus.saved => context.l10n.text('statementSaved'),
  StatementRowStatus.linked => context.l10n.text('statementLinked'),
  StatementRowStatus.settled => context.l10n.text('statementPaymentSettled'),
};

String _paymentSourceTypeLabel(BuildContext context, PaymentSourceType type) =>
    switch (type) {
      PaymentSourceType.account => context.l10n.text(
        'paymentSourceTypeAccount',
      ),
      PaymentSourceType.card => context.l10n.text('paymentSourceTypeCard'),
      PaymentSourceType.debitCard => context.l10n.text(
        'paymentSourceTypeDebitCard',
      ),
      PaymentSourceType.cash => context.l10n.text('paymentSourceTypeCash'),
      PaymentSourceType.wallet => context.l10n.text('paymentSourceTypeWallet'),
      PaymentSourceType.other => context.l10n.text('paymentSourceTypeOther'),
    };

String _statementDirectionLabel(BuildContext context, String? direction) =>
    switch (direction) {
      'income' => context.l10n.text('income'),
      'expense' => context.l10n.text('expense'),
      'transfer' => context.l10n.text('paymentSettlement'),
      'refund' => context.l10n.text('refund'),
      'adjustment' => context.l10n.text('adjustment'),
      _ => context.l10n.text('directionNeedsReview'),
    };

class _StatementCapturePageState extends State<StatementCapturePage> {
  final _rowsText = TextEditingController();
  List<FinancialStatement> _statements = const [];
  List<PaymentSource> _sources = const [];
  bool _busy = false;
  String? _selectedStatementId;
  _StatementPanelData? _panelData;
  final _imagePicker = ImagePicker();
  final _debugDiagnostics = <String, String>{};
  PreservedEvidenceSource? _preserved;
  String? _pendingStatementId;
  PreservedEvidenceSource? _retrySourceOverride;
  List<PendingGenericCapture> _pendingGenericRecoveries = const [];
  List<PendingCaptureJournalIssue> _pendingRecoveryIssues = const [];
  ButlerlyToastHandle? _ownedActionToast;
  StatementServices get statement =>
      services<FinanceServices>().statementServices!;

  @override
  void initState() {
    super.initState();
    final initialLoad = widget.loadInitialData?.call() ?? _reload();
    initialLoad.then((_) {
      final statementId = widget.initialStatementId;
      if (!mounted || statementId == null) return;
      final item = _statements
          .where((value) => value.id == statementId)
          .firstOrNull;
      if (item != null) _open(item);
    });
  }

  @override
  void dispose() {
    _ownedActionToast?.dismissAfterFrame();
    // A failed capture remains owned by the pending journal after the page is
    // no longer busy. Navigation or process termination must not turn a
    // recoverable source into an unclaimed orphan; successful completion or
    // the explicit statement-delete flow is responsible for cleanup.
    final preserveForRecovery =
        _busy || _pendingStatementId != null || _preserved != null;
    if (_preserved != null && !preserveForRecovery) {
      unawaited(services<LocalEvidenceStore>().discardPreserved(_preserved!));
    }
    final pendingStatementId = _pendingStatementId;
    if (pendingStatementId != null && !preserveForRecovery) {
      unawaited(
        services<LocalEvidenceStore>().completePendingStatementCapture(
          pendingStatementId,
        ),
      );
    }
    _rowsText.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    // Recover typed statement journals before reloading the visible list.
    // This keeps a source interrupted by a disposed route recoverable in the
    // current session instead of waiting for a full process restart.
    try {
      await services<LocalEvidenceStore>().recoverPendingStatementCaptures();
    } catch (_) {
      // The journal remains available to the diagnostics card below.
    }
    final results = await Future.wait([
      statement.list(),
      TransactionMasterDataProvider(services<FinanceServices>()).load(),
    ]);
    if (!mounted) return;
    setState(() {
      if (results[0] case ApplicationSuccess<List<FinancialStatement>>(
        value: final v,
      )) {
        _statements = v;
      }
      if (results[1] case final TransactionMasterDataSnapshot v) {
        _sources = v.paymentSources;
      }
    });
    await _loadPendingGenericRecovery();
  }

  Future<void> _loadPendingGenericRecovery() async {
    try {
      final store = services<LocalEvidenceStore>();
      final pending = (await store.listPendingGenericCaptures())
          .where(
            (capture) =>
                capture.captureKind == null ||
                capture.captureKind == 'statement',
          )
          .toList(growable: false);
      final issues = await store.listPendingCaptureJournalIssues();
      final unavailable = await store.listUnavailableStatementEvidence();
      if (!mounted) return;
      final historicalIssues = unavailable
          .map(
            (id) => PendingCaptureJournalIssue(
              fileName: 'statement-$id',
              messageKey: 'statementHistoricalEvidenceUnavailable',
            ),
          )
          .toList(growable: false);
      setState(() {
        _pendingGenericRecoveries = pending;
        _pendingRecoveryIssues = [...issues, ...historicalIssues];
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _pendingRecoveryIssues = const [
            PendingCaptureJournalIssue(
              fileName: 'pending-capture-scan',
              messageKey: 'captureRecoveryJournalIssue',
            ),
          ],
        );
      }
    }
  }

  Future<void> _discardPendingGenericRecovery(
    PendingGenericCapture pending,
  ) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    if (!authorized()) return;
    try {
      final discarded = await services<LocalEvidenceStore>()
          .discardPendingGenericCapture(pending.source, authorize: authorized);
      if (discarded && mounted) {
        _message(
          context.l10n.text('statementRecoveryDiscarded'),
          status: ButlerlyToastStatus.success,
        );
        await _loadPendingGenericRecovery();
      } else if (mounted) {
        _message(
          context.l10n.text('statementRecoveryWarning'),
          status: ButlerlyToastStatus.warning,
        );
        await _loadPendingGenericRecovery();
      }
    } on WorkspaceActionInterrupted {
      // The queued recovery command lost authorization before starting.
    } catch (_) {
      if (mounted) {
        _message(context.l10n.text('statementProcessingFailed'));
      }
    }
  }

  Future<void> _repairPendingRecoveryIssue(String fileName) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    if (!authorized()) return;
    try {
      final resolution = await services<LocalEvidenceStore>()
          .resolvePendingCaptureJournalIssue(
            fileName,
            captureKind: 'statement',
            authorize: authorized,
          );
      if (!mounted) return;
      final messageKey = switch (resolution) {
        PendingCaptureJournalResolution.repaired => 'captureRecoveryRepaired',
        PendingCaptureJournalResolution.dismissed => 'captureRecoveryDismissed',
        PendingCaptureJournalResolution.unavailable =>
          'captureRecoveryRepairUnavailable',
      };
      _message(
        context.l10n.text(messageKey),
        status: resolution == PendingCaptureJournalResolution.unavailable
            ? ButlerlyToastStatus.warning
            : ButlerlyToastStatus.success,
      );
      await _loadPendingGenericRecovery();
    } on WorkspaceActionInterrupted {
      // The queued recovery command lost authorization before starting.
    } catch (_) {
      if (mounted) {
        _message(context.l10n.text('captureRecoveryRepairUnavailable'));
      }
    }
  }

  Future<void> _dismissPendingRecoveryIssue(String fileName) async {
    final authorized = AppLockWorkspace.authorizeCommand(context);
    if (!authorized()) return;
    final l10n = context.l10n;
    final confirmed = await showButlerlyConfirmationSheet(
      context: context,
      title: l10n.text('captureRecoveryDismissTitle'),
      message: l10n.text('captureRecoveryDismissBody'),
      cancelLabel: l10n.text('cancel'),
      confirmLabel: l10n.text('captureRecoveryDismiss'),
      destructive: true,
    );
    if (confirmed != true || !mounted || !authorized()) return;
    try {
      final resolution = await services<LocalEvidenceStore>()
          .dismissPendingCaptureJournalIssue(
            fileName,
            captureKind: 'statement',
            authorize: authorized,
          );
      if (!mounted) return;
      _message(
        context.l10n.text(switch (resolution) {
          PendingCaptureJournalResolution.dismissed =>
            'captureRecoveryDismissed',
          _ => 'captureRecoveryRepairUnavailable',
        }),
      );
      await _loadPendingGenericRecovery();
    } on WorkspaceActionInterrupted {
      // The queued dismissal lost authorization before it started.
    } catch (_) {
      if (mounted) {
        _message(context.l10n.text('captureRecoveryRepairUnavailable'));
      }
    }
  }

  Future<void> _captureImage(ImageSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file =
          await (widget.pickImage?.call(source) ??
              _imagePicker.pickImage(
                source: source,
                imageQuality: 100,
                requestFullMetadata: false,
              ));
      if (file == null || !mounted) return;
      await _ingest(file);
    } catch (_) {
      if (mounted) {
        _message(context.l10n.text('statementCaptureFailed'));
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _selectExistingFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final group = statementFileTypeGroupForPlatform(defaultTargetPlatform);
      final file =
          await (widget.pickFile?.call() ??
              openFile(acceptedTypeGroups: [group]));
      if (file == null || !mounted) return;
      await _ingest(file);
    } catch (_) {
      if (mounted) {
        _message(context.l10n.text('statementCaptureFailed'));
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<bool> _ingest(XFile file) async {
    try {
      final created = await _ingestUnlocked(file);
      if (created && mounted) {
        _rowsText.clear();
        // Refresh after releasing the source-mutation gate. This keeps the
        // capture transaction serialized with financial calculations without
        // making unrelated read callers wait for UI reload work.
        await _reload();
      }
      return created;
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Butlerly statement capture failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (mounted) {
        _message(context.l10n.text('statementProcessingFailed'));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<T> _runCaptureExclusive<T>(Future<T> Function() operation) {
    final gate = services<FinanceServices>().consistencyGate;
    return gate == null ? operation() : gate.runExclusive(operation);
  }

  Future<T> _runFinancialEvidenceMutation<T>(Future<T> Function() operation) {
    final gate = services<FinanceServices>().consistencyGate;
    Future<T> locked() => EvidenceMutationLock.runExclusive(operation);
    return gate == null ? locked() : gate.runExclusive(locked);
  }

  Future<bool> _ingestUnlocked(XFile file) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    PreservedEvidenceSource? preserved;
    EvidenceItem? publishedEvidence;
    String? publishedStatementId;
    try {
      final store = services<LocalEvidenceStore>();
      preserved = await store.preserve(file, captureKind: 'statement');
      // Keep the source reference even if the route is disposed while the
      // asynchronous capture is between filesystem operations. The pending
      // statement journal below is the durable recovery boundary.
      _preserved = preserved;
      if (!mounted) {
        final now = DateTime.now().toUtc();
        final id = 'statement-${now.microsecondsSinceEpoch}';
        _pendingStatementId = id;
        await store.preparePendingStatementCapture(
          statementId: id,
          source: preserved,
          originalFilename: file.name,
          createdAt: now,
        );
        return false;
      }
      final now = DateTime.now().toUtc();
      final id = 'statement-${now.microsecondsSinceEpoch}';
      _pendingStatementId = id;
      final plannedEvidence = await store.preparePendingStatementCapture(
        statementId: id,
        source: preserved,
        originalFilename: file.name,
        createdAt: now,
      );
      final fingerprint = preserved.sourceFingerprint;
      if (fingerprint != null) {
        final existing = await store.findStatementBySourceFingerprint(
          fingerprint,
        );
        if (existing != null) {
          await store.discardPreserved(preserved);
          _preserved = null;
          if (await store.completePendingStatementCapture(id)) {
            _pendingStatementId = null;
          }
          _message(
            l10n.text('statementAlreadyImported'),
            status: ButlerlyToastStatus.information,
          );
          return false;
        }
      }
      StatementExtraction? extraction;
      try {
        final localFile = await store.fileForPreserved(preserved);
        if (localFile != null) {
          extraction = await _extractStatement(localFile.path);
          if (!mounted) return false;
        }
      } on Object {
        // The original is still retained so unreadable statements can be fixed.
        if (kDebugMode) {
          debugPrint(
            'Butlerly statement OCR: Outcome: technicalOcrFailure; '
            'Failure stage: capturePipeline',
          );
        }
      }
      final matchedSource = extraction == null
          ? null
          : _sourceForExtraction(extraction.context);
      final rows = extraction == null
          ? <StatementRow>[]
          : _extractedRows(id, extraction.rows, now, matchedSource?.id.value);
      if (!mounted) return false;
      return await _runCaptureExclusive(() async {
        if (!mounted) return false;
        // The initial check avoids unnecessary OCR work, but only this final
        // check is authoritative: another capture may have committed the same
        // source while this one was recognizing it.
        if (fingerprint != null) {
          final existingAtCommit = await store.findStatementBySourceFingerprint(
            fingerprint,
          );
          if (existingAtCommit != null) {
            await store.discardPreserved(preserved!);
            _preserved = null;
            if (await store.completePendingStatementCapture(id)) {
              _pendingStatementId = null;
            }
            _message(
              l10n.text('statementAlreadyImported'),
              status: ButlerlyToastStatus.information,
            );
            return false;
          }
        }
        final evidence = await store.storePreservedStatement(
          preserved!,
          pendingStatementId: id,
          pendingOriginalFilename: file.name,
          pendingCreatedAt: now,
          planned: plannedEvidence,
        );
        if (evidence == null) {
          _message(
            l10n.text('statementCouldNotBeStored'),
            retrySource: preserved,
          );
          return false;
        }
        publishedEvidence = evidence;
        publishedStatementId = id;
        if (kDebugMode) {
          final summary =
              extraction?.debugSummary ??
              'Outcome: technicalOcrFailure\nFailure stage: capturePipeline';
          _debugDiagnostics[id] = summary;
          debugPrint('Butlerly statement OCR\n$summary');
        }
        String? rawTextReference;
        if (extraction != null && extraction.rawText.isNotEmpty) {
          final storedText = await services<FinanceServices>().saveExtraction(
            Extraction(
              id: ExtractionId('$id-ocr'),
              evidenceId: evidence.id,
              values: {
                'rawText': extraction.rawText,
                if (extraction.reconciliation case final reconciliation?)
                  ...reconciliation.toEvidence(),
              },
              provenance: Provenance(
                id: ProvenanceId('$id-ocr-provenance'),
                sourceType: ProvenanceSourceType.scan,
                capturedAt: now,
                sourceId: evidence.id.value,
                originalRepresentation: 'On-device statement OCR',
              ),
              createdAt: now,
            ),
          );
          if (storedText is ApplicationSuccess<Extraction>) {
            rawTextReference = evidence.id.value;
          }
        }
        final result = await statement.create(
          FinancialStatement(
            id: id,
            evidenceId: evidence.id.value,
            paymentSourceId: matchedSource?.id.value,
            status: matchedSource == null
                ? StatementStatus.needsSource
                : StatementStatus.ready,
            institution: extraction?.institution,
            maskedAccountIdentifier: extraction?.maskedAccountIdentifier,
            periodStart: extraction?.context.periodStart,
            periodEnd: extraction?.context.periodEnd,
            currency: extraction?.context.defaultCurrency,
            originalFilename: file.name,
            rawTextReference: rawTextReference,
            createdAt: now,
            updatedAt: now,
            extractionMessage:
                _statementReconciliationKey(extraction) ??
                (rows.isNotEmpty
                    ? extraction!.rows.any((row) => row.isUnresolved)
                          ? 'statementUnresolvedEvidence'
                          : null
                    : extraction == null
                    ? 'statementProcessingFailed'
                    : switch (extraction.outcome) {
                        StatementExtractionOutcome.noText => 'statementNoText',
                        StatementExtractionOutcome.textWithoutCandidates =>
                          'statementNoRows',
                        StatementExtractionOutcome.unresolvedEvidence =>
                          'statementUnresolvedEvidence',
                        StatementExtractionOutcome.reconstructedCandidates =>
                          'statementNoRows',
                        StatementExtractionOutcome.technicalOcrFailure =>
                          'statementProcessingFailed',
                      }),
          ),
          rows,
        );
        if (result is! ApplicationSuccess<void>) {
          var retainedForRetry = false;
          try {
            retainedForRetry = await store
                .rollbackPendingStatementCaptureForRetry(
                  statementId: id,
                  source: preserved!,
                  evidence: evidence,
                );
          } catch (_) {
            // Leave the durable statement journal for startup recovery when
            // the rollback itself cannot complete.
          }
          if (retainedForRetry) {
            _preserved = preserved;
            _pendingStatementId = id;
            _message(
              l10n.text('statementCouldNotBeCreated'),
              retrySource: preserved,
            );
            return false;
          }
          final recovered = await store.recoverPendingStatementCaptures();
          if (kDebugMode && result is ApplicationFailure<void>) {
            debugPrint(
              'Butlerly statement create failed: operation='
              '${result.failure.operation}; code=${result.failure.code}; '
              'detail=${result.failure.detail ?? 'none'}; rows=${rows.length}',
            );
          }
          _message(
            l10n.text('statementCouldNotBeCreated'),
            retrySource: recovered > 0 ? null : preserved,
          );
          return recovered > 0;
        }
        _preserved = null;
        publishedEvidence = null;
        publishedStatementId = null;
        if (await store.completePendingStatementCapture(id)) {
          _pendingStatementId = null;
        }
        return true;
      });
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Butlerly statement capture failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (publishedEvidence != null &&
          publishedStatementId != null &&
          preserved != null) {
        try {
          final retained = await services<LocalEvidenceStore>()
              .rollbackPendingStatementCaptureForRetry(
                statementId: publishedStatementId!,
                source: preserved,
                evidence: publishedEvidence!,
              );
          if (retained) {
            _preserved = preserved;
            _pendingStatementId = publishedStatementId;
          }
        } catch (_) {
          // Keep the durable journal for startup recovery when rollback fails.
        }
      }
      _message(
        l10n.text('statementProcessingFailed'),
        retrySource: _retrySourceOverride ?? preserved,
      );
      await _loadPendingGenericRecovery();
      return false;
    }
  }

  Future<StatementExtraction> _extractStatement(String filePath) async {
    final extractor = LocalStatementExtractor(
      recognizer:
          widget.ocrRecognizer ??
          (services.isRegistered<OcrRecognizer>()
              ? services<OcrRecognizer>()
              : platformOcrRecognizer()),
    );
    final first = await extractor.extract(
      filePath,
      matchedSource: _sourceForExtraction,
    );
    if (!mounted) return first;
    final correction = await _confirmExtractionContext(first);
    if (correction == null || !mounted) return first;
    final updated = await extractor.extract(
      filePath,
      confirmedYear: correction.year,
      confirmedCurrency: correction.currency,
      matchedSource: _sourceForExtraction,
    );
    return updated.rows.isEmpty ? first : updated;
  }

  PaymentSource? _sourceForExtraction(StatementExtractionContext value) =>
      confidentlyMatchStatementSource(
        maskedAccountIdentifier: value.maskedAccountIdentifier,
        institution: value.institution,
        sources: value.isCreditCard
            ? _sources.where((source) => source.type == PaymentSourceType.card)
            : _sources,
      );

  Future<({int? year, String? currency})?> _confirmExtractionContext(
    StatementExtraction extraction,
  ) async {
    final facts = extraction.context;
    if (!facts.isCreditCard || extraction.reconciliation == null) return null;
    final needsYear =
        facts.periodStart == null &&
        facts.statementYear != null &&
        extraction.rows.any(
          (row) =>
              row.unresolvedReason == StatementUnresolvedReason.unresolvedDate,
        );
    final needsCurrency = facts.defaultCurrency == null;
    if (!needsYear && !needsCurrency) return null;
    var year = needsYear ? facts.statementYear : null;
    var invalidYear = false;
    final initialCurrency = needsCurrency
        ? await _statementCurrencyInputValue(facts.defaultCurrency)
        : null;
    if (!mounted) return null;
    var currency = initialCurrency;
    var invalidCurrency = false;
    return showButlerlyBottomSheet<({int? year, String? currency})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => ButlerlySheet(
          title: Text(context.l10n.text('statementConfirmExtractionContext')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (needsYear)
                TextFormField(
                  inputFormatters: AppLockWorkspace.textInputFormatters(
                    context,
                  ),
                  initialValue: year?.toString(),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('statementYear'),
                  ),
                  onChanged: (text) => setDialogState(() {
                    final input = text.trim();
                    final parsed = int.tryParse(input);
                    year = parsed != null && parsed >= 1900 && parsed <= 2200
                        ? parsed
                        : null;
                    invalidYear = input.isNotEmpty && year == null;
                  }),
                ),
              if (needsCurrency) const SizedBox(height: ButlerlySpacing.small),
              if (needsCurrency)
                TextFormField(
                  inputFormatters: AppLockWorkspace.textInputFormatters(
                    context,
                  ),
                  initialValue: initialCurrency,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('currency'),
                  ),
                  onChanged: (text) => setDialogState(() {
                    final code = text.trim().toUpperCase();
                    currency = RegExp(r'^[A-Z]{3}$').hasMatch(code)
                        ? code
                        : null;
                    invalidCurrency = code.isNotEmpty && currency == null;
                  }),
                ),
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.text('reviewLater')),
            ),
            FilledButton(
              onPressed:
                  !invalidYear &&
                      !invalidCurrency &&
                      (year != null || currency != null)
                  ? () =>
                        Navigator.pop(context, (year: year, currency: currency))
                  : null,
              child: Text(context.l10n.text('confirm')),
            ),
          ],
        ),
      ),
    );
  }

  List<StatementRow> _extractedRows(
    String statementId,
    List<StatementExtractedRow> extracted,
    DateTime now,
    String? paymentSourceId,
  ) => extracted.indexed
      .map((entry) {
        final (position, value) = entry;
        final complete =
            !value.isUnresolved &&
            value.effectiveDate != null &&
            value.amount != null &&
            value.currency != null &&
            value.direction != null &&
            value.direction != TransactionDirection.transfer.name;
        return StatementRow(
          id: '$statementId-row-$position',
          statementId: statementId,
          position: position,
          originalText: value.originalText,
          transactionDate: value.date,
          kind: value.direction == TransactionDirection.transfer.name
              ? StatementRowKind.payment
              : value.kind,
          postingDate: value.postingDate,
          description: value.description,
          merchantDescriptor: value.description,
          amount: value.amount,
          currency: value.currency,
          direction: value.direction,
          confidence: value.confidence,
          sourceContext:
              'On-device OCR observations ${value.sourceObservationIndexes.join(', ')}',
          reviewReason: value.unresolvedReason?.name,
          paymentSourceId: paymentSourceId,
          status: complete
              ? StatementRowStatus.pending
              : StatementRowStatus.unresolved,
          createdAt: now,
          updatedAt: now,
        );
      })
      .toList(growable: false);

  Future<void> _open(FinancialStatement item) async {
    final results = await Future.wait([
      statement.rows(item.id),
      TransactionMasterDataProvider(services<FinanceServices>()).load(),
      services<FinanceServices>().getExtractionForEvidence(item.evidenceId),
    ]);
    if (!mounted) return;
    if (results[0] is! ApplicationSuccess<List<StatementRow>> ||
        results[1] is! TransactionMasterDataSnapshot) {
      _message(context.l10n.text('statementAssessmentFailed'));
      return;
    }
    final rowsResult = results[0] as ApplicationSuccess<List<StatementRow>>;
    final masterData = results[1] as TransactionMasterDataSnapshot;
    final result = results[2];
    final extraction = result is ApplicationSuccess<Extraction?>
        ? result.value
        : null;
    final reconciliation = extraction?.values;
    if (_desktop) {
      setState(() {
        _selectedStatementId = item.id;
        _panelData = _StatementPanelData(
          item,
          rowsResult.value,
          masterData,
          reconciliation,
        );
      });
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _StatementReviewPage(
          statement: item,
          rows: rowsResult.value,
          sources: _sources,
          masterData: masterData,
          reconciliation: reconciliation,
          service: statement,
        ),
      ),
    );
    await _reload();
  }

  bool get _desktop =>
      MediaQuery.sizeOf(context).width >= ButlerlySize.wideBreakpoint;

  void _closeStatementPanel() {
    if (!mounted) return;
    setState(() {
      _selectedStatementId = null;
      _panelData = null;
    });
    _reload();
  }

  Future<void> _deleteUnprocessed(FinancialStatement item) async {
    final l10n = context.l10n;
    final eligibility = await statement.canDeleteStatement(item.id);
    if (!mounted) return;
    if (eligibility is! ApplicationSuccess<bool> || !eligibility.value) {
      _message(
        context.l10n.text('statementDeletionProtected'),
        status: ButlerlyToastStatus.warning,
      );
      return;
    }
    final confirmed = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (sheetContext) => ButlerlySheet(
        title: Text(l10n.text('deleteStatement')),
        content: Text(l10n.text('deleteStatementBody')),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(sheetContext, false),
            child: Text(l10n.text('cancel')),
          ),
          ButlerlyDestructiveButton(
            onPressed: () => Navigator.pop(sheetContext, true),
            child: Text(l10n.text('deleteStatement')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _finishUnprocessedDeletion(item, l10n);
  }

  Future<void> _finishUnprocessedDeletion(
    FinancialStatement item,
    AppLocalizations l10n,
  ) async {
    final success = await services<LocalEvidenceStore>()
        .removeUnprocessedStatement(item.id);
    if (!mounted) return;
    if (success) {
      if (_selectedStatementId == item.id) _closeStatementPanel();
      await _reload();
      _message(
        l10n.text('statementDeleted'),
        status: ButlerlyToastStatus.success,
      );
    } else {
      _message(
        l10n.text('statementDeleteFailed'),
        retryAction: () => _finishUnprocessedDeletion(item, l10n),
      );
    }
  }

  void _message(
    String value, {
    PreservedEvidenceSource? retrySource,
    Future<void> Function()? retryAction,
    ButlerlyToastStatus status = ButlerlyToastStatus.error,
  }) {
    if (mounted) {
      setState(() => _busy = false);
      final retry =
          retryAction ??
          (retrySource == null ? null : () => _retryPreserved(retrySource));
      _ownedActionToast = _showTransientStatementMessage(
        context,
        value,
        status: status,
        retryAction: retry,
      );
    }
  }

  Future<void> _retryPreserved(PreservedEvidenceSource source) async {
    if (!mounted || _busy) return;
    final failedMessage = context.l10n.text('statementProcessingFailed');
    final store = services<LocalEvidenceStore>();
    final file = await store.fileForPreserved(source);
    if (file == null || !await file.exists()) {
      _message(failedMessage);
      return;
    }
    final supersededStatementId = _pendingStatementId;
    var committed = false;
    _retrySourceOverride = source;
    try {
      committed = await _ingest(
        XFile(file.path, name: source.originalName, mimeType: source.mediaType),
      );
    } finally {
      _retrySourceOverride = null;
      if (committed) {
        if (supersededStatementId != null) {
          await store.completePendingStatementCapture(supersededStatementId);
        }
        if (_preserved?.localFileName != source.localFileName) {
          try {
            await store.discardPreserved(source);
          } catch (_) {
            // Keep the old source if its explicit cleanup is interrupted.
          }
        }
      } else {
        // A failed retry is not an explicit cancellation. Retain the original
        // failed capture and discard only a replacement copy created by the
        // retry, including the window before its replacement journal exists.
        final replacement = _preserved;
        final replacementId = _pendingStatementId;
        if (replacement != null &&
            replacement.localFileName != source.localFileName) {
          if (replacementId != null && replacementId != supersededStatementId) {
            await store.completePendingStatementCapture(replacementId);
          }
          try {
            await store.discardPreserved(replacement);
          } catch (_) {}
          _preserved = source;
          _pendingStatementId = supersededStatementId;
        }
      }
    }
    if (!committed) return;
    final fingerprint = source.sourceFingerprint;
    if (fingerprint != null) {
      final imported = await store.findStatementBySourceFingerprint(
        fingerprint,
      );
      if (imported != null) await store.discardPreserved(source);
    }
  }

  Future<void> _retryStatement(FinancialStatement item) async {
    if (!mounted || _busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final finance = services<FinanceServices>();
      final retryItem = item;
      final evidenceResult = await finance.getEvidence(retryItem.evidenceId);
      if (evidenceResult is ApplicationFailure<EvidenceItem?>) {
        _message(l10n.text('statementProcessingFailed'));
        return;
      }
      final evidence =
          (evidenceResult as ApplicationSuccess<EvidenceItem?>).value;
      final file = evidence == null
          ? null
          : await services<LocalEvidenceStore>().fileFor(evidence);
      final fileExists = file != null && file.existsSync();
      if (!fileExists) {
        _message(l10n.text('statementProcessingFailed'));
        return;
      }

      final extraction = await _extractStatement(file.path);
      if (!mounted) return;
      final now = DateTime.now().toUtc();
      final matchedSource = _sourceForExtraction(extraction.context);
      // A source selected by the user is durable correction data. OCR retry
      // may improve the match, but an uncertain retry must not erase it.
      final paymentSourceId =
          retryItem.paymentSourceId ?? matchedSource?.id.value;
      final rows = _extractedRows(
        retryItem.id,
        extraction.rows,
        now,
        paymentSourceId,
      );
      final retryExtraction = extraction.rawText.isEmpty
          ? null
          : Extraction(
              id: ExtractionId('${retryItem.id}-ocr'),
              evidenceId: EvidenceId(retryItem.evidenceId),
              values: {
                'rawText': extraction.rawText,
                if (extraction.reconciliation case final reconciliation?)
                  ...reconciliation.toEvidence(),
              },
              provenance: Provenance(
                id: ProvenanceId('${retryItem.id}-ocr-provenance'),
                sourceType: ProvenanceSourceType.scan,
                capturedAt: now,
                sourceId: retryItem.evidenceId,
                originalRepresentation: 'On-device statement OCR',
              ),
              createdAt: now,
            );
      final message =
          _statementReconciliationKey(extraction) ??
          (rows.isNotEmpty
              ? extraction.rows.any((row) => row.isUnresolved)
                    ? 'statementUnresolvedEvidence'
                    : null
              : switch (extraction.outcome) {
                  StatementExtractionOutcome.noText => 'statementNoText',
                  StatementExtractionOutcome.textWithoutCandidates =>
                    'statementNoRows',
                  StatementExtractionOutcome.unresolvedEvidence =>
                    'statementUnresolvedEvidence',
                  StatementExtractionOutcome.reconstructedCandidates =>
                    'statementNoRows',
                  StatementExtractionOutcome.technicalOcrFailure =>
                    'statementProcessingFailed',
                });
      final updated = FinancialStatement(
        id: retryItem.id,
        evidenceId: retryItem.evidenceId,
        paymentSourceId: paymentSourceId,
        status: paymentSourceId == null
            ? StatementStatus.needsSource
            : StatementStatus.ready,
        institution: extraction.institution,
        maskedAccountIdentifier: extraction.maskedAccountIdentifier,
        periodStart: extraction.context.periodStart,
        periodEnd: extraction.context.periodEnd,
        currency: extraction.context.defaultCurrency,
        originalFilename: retryItem.originalFilename,
        rawTextReference: retryExtraction == null ? null : retryItem.evidenceId,
        createdAt: retryItem.createdAt,
        updatedAt: now,
        extractionMessage: message,
      );
      final result = await _runFinancialEvidenceMutation(
        () => statement.retryTechnicalFailure(
          expected: retryItem,
          updated: updated,
          rows: rows,
          extraction: retryExtraction,
        ),
      );
      if (result is ApplicationFailure<void> &&
          result.failure.code == ApplicationFailureCode.conflict) {
        _message(l10n.text('statementChangedDuringRetry'));
        return;
      }
      if (result is! ApplicationSuccess<void>) {
        _message(l10n.text('statementCouldNotBeCreated'));
        return;
      }
      if (mounted) {
        setState(() {
          _statements = [
            for (final current in _statements)
              if (current.id == updated.id) updated else current,
          ];
        });
      }
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Butlerly statement retry failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (mounted) _message(l10n.text('statementProcessingFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showDiagnostics(String id) async {
    if (!kDebugMode) return;
    final summary = _debugDiagnostics[id];
    if (summary == null) return;
    await showButlerlyBottomSheet<void>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('statementExtractionDiagnostics')),
        content: SelectableText(summary),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: summary)),
            child: Text(context.l10n.text('copy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('done')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = _desktop;
    final list = ButlerlyResponsiveBody(
      contentKey: const ValueKey('statement-capture-content'),
      fullWidth: desktop,
      child: _busy
          ? const ButlerlyLoadingState()
          : _statements.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(ButlerlySpacing.large),
                child: Text(context.l10n.text('statementsEmptyBody')),
              ),
            )
          : desktop
          ? _desktopStatementsTable(context)
          : _mobileStatementsList(context),
    );
    final recoveryBody = Column(
      children: [
        if (_pendingRecoveryIssues.isNotEmpty)
          Card(
            margin: const EdgeInsets.fromLTRB(
              ButlerlySpacing.pagePadding,
              ButlerlySpacing.pagePadding,
              ButlerlySpacing.pagePadding,
              0,
            ),
            child: Padding(
              padding: const EdgeInsets.all(ButlerlySpacing.standard),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.l10n.text('statementRecoveryWarning')),
                  for (final issue in _pendingRecoveryIssues)
                    Padding(
                      padding: const EdgeInsets.only(
                        top: ButlerlySpacing.compact,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${issue.fileName}: ${context.l10n.text(issue.messageKey)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          CaptureRecoveryActions(
                            fileName: issue.fileName,
                            onRepair: () =>
                                _repairPendingRecoveryIssue(issue.fileName),
                            onDismiss: () =>
                                _dismissPendingRecoveryIssue(issue.fileName),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: _loadPendingGenericRecovery,
                      child: Text(context.l10n.text('retry')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final pending in _pendingGenericRecoveries)
          Card(
            margin: const EdgeInsets.fromLTRB(
              ButlerlySpacing.pagePadding,
              ButlerlySpacing.pagePadding,
              ButlerlySpacing.pagePadding,
              0,
            ),
            child: Padding(
              padding: const EdgeInsets.all(ButlerlySpacing.standard),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.text(
                      pending.captureKind == null
                          ? 'genericCaptureRecoveryTitle'
                          : 'statementRecoveryTitle',
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  Text(
                    context.l10n.text(
                      pending.captureKind == null
                          ? 'genericCaptureRecoveryBody'
                          : 'statementRecoveryBody',
                    ),
                  ),
                  const SizedBox(height: ButlerlySpacing.compact),
                  Wrap(
                    spacing: ButlerlySpacing.compact,
                    children: [
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                await _retryPreserved(pending.source);
                                await _loadPendingGenericRecovery();
                              },
                        child: Text(
                          context.l10n.text('statementRecoveryResume'),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            _discardPendingGenericRecovery(pending),
                        child: Text(
                          context.l10n.text('statementRecoveryCancel'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Expanded(child: list),
      ],
    );
    final appBar = AppBar(
      title: Text(context.l10n.text('statements')),
      actions: [
        IconButton(
          onPressed: _busy ? null : () => _captureImage(ImageSource.camera),
          icon: const Icon(Icons.camera_alt_outlined),
          tooltip: context.l10n.text('scanReceipt'),
        ),
        IconButton(
          onPressed: _busy ? null : _selectExistingFile,
          icon: const Icon(Icons.file_open_outlined),
          tooltip: context.l10n.text('importData'),
        ),
        IconButton(
          onPressed: _busy ? null : () => _captureImage(ImageSource.gallery),
          icon: const Icon(Icons.photo_library_outlined),
          tooltip: context.l10n.text('importData'),
        ),
        const ButlerlyContextHelpButton(articleId: 'ch-10'),
      ],
    );
    // Keep the page header in the results pane so the right detail pane
    // occupies the entire available height, like Search Transactions.
    return PopScope(
      canPop: !_busy,
      child: desktop
          ? Scaffold(
              body: DesktopTransactionDetailSplitView(
                results: Scaffold(appBar: appBar, body: recoveryBody),
                detail: _panelData == null
                    ? null
                    : _statementRightPanel(_panelData!),
              ),
            )
          : Scaffold(appBar: appBar, body: recoveryBody),
    );
  }

  Widget _mobileStatementsList(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.all(ButlerlySpacing.pagePadding),
    itemCount: _statements.length,
    itemBuilder: (_, index) {
      final item = _statements[index];
      return Padding(
        padding: const EdgeInsets.only(bottom: ButlerlySpacing.cardGap),
        child: ButlerlyCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(statementDisplayTitle(context, item, _sources)),
            subtitle: Text(
              item.extractionMessage == null
                  ? (item.paymentSourceId == null
                        ? context.l10n.text('choosePaymentSourceToContinue')
                        : context.l10n.text('reviewInProgress'))
                  : _statementStatusLabel(context, item.extractionMessage),
              style: context.transactionItemMetadata,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.extractionMessage == 'statementProcessingFailed')
                  IconButton(
                    tooltip: context.l10n.text('retry'),
                    onPressed: _busy ? null : () => _retryStatement(item),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                if (kDebugMode && _debugDiagnostics.containsKey(item.id))
                  IconButton(
                    tooltip: context.l10n.text('extractionDiagnostics'),
                    onPressed: () => _showDiagnostics(item.id),
                    icon: const Icon(Icons.bug_report_outlined),
                  ),
                IconButton(
                  tooltip: context.l10n.text('deleteStatement'),
                  onPressed: () => _deleteUnprocessed(item),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            onTap: () => _open(item),
          ),
        ),
      );
    },
  );

  Widget _desktopStatementsTable(BuildContext context) => ListView(
    padding: const EdgeInsets.all(ButlerlySpacing.pagePadding),
    children: [
      ButlerlyCard(
        padding: const EdgeInsets.all(ButlerlyDesktopInnerCard.outerGutter),
        child: ButlerlyDesktopInnerCard(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const fixedColumnsWidth = 540.0;
              const minimumStatementWidth = 220.0;
              final statementWidth = (constraints.maxWidth - fixedColumnsWidth)
                  .clamp(minimumStatementWidth, double.infinity);
              final tableWidth = statementWidth + fixedColumnsWidth;

              Widget header(String key, double width) => SizedBox(
                width: width,
                child: Text(
                  context.l10n.text(key),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ButlerlyTableTokens.headerTextStyle(context),
                ),
              );

              Widget cell(String value, double width) => SizedBox(
                width: width,
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );

              final table = ButlerlyDesktopTableBody(
                key: const ValueKey('desktop-statements-table'),
                header: Row(
                  children: [
                    header('statements', statementWidth),
                    header('paymentSource', 180),
                    header('status', 180),
                    header('delete', 180),
                  ],
                ),
                rows: [
                  for (final item in _statements)
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: ValueKey('desktop-statement-row-${item.id}'),
                        onTap: () => _open(item),
                        child: Container(
                          color: _selectedStatementId == item.id
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          padding: const EdgeInsets.symmetric(
                            vertical: ButlerlyTableTokens.rowVerticalPadding,
                          ),
                          child: Row(
                            children: [
                              cell(
                                statementDisplayTitle(context, item, _sources),
                                statementWidth,
                              ),
                              cell(
                                _sources
                                        .where(
                                          (source) =>
                                              source.id.value ==
                                              item.paymentSourceId,
                                        )
                                        .firstOrNull
                                        ?.name ??
                                    '—',
                                180,
                              ),
                              cell(
                                item.extractionMessage == null
                                    ? (item.paymentSourceId == null
                                          ? context.l10n.text(
                                              'choosePaymentSourceToContinue',
                                            )
                                          : context.l10n.text(
                                              'reviewInProgress',
                                            ))
                                    : _statementStatusLabel(
                                        context,
                                        item.extractionMessage,
                                      ),
                                180,
                              ),
                              SizedBox(
                                width: 180,
                                child: Row(
                                  children: [
                                    if (item.extractionMessage ==
                                        'statementProcessingFailed')
                                      ButlerlyDesktopTableIconAction(
                                        buttonKey: ValueKey(
                                          'desktop-statement-retry-${item.id}',
                                        ),
                                        icon: Icons.refresh_rounded,
                                        tooltip: context.l10n.text('retry'),
                                        onPressed: _busy
                                            ? null
                                            : () => _retryStatement(item),
                                      ),
                                    ButlerlyDesktopTableIconAction(
                                      buttonKey: ValueKey(
                                        'desktop-statement-delete-${item.id}',
                                      ),
                                      icon: Icons.delete_outline_rounded,
                                      tooltip: context.l10n.text(
                                        'deleteStatement',
                                      ),
                                      onPressed: () => _deleteUnprocessed(item),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
              if (constraints.maxWidth >= tableWidth) return table;
              return SingleChildScrollView(
                key: const ValueKey('desktop-statements-horizontal-scroll'),
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: tableWidth, child: table),
              );
            },
          ),
        ),
      ),
    ],
  );

  Widget _statementRightPanel(_StatementPanelData selection) => Navigator(
    key: ValueKey('statement-review-navigator-${selection.statement.id}'),
    onGenerateRoute: (_) => MaterialPageRoute<void>(
      builder: (_) => _StatementReviewPage(
        statement: selection.statement,
        rows: selection.rows,
        sources: _sources,
        masterData: selection.masterData,
        reconciliation: selection.reconciliation,
        service: statement,
        onClose: _closeStatementPanel,
      ),
    ),
    onDidRemovePage: (page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedStatementId == selection.statement.id) {
          _closeStatementPanel();
        }
      });
    },
  );
}

class _StatementPanelData {
  const _StatementPanelData(
    this.statement,
    this.rows,
    this.masterData,
    this.reconciliation,
  );
  final FinancialStatement statement;
  final List<StatementRow> rows;
  final TransactionMasterDataSnapshot masterData;
  final Map<String, String>? reconciliation;
}

class _StatementReviewPage extends StatefulWidget {
  const _StatementReviewPage({
    required this.statement,
    required this.rows,
    required this.sources,
    required this.masterData,
    required this.service,
    this.onClose,
    this.reconciliation,
  });
  final FinancialStatement statement;
  final List<StatementRow> rows;
  final List<PaymentSource> sources;
  final TransactionMasterDataSnapshot masterData;
  final Map<String, String>? reconciliation;
  final StatementServices service;
  final VoidCallback? onClose;
  @override
  State<_StatementReviewPage> createState() => _StatementReviewPageState();
}

class _StatementReviewPageState extends State<_StatementReviewPage> {
  String? _sourceId;
  late List<StatementRow> _rows;
  late List<PaymentSource> _sources;
  Map<String, StatementMatchAssessment> _matches = const {};
  StatementMatchStatus? _matchFilter;
  var _matchRequest = 0;
  var _matching = false;
  var _matchFailed = false;
  ButlerlyToastHandle? _ownedActionToast;

  @override
  void dispose() {
    _ownedActionToast?.dismissAfterFrame();
    super.dispose();
  }

  String _matchLabel(BuildContext context, StatementMatchStatus status) =>
      context.l10n.text(switch (status) {
        StatementMatchStatus.matched => 'statementMatchFound',
        StatementMatchStatus.notMatched => 'statementMatchNotFound',
        StatementMatchStatus.needsReview => 'statementNeedsReview',
      });

  Future<void> _refreshMatches() async {
    final request = ++_matchRequest;
    final source = _sourceId;
    setState(() {
      _matches = const {};
      _matchFilter = null;
      _matching = source != null;
      _matchFailed = false;
    });
    unawaited(_refreshMissingStatementEvidence());
    final latest = await widget.service.rows(widget.statement.id);
    if (!mounted || request != _matchRequest) return;
    if (latest is! ApplicationSuccess<List<StatementRow>>) {
      setState(() {
        _matching = false;
        _matchFailed = true;
      });
      return;
    }
    setState(() => _rows = latest.value);
    final recognition = await widget.service.recognizeMerchants(latest.value);
    if (!mounted || request != _matchRequest) return;
    if (recognition is! ApplicationSuccess<Map<String, String>>) {
      setState(() {
        _matching = false;
        _matchFailed = true;
      });
      return;
    }
    final persisted = await widget.service.rows(widget.statement.id);
    if (!mounted || request != _matchRequest) return;
    if (persisted is! ApplicationSuccess<List<StatementRow>>) {
      setState(() {
        _matching = false;
        _matchFailed = true;
      });
      return;
    }
    final rows = persisted.value;
    setState(() => _rows = rows);
    if (source == null) return;
    final result = await widget.service.assessMatches(rows, source);
    if (!mounted || request != _matchRequest || source != _sourceId) return;
    setState(() {
      _matching = false;
      if (result case ApplicationSuccess<Map<String, StatementMatchAssessment>>(
        :final value,
      )) {
        _matches = value;
      } else {
        _matchFailed = true;
      }
    });
  }

  Future<List<StatementRow>?> _authoritativeRowsForAction() async {
    final request = _matchRequest;
    setState(() {
      // Reading authoritative rows must not cancel an ongoing reassessment.
      // A cancelled action otherwise leaves the assessment empty.
      _matchFilter = null;
    });
    final result = await widget.service.rows(widget.statement.id);
    if (!mounted || request != _matchRequest) return null;
    if (result is! ApplicationSuccess<List<StatementRow>>) {
      _message(context.l10n.text('statementAssessmentFailed'));
      return null;
    }
    setState(() => _rows = result.value);
    return result.value;
  }

  Future<StatementRow?> _authoritativeRowForAction(StatementRow row) async {
    final values = await _authoritativeRowsForAction();
    return values?.where((value) => value.id == row.id).firstOrNull;
  }

  Set<String> _missingStatementEvidence = const {};
  var _evidenceRequest = 0;

  Future<void> _refreshMissingStatementEvidence() async {
    final request = ++_evidenceRequest;
    final result = await widget.service.missingStatementEvidence(
      widget.statement,
      _rows,
    );
    if (!mounted || request != _evidenceRequest) return;
    if (result case ApplicationSuccess<Set<String>>(:final value)) {
      setState(() => _missingStatementEvidence = value);
    }
  }

  Future<void> _repairConfirmedEvidence(StatementRow row) async {
    final result = await widget.service.repairConfirmedStatementRow(
      row.statementId,
      row.id,
    );
    _reportManualFailure(result, 'statementManualFollowupFailed');
    if (!mounted) return;
    final refreshed = await widget.service.rows(row.statementId);
    if (!mounted) return;
    if (refreshed case ApplicationSuccess<List<StatementRow>>(:final value)) {
      setState(() => _rows = value);
    }
    await _refreshMissingStatementEvidence();
  }

  Future<void> _refreshAssignedSource(String id) async {
    final result = await widget.service.rows(widget.statement.id);
    if (!mounted) return;
    setState(() {
      _sourceId = id;
      if (result case ApplicationSuccess<List<StatementRow>>(:final value)) {
        _rows = value;
      }
    });
    await _refreshMatches();
  }

  @override
  void initState() {
    super.initState();
    _sourceId = widget.statement.paymentSourceId;
    _rows = [...widget.rows];
    _sources = [...widget.sources];
    unawaited(_refreshMatches());
  }

  bool get _sourceLocked => _rows.any(
    (row) => switch (row.status) {
      StatementRowStatus.saved ||
      StatementRowStatus.linked ||
      StatementRowStatus.settled => true,
      _ => false,
    },
  );

  void _reportManualFailure<T>(ApplicationResult<T> result, String key) {
    if (mounted && result is ApplicationFailure<T>) {
      _message(context.l10n.text(key));
    }
  }

  Future<void> _writeManualRow<T>(
    StatementRow row,
    Future<ApplicationResult<T>> Function(StatementRow) operation,
    String errorKey, {
    String? linkTarget,
  }) async {
    final result = await operation(row);
    if (!mounted || result is! ApplicationFailure<T>) return;
    final refreshed = await widget.service.rows(row.statementId);
    if (!mounted) return;
    final current = refreshed is ApplicationSuccess<List<StatementRow>>
        ? refreshed.value.where((value) => value.id == row.id).firstOrNull
        : null;
    final committed =
        current != null &&
        (linkTarget == null
            ? current.status == StatementRowStatus.saved
            : current.status == StatementRowStatus.linked &&
                  current.transactionId == linkTarget);
    if (committed) {
      _message(
        context.l10n.text('statementManualFollowupFailed'),
        retryAction: () => _repairConfirmedEvidence(current),
      );
    } else {
      _message(context.l10n.text(errorKey));
    }
  }

  Future<void> _createSource() async {
    final l10n = context.l10n;
    final name = TextEditingController(text: widget.statement.institution);
    final lastFour = TextEditingController(
      text: RegExp(
        r'(\d{4})$',
      ).firstMatch(widget.statement.maskedAccountIdentifier ?? '')?.group(1),
    );
    var type = PaymentSourceType.account;
    final create = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => ButlerlySheet(
          title: Text(context.l10n.text('createPaymentSource')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                inputFormatters: AppLockWorkspace.textInputFormatters(context),
                controller: name,
                decoration: InputDecoration(
                  labelText: context.l10n.text('name'),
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
                      label: _paymentSourceTypeLabel(context, value),
                    ),
                ],
                onChanged: (value) =>
                    setDialogState(() => type = value ?? type),
              ),
              const SizedBox(height: ButlerlySpacing.small),
              TextField(
                inputFormatters: AppLockWorkspace.textInputFormatters(context),
                controller: lastFour,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.l10n.text('lastFourOptional'),
                ),
              ),
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.text('createAndUse')),
            ),
          ],
        ),
      ),
    );
    if (create != true || name.text.trim().isEmpty) {
      name.dispose();
      lastFour.dispose();
      return;
    }
    final digits = lastFour.text.trim();
    if (digits.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(digits)) {
      _message(
        l10n.text('fourDigitsOrEmpty'),
        status: ButlerlyToastStatus.warning,
      );
      name.dispose();
      lastFour.dispose();
      return;
    }
    final source = PaymentSource(
      id: PaymentSourceId('source-${DateTime.now().microsecondsSinceEpoch}'),
      name: name.text.trim(),
      type: type,
      displayIdentity: name.text.trim(),
      lastFour: digits.isEmpty ? null : digits,
      issuer: widget.statement.institution,
    );
    name.dispose();
    lastFour.dispose();
    final saved = await services<FinanceServices>().savePaymentSource(source);
    if (saved is! ApplicationSuccess<PaymentSource>) {
      _message(l10n.text('paymentSourceCouldNotBeCreated'));
      return;
    }
    final assigned = await widget.service.assignSource(
      widget.statement.id,
      source.id.value,
    );
    if (!mounted) return;
    setState(() => _sources.add(source));
    if (assigned is ApplicationSuccess<void>) {
      await _refreshAssignedSource(source.id.value);
    } else {
      _message(context.l10n.text('sourceCreatedCouldNotBeLinked'));
    }
  }

  Future<void> _abandonImport() async {
    final l10n = context.l10n;
    final confirmed = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(l10n.text('abandonStatementImportTitle')),
        content: Text(l10n.text('abandonStatementImportBody')),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.text('abandonStatementImport')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final removed = await services<LocalEvidenceStore>().abandonStatementImport(
      widget.statement.id,
    );
    if (!mounted) return;
    if (removed) {
      Navigator.pop(context);
    } else {
      _message(
        l10n.text('statementDeleteFailed'),
        retryAction: _retryAbandonImport,
      );
    }
  }

  Future<void> _retryAbandonImport() async {
    final removed = await services<LocalEvidenceStore>().abandonStatementImport(
      widget.statement.id,
    );
    if (!mounted) return;
    if (removed) {
      Navigator.pop(context);
    } else {
      _message(
        context.l10n.text('statementDeleteFailed'),
        retryAction: _retryAbandonImport,
      );
    }
  }

  void _message(
    String text, {
    Future<void> Function()? retryAction,
    ButlerlyToastStatus status = ButlerlyToastStatus.error,
  }) {
    if (mounted) {
      _ownedActionToast = _showTransientStatementMessage(
        context,
        text,
        status: status,
        retryAction: retryAction,
      );
    }
  }

  Future<void> _importBatch() async {
    final sourceId = _sourceId;
    if (sourceId == null) {
      _message(
        context.l10n.text('choosePaymentSourceToContinue'),
        status: ButlerlyToastStatus.warning,
      );
      return;
    }
    final authoritativeRows = await _authoritativeRowsForAction();
    if (authoritativeRows == null || sourceId != _sourceId) return;
    final candidates = authoritativeRows
        .where(
          (row) =>
              row.status == StatementRowStatus.pending ||
              row.status == StatementRowStatus.unresolved,
        )
        .toList(growable: false);
    final assessmentResult = await widget.service.assessMatches(
      candidates,
      sourceId,
    );
    if (!mounted) return;
    if (assessmentResult
        is! ApplicationSuccess<Map<String, StatementMatchAssessment>>) {
      _message(context.l10n.text('statementAssessmentFailed'));
      return;
    }
    final assessment = assessmentResult.value;
    int count(StatementMatchStatus status) =>
        assessment.values.where((item) => item.status == status).length;
    final links = count(StatementMatchStatus.matched);
    final imports = count(StatementMatchStatus.notMatched);
    final outstanding =
        count(StatementMatchStatus.needsReview) +
        authoritativeRows
            .where((row) => row.status == StatementRowStatus.deferred)
            .length;
    final excluded = authoritativeRows
        .where((row) => row.status == StatementRowStatus.skipped)
        .length;
    final impact = <(String, String), DecimalValue>{};
    for (final row in candidates) {
      if (assessment[row.id]?.status != StatementMatchStatus.notMatched) {
        continue;
      }
      final key = (row.currency!, row.direction!);
      final amount = DecimalValue.parse(row.amount!);
      impact.update(key, (total) => total.add(amount), ifAbsent: () => amount);
    }
    final confirmed = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('reviewStatementImport')),
        content: Text(
          [
            context.l10n.text('statementConfirmLinks', {'count': '$links'}),
            context.l10n.text('statementConfirmImports', {'count': '$imports'}),
            context.l10n.text('statementConfirmOutstanding', {
              'count': '$outstanding',
            }),
            context.l10n.text('statementConfirmExcluded', {
              'count': '$excluded',
            }),
            for (final entry in impact.entries)
              context.l10n.text('statementConfirmImpact', {
                'direction': _statementDirectionLabel(context, entry.key.$2),
                'amount': '${entry.key.$1} ${entry.value}',
              }),
          ].join('\n'),
        ),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.text('statementConfirmEligible')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await widget.service.importBatch(
      widget.statement,
      candidates,
      sourceId,
      reviewedMatches: assessment,
    );
    if (!mounted) return;
    if (result case ApplicationSuccess<StatementImportSummary>(
      value: final summary,
    )) {
      notifyTransactionChanged();
      final reviewRequested = await showButlerlyBottomSheet<bool>(
        context: context,
        builder: (context) => ButlerlySheet(
          title: Text(context.l10n.text('importSummary')),
          content: Text(
            '${summary.imported} ${context.l10n.text('statementSaved')} · '
            '${summary.linked} ${context.l10n.text('statementMatchFound')} · '
            '${summary.needsReview} ${context.l10n.text('statementNeedsReview')} · '
            '${summary.possibleDuplicates} ${context.l10n.text('possibleDuplicates')} · '
            '${summary.failed} ${context.l10n.text('statementFailed')}',
          ),
          actions: [
            TextButton(
              onPressed: () {
                final hasReviewItems =
                    summary.failed > 0 ||
                    summary.needsReview > 0 ||
                    summary.possibleDuplicates > 0;
                // Close the summary sheet before changing routes. Returning
                // the intent lets the caller navigate after the modal route
                // has fully completed instead of leaving a sheet above Review.
                Navigator.pop(context, hasReviewItems);
              },
              child: Text(
                context.l10n.text(
                  summary.failed > 0 ||
                          summary.needsReview > 0 ||
                          summary.possibleDuplicates > 0
                      ? 'review'
                      : 'done',
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.text('done')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (reviewRequested == true) {
        context.go(statementImportReviewRoute(summary));
      } else {
        context.pop();
      }
    } else {
      _message(context.l10n.text('statementAssessmentFailed'));
      final refreshed = await widget.service.rows(widget.statement.id);
      if (!mounted) return;
      if (refreshed case ApplicationSuccess<List<StatementRow>>(:final value)) {
        setState(() => _rows = value);
      }
      unawaited(_refreshMatches());
    }
  }

  // Retained for future recovery tooling; intentionally hidden from V1 review UI.
  // ignore: unused_element
  Future<void> _addRows() async {
    final controller = TextEditingController();
    final text = await showButlerlyBottomSheet<String>(
      context: context,
      builder: (context) => ButlerlySheet(
        title: Text(context.l10n.text('addRowsFromStatement')),
        content: TextField(
          inputFormatters: AppLockWorkspace.textInputFormatters(context),
          controller: controller,
          minLines: 6,
          maxLines: 12,
          decoration: InputDecoration(
            helperText: context.l10n.text('rowsFormatHint'),
          ),
        ),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.l10n.text('addForReview')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null) return;
    final now = DateTime.now().toUtc();
    final rows = <StatementRow>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      final parts = line.split('|').map((value) => value.trim()).toList();
      if (parts.length < 4 || line.trim().isEmpty) continue;
      String? amount;
      String? direction;
      try {
        final amountText = parts[2].trim();
        final signed = DecimalValue.parse(amountText);
        amount = DecimalValue.fromParts(
          coefficient: signed.coefficient.abs(),
          scale: signed.scale,
        ).toString();
        direction = amountText.startsWith('-')
            ? TransactionDirection.expense.name
            : amountText.startsWith('+')
            ? TransactionDirection.income.name
            : null;
      } on DomainValidationException {
        /* Keep the row unresolved. */
      }
      final position = _rows.length + rows.length;
      final date = LocalStatementExtractor.parseDate(parts[0]);
      final currency = RegExp(r'^[A-Za-z]{3}$').hasMatch(parts[3])
          ? parts[3].toUpperCase()
          : null;
      rows.add(
        StatementRow(
          id: '${widget.statement.id}-row-$position',
          statementId: widget.statement.id,
          position: position,
          originalText: line,
          transactionDate: date,
          description: parts[1],
          merchantDescriptor: parts[1],
          amount: amount,
          currency: currency,
          direction: direction,
          sourceContext: 'User correction after local extraction',
          paymentSourceId: _sourceId,
          status:
              date != null &&
                  amount != null &&
                  currency != null &&
                  direction != null
              ? StatementRowStatus.pending
              : StatementRowStatus.unresolved,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    if (rows.isEmpty) return;
    await widget.service.addRows(rows);
    final refreshed = await widget.service.rows(widget.statement.id);
    if (mounted) {
      if (refreshed case ApplicationSuccess<List<StatementRow>>(
        value: final values,
      )) {
        setState(() => _rows = values);
        unawaited(_refreshMatches());
      }
    }
  }

  Future<void> _settlePayment(StatementRow row) async {
    final source = _sources
        .where((source) => source.id.value == _sourceId)
        .firstOrNull;
    if (source == null ||
        row.effectiveDate == null ||
        row.currency == null ||
        row.amount == null) {
      return;
    }
    final cardId = source.type == PaymentSourceType.card
        ? source.id.value
        : await showButlerlySelectionSheet<String>(
            context: context,
            title: context.l10n.text('paymentSettlementReceivingCard'),
            options: [
              for (final card in _sources.where(
                (value) =>
                    value.type == PaymentSourceType.card &&
                    value.status == PaymentSourceStatus.active,
              ))
                ButlerlySelectionOption(
                  value: card.id.value,
                  child: Text(card.name),
                ),
            ],
          );
    if (cardId == null || !mounted) return;
    final result = await widget.service.matchingSettlements(row, cardId);
    if (!mounted) return;
    if (result is! ApplicationSuccess<List<PaymentSettlementDto>>) {
      _message(context.l10n.text('paymentSettlementSaveFailed'));
      return;
    }
    final fundingUnknown = context.l10n.text('needsReview');
    String fundingLabel(String? id) =>
        _sources.where((value) => value.id.value == id).firstOrNull?.name ??
        fundingUnknown;
    final matches = result.value;
    const distinct = (id: null, distinct: true);
    var occupiedMatch = false;
    if (matches.isEmpty) {
      final occupiedResult = await widget.service.hasOccupiedMatchingSettlement(
        row,
        cardId,
      );
      if (!mounted) return;
      if (occupiedResult is! ApplicationSuccess<bool>) {
        _message(context.l10n.text('paymentSettlementSaveFailed'));
        return;
      }
      occupiedMatch = occupiedResult.value;
    }
    final selection = matches.isEmpty
        ? occupiedMatch
              ? await showButlerlySelectionSheet<({String? id, bool distinct})>(
                  context: context,
                  title: context.l10n.text('statementOccupiedPaymentMatch'),
                  options: [
                    ButlerlySelectionOption(
                      value: distinct,
                      child: Text(
                        context.l10n.text('statementDistinctPayment'),
                      ),
                    ),
                  ],
                )
              : null
        : await showButlerlySelectionSheet<({String? id, bool distinct})>(
            context: context,
            title: context.l10n.text('statementMatchingSettlements'),
            options: [
              for (final match in matches)
                ButlerlySelectionOption(
                  value: (id: match.id, distinct: false),
                  child: Text(
                    [
                      '${match.paymentDate} · ${match.payment.currency.value} ${match.payment.amount}',
                      '${match.periodStart} – ${match.periodEnd}',
                      '${context.l10n.text('paymentSettlementFundingSource')} · ${fundingLabel(match.fundingPaymentSourceId)}',
                      if (match.description case final description?
                          when description.trim().isNotEmpty)
                        description,
                      if (match.externalReference case final reference?
                          when reference.trim().isNotEmpty)
                        reference,
                    ].join('\n'),
                  ),
                ),
              ButlerlySelectionOption(
                value: distinct,
                child: Text(context.l10n.text('statementDistinctPayment')),
              ),
            ],
          );
    final existingId = selection?.id;
    if (!mounted ||
        ((matches.isNotEmpty || occupiedMatch) && selection == null)) {
      return;
    }
    final existing = matches
        .where((value) => value.id == existingId)
        .firstOrNull;
    var funding = source.type == PaymentSourceType.card
        ? existing?.fundingPaymentSourceId
        : source.id.value;
    var start = '';
    var end = '';
    final accepted = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => ButlerlySheet(
          title: Text(context.l10n.text('paymentSettlement')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${row.effectiveDate!.toIso8601String().substring(0, 10)} · ${row.currency} ${row.amount}',
              ),
              if (source.type == PaymentSourceType.card &&
                  existing?.fundingPaymentSourceId == null)
                ButlerlyPaymentSourceSelector(
                  value: funding,
                  label: context.l10n.text('paymentSettlementFundingSource'),
                  clearLabel: context.l10n.text('clear'),
                  sources: _sources
                      .where(
                        (value) =>
                            value.id.value != cardId &&
                            value.type == PaymentSourceType.account &&
                            value.status == PaymentSourceStatus.active,
                      )
                      .toList(),
                  onChanged: (value) => setDialogState(() => funding = value),
                ),
              if (funding != null &&
                  (source.type != PaymentSourceType.card ||
                      existing?.fundingPaymentSourceId != null))
                Text(
                  '${context.l10n.text('paymentSettlementFundingSource')} · ${fundingLabel(funding)}',
                ),
              if (existing == null) ...[
                Text(context.l10n.text('statementCoveredPaymentPeriod')),
                TextField(
                  inputFormatters: AppLockWorkspace.textInputFormatters(
                    context,
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.text('paymentSettlementStart'),
                  ),
                  onChanged: (value) =>
                      setDialogState(() => start = value.trim()),
                ),
                TextField(
                  inputFormatters: AppLockWorkspace.textInputFormatters(
                    context,
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.text('paymentSettlementEnd'),
                  ),
                  onChanged: (value) =>
                      setDialogState(() => end = value.trim()),
                ),
              ],
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed:
                  funding != null &&
                      (existing != null || _validSettlementPeriod(start, end))
                  ? () => Navigator.pop(context, true)
                  : null,
              child: Text(context.l10n.text('confirm')),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    final saved = await widget.service.settlePayment(
      statementId: widget.statement.id,
      rowId: row.id,
      statementSourceId: source.id.value,
      receivingCardId: cardId,
      fundingSourceId: funding,
      existingSettlementId: existingId,
      confirmDistinctPayment: selection?.distinct ?? false,
      periodStart: start,
      periodEnd: end,
    );
    if (!mounted) return;
    if (saved is! ApplicationSuccess<void>) {
      _message(context.l10n.text('paymentSettlementSaveFailed'));
      return;
    }
    notifyPaymentSettlementChanged();
    final refreshed = await widget.service.rows(widget.statement.id);
    if (!mounted) return;
    if (refreshed case ApplicationSuccess<List<StatementRow>>(
      value: final values,
    )) {
      setState(() => _rows = values);
      unawaited(_refreshMatches());
    }
  }

  Future<void> _unlinkPayment(StatementRow row) async {
    final accepted = await showButlerlyConfirmationSheet(
      context: context,
      title: context.l10n.text('statementUnlinkPayment'),
      message: context.l10n.text('statementUnlinkPaymentBody'),
      cancelLabel: context.l10n.text('cancel'),
      confirmLabel: context.l10n.text('confirm'),
    );
    if (accepted != true || !mounted) return;
    final result = await widget.service.unlinkPayment(
      widget.statement.id,
      row.id,
    );
    if (!mounted) return;
    if (result is! ApplicationSuccess<void>) {
      _message(context.l10n.text('paymentSettlementSaveFailed'));
      return;
    }
    final refreshed = await widget.service.rows(widget.statement.id);
    if (!mounted) return;
    if (refreshed case ApplicationSuccess<List<StatementRow>>(
      value: final values,
    )) {
      setState(() => _rows = values);
      unawaited(_refreshMatches());
    }
  }

  Widget _extractionSummary(BuildContext context, String status) {
    final evidence = widget.reconciliation;
    final details = <String>[context.l10n.text(status)];
    if (evidence != null) {
      if (evidence['statementCompleteDocument'] != 'true') {
        details.add(context.l10n.text('statementPartialExtraction'));
      }
      final currency = evidence['statementCurrency'];
      for (final (key, label) in [
        ('statementPurchases', 'statementExtractedPurchases'),
        ('statementPayments', 'statementExtractedPayments'),
        ('statementFees', 'statementExtractedFees'),
        ('statementInterest', 'statementExtractedInterest'),
        ('statementNetActivity', 'statementExtractedNetActivity'),
      ]) {
        final amount = evidence[key];
        if (currency != null && amount != null) {
          details.add('${context.l10n.text(label)} · $currency $amount');
        }
      }
    }
    return Text(details.join('\n'));
  }

  bool _validSettlementPeriod(String start, String end) {
    final from = LocalStatementExtractor.parseDate(start);
    final to = LocalStatementExtractor.parseDate(end);
    return from != null &&
        to != null &&
        !to.isBefore(from) &&
        from.toIso8601String().substring(0, 10) == start &&
        to.toIso8601String().substring(0, 10) == end;
  }

  Future<void> _edit(StatementRow row) async {
    final current = await _authoritativeRowForAction(row);
    if (current == null) return;
    row = current;
    final initialCurrency = await _statementCurrencyInputValue(row.currency);
    if (!mounted) return;
    final date = TextEditingController(
      text: row.transactionDate?.toIso8601String().substring(0, 10),
    );
    final postingDate = TextEditingController(
      text: row.postingDate?.toIso8601String().substring(0, 10),
    );
    final description = TextEditingController(text: row.description);
    final amount = TextEditingController(text: row.amount);
    final currency = TextEditingController(text: initialCurrency);
    var direction = row.direction;
    var subcategoryId = row.subcategoryId;
    var categoryId = row.categoryId;
    var merchantId = row.merchantId;
    var merchantSelected = false;
    var rememberMerchantMapping =
        row.sourceContext?.contains('merchantMappingPending') == true &&
        row.merchantId != null;
    var tagIds = row.tagIds.toSet();
    final accepted = await showButlerlyBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => ButlerlySheet(
          title: Text(context.l10n.text('correctExtractedRow')),
          content: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: ButlerlySpacing.small,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children:
                  [
                        Text(row.originalText),
                        TextField(
                          inputFormatters: AppLockWorkspace.textInputFormatters(
                            context,
                          ),
                          controller: date,
                          decoration: InputDecoration(
                            labelText: context.l10n.text('dateFormat'),
                          ),
                        ),
                        TextField(
                          inputFormatters: AppLockWorkspace.textInputFormatters(
                            context,
                          ),
                          controller: postingDate,
                          decoration: InputDecoration(
                            labelText: context.l10n.text('postingDateFormat'),
                          ),
                        ),
                        TextField(
                          inputFormatters: AppLockWorkspace.textInputFormatters(
                            context,
                          ),
                          controller: description,
                          decoration: InputDecoration(
                            labelText: context.l10n.text('description'),
                          ),
                        ),
                        ButlerlyMerchantSelector(
                          merchants: widget.masterData.merchants,
                          value: merchantId,
                          label: context.l10n.text('merchant'),
                          clearLabel: context.l10n.text('clear'),
                          createTooltip: context.l10n.text('create'),
                          onChanged: (value) => setDialogState(() {
                            merchantId = value;
                            merchantSelected = true;
                            // An intentional merchant correction is the
                            // only case where remembering is preselected.
                            rememberMerchantMapping =
                                value != null && merchantSelected;
                          }),
                        ),
                        if (merchantId != null &&
                            (merchantSelected ||
                                row.sourceContext?.contains(
                                      'merchantMappingPending',
                                    ) ==
                                    true))
                          CheckboxListTile(
                            value: rememberMerchantMapping,
                            contentPadding: EdgeInsets.zero,
                            onChanged: (value) => setDialogState(
                              () => rememberMerchantMapping = value ?? false,
                            ),
                            title: Text(
                              context.l10n.text('rememberMerchantMapping'),
                            ),
                            subtitle: Text(
                              context.l10n.text(
                                'rememberMerchantMappingDescription',
                              ),
                            ),
                          ),
                        ButlerlyCategorySelector(
                          categories: widget.masterData.categories,
                          masterData: widget.masterData.presentation,
                          value: categoryId,
                          label: context.l10n.text('category'),
                          clearLabel: context.l10n.text('clear'),
                          onChanged: (value) => setDialogState(() {
                            categoryId = value;
                            subcategoryId = null;
                          }),
                        ),
                        ButlerlySubcategorySelector(
                          categories: widget.masterData.categories,
                          masterData: widget.masterData.presentation,
                          parentId: categoryId,
                          value: subcategoryId,
                          label: context.l10n.text('subcategory'),
                          clearLabel: context.l10n.text('clear'),
                          onChanged: (value) =>
                              setDialogState(() => subcategoryId = value),
                        ),
                        ButlerlyTagPicker(
                          tags: widget.masterData.tags,
                          masterData: widget.masterData.presentation,
                          selected: tagIds,
                          searchLabel: context.l10n.text('search'),
                          createLabel: context.l10n.text('create'),
                          onChanged: (value) =>
                              setDialogState(() => tagIds = value),
                        ),
                        TextField(
                          inputFormatters: AppLockWorkspace.textInputFormatters(
                            context,
                          ),
                          controller: amount,
                          decoration: InputDecoration(
                            labelText: context.l10n.text('amount'),
                          ),
                        ),
                        TextField(
                          inputFormatters: AppLockWorkspace.textInputFormatters(
                            context,
                          ),
                          controller: currency,
                          decoration: InputDecoration(
                            labelText: context.l10n.text('currency'),
                          ),
                        ),
                        ButlerlySelectField<TransactionDirection>(
                          value: TransactionDirection.values
                              .where(
                                (value) =>
                                    value.name == direction &&
                                    value != TransactionDirection.adjustment,
                              )
                              .firstOrNull,
                          label: context.l10n.text('direction'),
                          entries: [
                            for (final value in [
                              TransactionDirection.expense,
                              TransactionDirection.income,
                              TransactionDirection.refund,
                              TransactionDirection.transfer,
                            ])
                              DropdownMenuEntry(
                                value: value,
                                label: _statementDirectionLabel(
                                  context,
                                  value.name,
                                ),
                              ),
                          ],
                          onChanged: (value) =>
                              setDialogState(() => direction = value?.name),
                          onClear: direction == null
                              ? null
                              : () => setDialogState(() => direction = null),
                          clearTooltip: context.l10n.text('clear'),
                        ),
                      ]
                      .expand((child) sync* {
                        yield child;
                        yield const SizedBox(height: ButlerlySpacing.small);
                      })
                      .toList(growable: false),
            ),
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed:
                  direction == null ||
                      direction == TransactionDirection.adjustment.name
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(context.l10n.text('saveCorrections')),
            ),
          ],
        ),
      ),
    );
    if (accepted != true) return;
    String? normalizedAmount;
    try {
      final parsedAmount = DecimalValue.parse(amount.text.trim());
      normalizedAmount = DecimalValue.fromParts(
        coefficient: parsedAmount.coefficient.abs(),
        scale: parsedAmount.scale,
      ).toString();
    } on DomainValidationException {
      normalizedAmount = null;
    }
    final correctedDate = LocalStatementExtractor.parseDate(date.text.trim());
    final correctedPostingDate = LocalStatementExtractor.parseDate(
      postingDate.text.trim(),
    );
    final correctedCurrency =
        RegExp(r'^[A-Za-z]{3}$').hasMatch(currency.text.trim())
        ? currency.text.trim().toUpperCase()
        : null;
    final correctionContext = {
      for (final part in (row.sourceContext ?? 'Local extraction').split(';'))
        if (part.trim().isNotEmpty) part.trim(),
    };
    if (merchantSelected) {
      correctionContext.removeAll(const {
        'merchantInferred',
        'merchantExplicitlySelected',
        'merchantExplicitlyCleared',
      });
      if (merchantId == null) {
        correctionContext.add('merchantExplicitlyCleared');
      } else {
        correctionContext.add('merchantExplicitlySelected');
      }
    }
    correctionContext.add('user corrected');
    final corrected = StatementRow(
      id: row.id,
      statementId: row.statementId,
      position: row.position,
      originalText: row.originalText,
      transactionDate: correctedDate,
      postingDate: correctedPostingDate,
      description: description.text.trim(),
      merchantDescriptor: row.merchantDescriptor,
      amount: normalizedAmount,
      currency: correctedCurrency,
      direction: direction,
      kind: switch (direction) {
        'transfer' => StatementRowKind.payment,
        'refund' => StatementRowKind.refund,
        _
            when row.kind == StatementRowKind.payment ||
                row.kind == StatementRowKind.refund =>
          StatementRowKind.other,
        _ => row.kind,
      },
      confidence: row.confidence,
      sourceContext: correctionContext.join('; '),
      status:
          correctedDate != null &&
              normalizedAmount != null &&
              correctedCurrency != null &&
              direction != null
          ? StatementRowStatus.pending
          : StatementRowStatus.unresolved,
      categoryId: categoryId,
      subcategoryId: subcategoryId,
      merchantId: merchantSelected ? merchantId : row.merchantId,
      tagIds: tagIds.toList(growable: false),
      paymentSourceId: row.paymentSourceId,
      sourceReferenceId: row.sourceReferenceId,
      reviewReason: row.reviewReason,
      dispositionReason: 'userCorrected',
      createdAt: row.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    _reportManualFailure(
      await widget.service.correctAndRememberMerchant(
        corrected,
        rememberMapping: rememberMerchantMapping,
        expectedUpdatedAt: row.updatedAt,
      ),
      'statementManualDispositionFailed',
    );
    if (mounted) await _refreshMatches();
  }

  Future<void> _act(StatementRow row, StatementRowStatus status) async {
    if (_sourceId == null) return;
    final current = await _authoritativeRowForAction(row);
    if (current == null) return;
    row = current;
    if (status == StatementRowStatus.saved) {
      final rawStrict = await widget.service.duplicates(row);
      if (!mounted) return;
      if (rawStrict is! ApplicationSuccess<DuplicateTransactionCheckResult>) {
        _message(context.l10n.text('statementDuplicateCheckUnavailable'));
        return;
      }
      final hasDuplicateEvidence = rawStrict.value.candidates.isNotEmpty;
      final strict = hasDuplicateEvidence
          ? await widget.service.duplicates(row, eligibleForSource: _sourceId)
          : rawStrict;
      if (!mounted) return;
      if (strict is ApplicationFailure<DuplicateTransactionCheckResult>) {
        _message(context.l10n.text('statementDuplicateCheckUnavailable'));
        return;
      }
      if (strict case ApplicationSuccess<DuplicateTransactionCheckResult>(
        value: final duplicate,
      ) when duplicate.requiresConfirmation) {
        final matches = await widget.service.likelyMatches(
          row,
          _sourceId!,
          linkableOnly: true,
        );
        if (!mounted) return;
        if (matches
            is! ApplicationSuccess<List<ReconciliationMatchCandidate>>) {
          _message(context.l10n.text('statementDuplicateCheckUnavailable'));
          return;
        }
        final targets = {
          for (final match in matches.value)
            match.transaction.id: DuplicateTransactionCandidate(
              transaction: match.transaction,
              confidence: match.assessment.score,
              matchingReasons: match.assessment.reasons,
            ),
          for (final candidate in duplicate.candidates)
            candidate.transaction.id: candidate,
        };
        final proposed = TransactionDto(
          id: '__statement-proposed__',
          amount: row.amount!,
          currency: row.currency!,
          direction: row.direction!,
          status: TransactionStatus.active.name,
          reviewState: TransactionReviewState.clear.name,
          transactionDate: row.transactionDate!.toIso8601String().substring(
            0,
            10,
          ),
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          description: row.description,
          rawCounterparty: row.originalText,
          paymentSourceId: row.paymentSourceId ?? _sourceId,
          merchantId: row.merchantId,
          categoryId: row.categoryId,
          tagIds: row.tagIds,
        );
        final decision =
            await showButlerlyBottomSheet<ButlerlyDuplicateConfirmationResult>(
              context: context,
              builder: (_) => ButlerlyDuplicateTransactionConfirmation(
                proposed: proposed,
                candidates: targets.values.toList(),
                paymentSourceLabels: {
                  for (final source in _sources)
                    source.id.value: source.lastFour == null
                        ? (source.displayIdentity ?? source.name)
                        : '${source.displayIdentity ?? source.name} ••••${source.lastFour}',
                },
                onDecision: (value) => Navigator.pop(context, value),
              ),
            );
        if (!mounted || decision == null) return;
        if (decision.decision == ButlerlyDuplicateDecision.useExisting &&
            decision.selectedTransactionId != null) {
          await _writeManualRow(
            row,
            (current) =>
                widget.service.link(current, decision.selectedTransactionId!),
            'statementManualLinkFailed',
            linkTarget: decision.selectedTransactionId,
          );
        } else if (decision.decision ==
            ButlerlyDuplicateDecision.continueAnyway) {
          final source = _sourceId!;
          await _writeManualRow(
            row,
            (current) =>
                widget.service.save(current, source, allowCreateNew: true),
            'statementManualSaveFailed',
          );
        }
      } else {
        final matches = await widget.service.likelyMatches(
          row,
          _sourceId!,
          linkableOnly: true,
        );
        if (!mounted) return;
        if (matches is ApplicationFailure<List<ReconciliationMatchCandidate>>) {
          _message(context.l10n.text('statementDuplicateCheckUnavailable'));
          return;
        }
        if (matches case ApplicationSuccess<List<ReconciliationMatchCandidate>>(
          value: final values,
        ) when values.isNotEmpty) {
          final finance = services.isRegistered<FinanceServices>()
              ? services<FinanceServices>()
              : null;
          final languageCode = Localizations.localeOf(context).languageCode;
          final masterData = finance == null
              ? const TransactionMasterData()
              : await TransactionMasterData.load(
                  finance,
                  languageCode: languageCode,
                );
          if (!mounted) return;
          final paymentSourceNames = {
            for (final source in _sources)
              source.id.value: paymentSourceDisplayLabel(source),
          };
          final decision =
              await showButlerlyBottomSheet<StatementReconciliationDecision>(
                context: context,
                builder: (_) => ButlerlySheet(
                  title: Text(
                    context.l10n.text('statementReconciliationTitle'),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(context.l10n.text('statementReconciliationPrompt')),
                      const SizedBox(height: ButlerlySpacing.compact),
                      ButlerlyTransactionList(
                        children: [
                          for (final candidate in values)
                            TransactionRow(
                              transaction: candidate.transaction,
                              masterData: masterData,
                              paymentSourceNames: paymentSourceNames,
                              showDate: true,
                              supportingContent: Text(
                                '${context.l10n.text('reconciliationScore', {'score': candidate.assessment.score.toStringAsFixed(2)})}\n${localizedReconciliationReasons(context, candidate.assessment.reasons)}${candidate.assessment.conflicts.isEmpty ? '' : '\n${localizedReconciliationConflicts(context, candidate.assessment.conflicts)}'}',
                                style: context.transactionItemMetadata,
                              ),
                              onTap: () => Navigator.pop(
                                context,
                                LinkStatementReconciliation(
                                  candidate.transaction.id,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(
                        context,
                        const CreateStatementSeparately(),
                      ),
                      child: Text(context.l10n.text('createSeparately')),
                    ),
                    ButlerlyCancelButton(
                      onPressed: () => Navigator.pop(
                        context,
                        const CancelStatementReconciliation(),
                      ),
                      child: Text(context.l10n.text('cancel')),
                    ),
                  ],
                ),
              );
          if (decision is LinkStatementReconciliation) {
            await _writeManualRow(
              row,
              (current) => widget.service.link(current, decision.transactionId),
              'statementManualLinkFailed',
              linkTarget: decision.transactionId,
            );
          } else if (decision is CreateStatementSeparately) {
            final source = _sourceId!;
            await _writeManualRow(
              row,
              (current) =>
                  widget.service.save(current, source, allowCreateNew: true),
              'statementManualSaveFailed',
            );
          }
        } else {
          final source = _sourceId!;
          final assessment = await widget.service.assessMatches(
            [row],
            source,
            includeDeferred: true,
          );
          if (!mounted || source != _sourceId) return;
          if (assessment
              is! ApplicationSuccess<Map<String, StatementMatchAssessment>>) {
            _message(context.l10n.text('statementAssessmentFailed'));
            return;
          }
          final unfiltered = await widget.service.likelyMatches(row, source);
          if (!mounted || source != _sourceId) return;
          if (unfiltered
              is! ApplicationSuccess<List<ReconciliationMatchCandidate>>) {
            _message(context.l10n.text('statementDuplicateCheckUnavailable'));
            return;
          }
          final needsSeparateConfirmation =
              hasDuplicateEvidence ||
              unfiltered.value.isNotEmpty ||
              assessment.value[row.id]?.reviewReason ==
                  'statementDuplicateCandidate';
          if (needsSeparateConfirmation) {
            final confirmed = await showButlerlyConfirmationSheet(
              context: context,
              title: context.l10n.text('statementReconciliationTitle'),
              message: context.l10n.text('statementDuplicateCandidate'),
              cancelLabel: context.l10n.text('cancel'),
              confirmLabel: context.l10n.text('createSeparately'),
            );
            if (confirmed != true || !mounted || source != _sourceId) return;
          }
          await _writeManualRow(
            row,
            (current) => widget.service.save(
              current,
              source,
              allowCreateNew: needsSeparateConfirmation,
            ),
            'statementManualSaveFailed',
          );
        }
      }
    } else {
      _reportManualFailure(
        await widget.service.setDisposition(row, status),
        'statementManualDispositionFailed',
      );
    }
    final refreshed = await widget.service.rows(widget.statement.id);
    if (!mounted) return;
    if (refreshed case ApplicationSuccess<List<StatementRow>>(
      value: final values,
    )) {
      setState(() => _rows = values);
      unawaited(_refreshMatches());
    }
  }

  Future<void> _toggleSkipRestore(StatementRow row) async {
    _reportManualFailure(
      await widget.service.toggleSkipRestore(row),
      'statementManualDispositionFailed',
    );
    final refreshed = await widget.service.rows(widget.statement.id);
    if (!mounted) return;
    if (refreshed case ApplicationSuccess<List<StatementRow>>(:final value)) {
      setState(() => _rows = value);
      unawaited(_refreshMatches());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: widget.onClose == null
          ? null
          : ButlerlyPanelCloseButton(
              buttonKey: const ValueKey('desktop-statement-close'),
              onPressed: widget.onClose,
            ),
      title: Text(context.l10n.text('reviewStatementImport')),
      actions: [
        if (widget.onClose == null)
          IconButton(
            key: const ValueKey('statement-review-header-abandon'),
            onPressed: _abandonImport,
            tooltip: context.l10n.text('abandonStatementImport'),
            icon: const Icon(Icons.close),
          ),
        const ButlerlyContextHelpButton(articleId: 'ch-10'),
      ],
    ),
    bottomNavigationBar: widget.onClose == null
        ? null
        : ButlerlyDesktopPanelFooter(
            child: StatementReviewFooterActions(
              desktop: true,
              onAbandon: _abandonImport,
              onImport: _sourceId == null || _rows.isEmpty
                  ? null
                  : _importBatch,
            ),
          ),
    body: ButlerlyResponsiveBody(
      contentKey: const ValueKey('statement-review-content'),
      child: ListView(
        padding: const EdgeInsets.all(ButlerlySpacing.pagePadding),
        children: [
          if (widget.statement.institution != null ||
              widget.statement.maskedAccountIdentifier != null ||
              widget.statement.periodStart != null)
            Card(
              child: ListTile(
                title: Text(
                  statementDisplayTitle(context, widget.statement, _sources),
                ),
                subtitle: Text(
                  [
                    if (widget.statement.maskedAccountIdentifier != null)
                      widget.statement.maskedAccountIdentifier!,
                    if (widget.statement.periodStart != null &&
                        widget.statement.periodEnd != null)
                      '${widget.statement.periodStart!.toIso8601String().substring(0, 10)} – '
                          '${widget.statement.periodEnd!.toIso8601String().substring(0, 10)}',
                  ].join(' · '),
                ),
              ),
            ),
          const SizedBox(height: ButlerlySpacing.compact),
          _ProgressSummary(rows: _rows),
          if (_matching) Text(context.l10n.text('statementMatchingInProgress')),
          if (_matchFailed)
            TextButton(
              onPressed: _refreshMatches,
              child: Text(context.l10n.text('statementAssessmentFailed')),
            ),
          if (_matches.isNotEmpty)
            Wrap(
              spacing: ButlerlySpacing.compact,
              children: [
                ChoiceChip(
                  label: Text('${context.l10n.text('all')} (${_rows.length})'),
                  selected: _matchFilter == null,
                  onSelected: (_) => setState(() => _matchFilter = null),
                ),
                for (final status in StatementMatchStatus.values)
                  ChoiceChip(
                    label: Text(
                      '${_matchLabel(context, status)} (${_matches.values.where((row) => row.status == status).length})',
                    ),
                    selected: _matchFilter == status,
                    onSelected: (selected) =>
                        setState(() => _matchFilter = selected ? status : null),
                  ),
              ],
            ),
          const SizedBox(height: ButlerlySpacing.sectionSpacing),
          if (_sourceLocked)
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(
                _sources
                        .where((source) => source.id.value == _sourceId)
                        .map(paymentSourceDisplayLabel)
                        .firstOrNull ??
                    context.l10n.text('paymentSource'),
              ),
              subtitle: Text(
                context.l10n.text('statementConfirmedSourceLocked'),
              ),
            )
          else
            ButlerlyPaymentSourceSelector(
              value: _sourceId,
              label: '${context.l10n.text('paymentSource')} *',
              clearLabel: context.l10n.text('clear'),
              sources: _sources,
              onChanged: (value) async {
                if (value == _sourceId) return;
                if (_sourceLocked) {
                  _message(
                    context.l10n.text('statementConfirmedSourceLocked'),
                    status: ButlerlyToastStatus.information,
                  );
                  return;
                }
                if (value == null) {
                  setState(() => _sourceId = null);
                  unawaited(_refreshMatches());
                  return;
                }
                final assigned = await widget.service.assignSource(
                  widget.statement.id,
                  value,
                );
                if (!context.mounted) return;
                if (assigned is ApplicationSuccess<void>) {
                  await _refreshAssignedSource(value);
                } else {
                  _message(context.l10n.text('sourceCreatedCouldNotBeLinked'));
                }
              },
            ),
          const SizedBox(height: ButlerlySpacing.standard),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _sourceLocked ? null : _createSource,
              icon: const Icon(Icons.add_card_outlined),
              label: Text(context.l10n.text('createNewPaymentSource')),
            ),
          ),
          const SizedBox(height: ButlerlySpacing.compact),
          if (widget.statement.extractionMessage case final message?
              when message.startsWith('statementReconciliation'))
            Padding(
              padding: const EdgeInsets.only(bottom: ButlerlySpacing.cardGap),
              child: _extractionSummary(context, message),
            ),
          if (_rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: ButlerlySpacing.sectionSpacing,
              ),
              child: Text(
                widget.statement.extractionMessage == null
                    ? context.l10n.text('statementNoRows')
                    : _statementStatusLabel(
                        context,
                        widget.statement.extractionMessage,
                      ),
                style: context.transactionItemMetadata,
                textAlign: TextAlign.center,
              ),
            ),
          for (final row in _rows.where(
            (row) =>
                _matchFilter == null ||
                _matches[row.id]?.status == _matchFilter,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: ButlerlySpacing.cardGap),
              child: ButlerlyCard(
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(ButlerlySpacing.cardPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.description ?? row.originalText,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (widget.masterData.presentation.merchantName(
                            row.merchantId,
                          )
                          case final merchantName?
                          when merchantName != row.description)
                        Text(merchantName),
                      Text(
                        [
                          if (row.transactionDate != null ||
                              row.kind != StatementRowKind.payment ||
                              row.postingDate == null)
                            row.transactionDate?.toIso8601String().substring(
                                  0,
                                  10,
                                ) ??
                                context.l10n.text('dateNeedsReview'),
                          if (row.postingDate case final posting?)
                            '${context.l10n.text('postingDate')} ${posting.toIso8601String().substring(0, 10)}',
                          row.currency ??
                              context.l10n.text('currencyNeedsReview'),
                          row.amount ?? context.l10n.text('amountNeedsReview'),
                          _statementDirectionLabel(context, row.direction),
                          if (_matches[row.id] case final assessment?)
                            _matchLabel(context, assessment.status)
                          else
                            _statementRowStatusLabel(context, row.status),
                        ].join(' · '),
                      ),
                      if (_matches[row.id]?.reviewReason case final reason?)
                        Text(context.l10n.text(reason)),
                      if (_missingStatementEvidence.contains(row.id))
                        TextButton(
                          onPressed: () => _repairConfirmedEvidence(row),
                          child: Text(
                            context.l10n.text('retryStatementEvidence'),
                          ),
                        ),
                      if (_matches[row.id]?.transaction case final transaction?)
                        ListTile(
                          title: Text(
                            transaction.description ??
                                transaction.rawCounterparty ??
                                context.l10n.text('statementMatchFound'),
                          ),
                          subtitle: Text(
                            [
                              ?transaction.transactionDate,
                              transaction.currency,
                              transaction.amount,
                            ].join(' · '),
                          ),
                          onTap: () => _act(row, StatementRowStatus.saved),
                        ),
                      if (row.status == StatementRowStatus.settled)
                        Align(
                          alignment: Alignment.centerRight,
                          child: ButlerlyCompactActionButton(
                            onPressed: () => _unlinkPayment(row),
                            icon: Icons.link_off,
                            child: Text(
                              context.l10n.text('statementUnlinkPayment'),
                            ),
                          ),
                        ),
                      if (row.status == StatementRowStatus.pending ||
                          row.status == StatementRowStatus.unresolved ||
                          row.status == StatementRowStatus.deferred ||
                          row.status == StatementRowStatus.skipped)
                        Align(
                          alignment: Alignment.centerRight,
                          child: ButlerlyButtonBar(
                            alignment: ButlerlyButtonBarAlignment.end,
                            density: ButlerlyButtonBarDensity.compact,
                            spacing: ButlerlyButtonBarSpacing.none,
                            children: [
                              if (row.status == StatementRowStatus.deferred)
                                ButlerlyCompactActionButton(
                                  onPressed: () => _edit(row),
                                  icon: Icons.history,
                                  child: Text(
                                    context.l10n.text('statementResumeReview'),
                                  ),
                                )
                              else if (row.status != StatementRowStatus.skipped)
                                ButlerlyCompactActionButton(
                                  onPressed: () => _edit(row),
                                  icon: Icons.edit_outlined,
                                  child: Text(context.l10n.text('edit')),
                                ),
                              if (row.kind == StatementRowKind.payment &&
                                  (row.status == StatementRowStatus.pending ||
                                      row.status ==
                                          StatementRowStatus.deferred ||
                                      row.status ==
                                          StatementRowStatus.unresolved))
                                ButlerlyCompactActionButton(
                                  onPressed:
                                      _sourceId == null ||
                                          row.effectiveDate == null ||
                                          row.amount == null ||
                                          row.currency == null
                                      ? null
                                      : () => _settlePayment(row),
                                  icon: Icons.payments_outlined,
                                  child: Text(
                                    context.l10n.text('paymentSettlement'),
                                  ),
                                ),
                              if (row.status != StatementRowStatus.skipped &&
                                  row.kind != StatementRowKind.payment)
                                ButlerlyCompactActionButton(
                                  onPressed:
                                      _sourceId != null &&
                                          row.transactionDate != null &&
                                          row.amount != null &&
                                          row.currency != null &&
                                          row.direction != null &&
                                          row.kind !=
                                              StatementRowKind.payment &&
                                          row.direction !=
                                              TransactionDirection.transfer.name
                                      ? () =>
                                            _act(row, StatementRowStatus.saved)
                                      : null,
                                  icon: Icons.save_outlined,
                                  child: Text(context.l10n.text('save')),
                                ),
                              if (row.status != StatementRowStatus.skipped)
                                ButlerlyCompactActionButton(
                                  onPressed: () =>
                                      _act(row, StatementRowStatus.deferred),
                                  icon: Icons.schedule_outlined,
                                  child: Text(context.l10n.text('later')),
                                ),
                              ButlerlyCompactActionButton(
                                onPressed: () => _toggleSkipRestore(row),
                                icon: row.status == StatementRowStatus.skipped
                                    ? Icons.restore_outlined
                                    : Icons.skip_next_outlined,
                                child: Text(
                                  row.status == StatementRowStatus.skipped
                                      ? context.l10n.text('restore')
                                      : context.l10n.text('skip'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (widget.onClose == null)
            Padding(
              padding: const EdgeInsets.only(
                top: ButlerlySpacing.micro,
                bottom: ButlerlySpacing.bottomActionSpacing,
              ),
              child: SafeArea(
                top: false,
                child: StatementReviewFooterActions(
                  desktop: false,
                  onAbandon: _abandonImport,
                  onImport: _sourceId == null || _rows.isEmpty
                      ? null
                      : _importBatch,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Only desktop splits show Abandon beside Import Data at the bottom.
class StatementReviewFooterActions extends StatelessWidget {
  const StatementReviewFooterActions({
    required this.desktop,
    required this.onAbandon,
    required this.onImport,
    super.key,
  });

  final bool desktop;
  final VoidCallback onAbandon;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    final importButton = FilledButton.icon(
      key: const ValueKey('statement-review-import-data'),
      onPressed: onImport,
      icon: const Icon(Icons.download_done_outlined),
      label: Text(context.l10n.text('importData')),
    );
    if (!desktop) return importButton;
    return Row(
      children: [
        Expanded(
          child: ButlerlyDestructiveButton(
            key: const ValueKey('statement-review-footer-abandon'),
            onPressed: onAbandon,
            child: Text(context.l10n.text('abandonStatementImport')),
          ),
        ),
        const SizedBox(width: ButlerlySpacing.small),
        Expanded(child: importButton),
      ],
    );
  }
}

class _ProgressSummary extends StatelessWidget {
  const _ProgressSummary({required this.rows});
  final List<StatementRow> rows;

  @override
  Widget build(BuildContext context) {
    int count(StatementRowStatus status) =>
        rows.where((row) => row.status == status).length;
    return Text(
      '${context.l10n.text('statementRows')}: ${rows.length}  '
      '${context.l10n.text('statementSaved')}: ${count(StatementRowStatus.saved)}  '
      '${context.l10n.text('statementLinked')}: ${count(StatementRowStatus.linked)}  '
      '${context.l10n.text('statementNeedsReview')}: '
      '${count(StatementRowStatus.pending) + count(StatementRowStatus.unresolved)}  '
      '${context.l10n.text('statementSkipped')}: ${count(StatementRowStatus.skipped)}',
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}
