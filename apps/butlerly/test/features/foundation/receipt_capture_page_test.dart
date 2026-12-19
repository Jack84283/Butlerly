import 'dart:async';
import 'dart:io';

import 'package:butlerly/core/audio/butlerly_sound_feedback.dart';
import 'package:butlerly/core/data/local_data_manager.dart';
import 'package:butlerly/core/database/local_database.dart';
import 'package:butlerly/core/di/finance_services.dart';
import 'package:butlerly/core/evidence/local_evidence_store.dart';
import 'package:butlerly/core/evidence/local_ocr_service.dart';
import 'package:butlerly/core/logging/app_logger.dart';
import 'package:butlerly/design_system/components/butlerly_transaction_controls.dart';
import 'package:butlerly/features/foundation/presentation/receipt_capture_page.dart';
import 'package:butlerly/features/foundation/presentation/transaction_master_data.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import '../transactions/transaction_lifecycle_test.dart'
    show
        MemoryCategories,
        MemoryEvidence,
        MemoryMerchantAliases,
        MemoryMerchants,
        MemoryPaymentSources,
        MemoryTags,
        MemoryUserPreferences;

void main() {
  testWidgets('receipt merchant inference follows source and explicit choice', (
    tester,
  ) async {
    final source = PaymentSource(
      id: PaymentSourceId('scoped-card'),
      name: 'Card',
      type: PaymentSourceType.card,
    );
    final merchant = Merchant(
      id: MerchantId('scoped-merchant'),
      name: 'Warehouse',
      aliases: [
        MerchantAlias(
          id: MerchantAliasId('scoped-receipt-alias'),
          merchantId: MerchantId('scoped-merchant'),
          alias: 'Test Merchant',
          paymentSourceId: source.id,
          provenance: MerchantAliasProvenance.userConfirmed,
          createdAt: DateTime.utc(2026, 9, 1),
          updatedAt: DateTime.utc(2026, 9, 1),
        ),
      ],
    );
    final sources = MemoryPaymentSources();
    final merchants = MemoryMerchants();
    final aliases = MemoryMerchantAliases();
    await sources.save(source);
    await merchants.save(merchant);
    final finance = FinanceServices(
      _ReceiptTransactionRepository(),
      sources,
      merchants,
      MemoryCategories(),
      MemoryTags(),
      MemoryEvidence(),
      MemoryUserPreferences(),
      merchantAliases: aliases,
    );
    final path = _fixturePath();
    _resetView(tester);
    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => XFile(path, name: 'receipt.png'),
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(path),
          preparePendingReceipt: (_, _) async {},
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: () async => ReceiptCaptureInitialData(
            preference: null,
            snapshot: TransactionMasterDataSnapshot(
              presentation: const TransactionMasterData(),
              merchants: [merchant],
              categories: const [],
              tags: const [],
              paymentSources: [source],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _captureAndAcceptReceipt(tester);
    ButlerlyMerchantSelector selector() =>
        tester.widget(find.byType(ButlerlyMerchantSelector));
    ButlerlyPaymentSourceSelector paymentSelector() =>
        tester.widget(find.byType(ButlerlyPaymentSourceSelector));
    expect(selector().value, isNull);
    paymentSelector().onChanged(source.id.value);
    await tester.pumpAndSettle();
    expect(selector().value, merchant.id.value);
    paymentSelector().onChanged(null);
    await tester.pumpAndSettle();
    expect(selector().value, isNull);
    selector().onChanged(merchant.id.value);
    await tester.pumpAndSettle();
    expect(selector().value, merchant.id.value);
    paymentSelector().onChanged(source.id.value);
    await tester.pumpAndSettle();
    expect(selector().value, merchant.id.value);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    selector().onChanged(null);
    await tester.pumpAndSettle();
    expect(selector().value, isNull);
    expect(aliases.values, isEmpty);
  });

  for (final scenario in [
    'new',
    'recovered attachment',
    'corrected OCR',
    'opt-out',
    'attachment failure',
    'target scope changed',
  ]) {
    testWidgets('receipt learning save boundary: $scenario', (tester) async {
      final gate = AnalysisConsistencyGate();
      final outsideMutation = Zone.current;
      final transactions = _ReceiptTransactionRepository();
      final sources = MemoryPaymentSources();
      final merchants = MemoryMerchants();
      final aliases = MemoryMerchantAliases();
      final source = PaymentSource(
        id: PaymentSourceId('learning-card'),
        name: 'Card',
        type: PaymentSourceType.card,
      );
      final selected = Merchant(
        id: MerchantId('confirmed-merchant'),
        name: 'Confirmed merchant',
      );
      final original = MerchantAlias(
        id: MerchantAliasId('statement-alias.original'),
        merchantId: MerchantId('original-owner'),
        alias: 'Test Merchant',
        paymentSourceId: source.id,
        provenance: MerchantAliasProvenance.userConfirmed,
        createdAt: DateTime.utc(2026, 9, 1),
        updatedAt: DateTime.utc(2026, 9, 1),
      );
      await sources.save(source);
      final changedScope = PaymentSourceId('changed-scope');
      await sources.save(
        PaymentSource(
          id: changedScope,
          name: 'Other card',
          type: PaymentSourceType.card,
        ),
      );
      await merchants.save(selected);
      if (scenario == 'corrected OCR') {
        await merchants.save(
          Merchant(
            id: original.merchantId,
            name: 'Original owner',
            aliases: [original],
          ),
        );
        await aliases.save(original);
      }
      final finance = FinanceServices(
        transactions,
        sources,
        merchants,
        MemoryCategories(),
        MemoryTags(),
        MemoryEvidence(),
        MemoryUserPreferences(),
        merchantAliases: aliases,
        consistencyGate: gate,
      );
      final recovered = scenario == 'recovered attachment';
      final failAttachment = scenario == 'attachment failure';
      final expectedLearn = scenario == 'new' || recovered;
      final path = _fixturePath();
      final pending = <PendingReceiptCapture>[];
      if (recovered) {
        final originalTarget = _receiptTransaction('learning-target');
        final target = originalTarget
            .assignMerchant(selected.id, originalTarget.updatedAt)
            .assignPaymentSource(source.id, originalTarget.updatedAt);
        await transactions.save(target);
        pending.add(
          PendingReceiptCapture(
            captureId: 'learning-recovery',
            transactionId: target.id.value,
            source: _preservedReceipt,
            plannedEvidence: _receiptEvidence('learning-evidence'),
          ),
        );
      }
      int? aliasesAtCompletion;
      int? aliasesAtQueuedBackup;
      Future<void>? queuedBackup;
      bool? routeResult;
      _resetView(tester);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => XFile(path, name: 'receipt.png'),
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(path),
          preparePendingReceipt: (_, _) async {},
          rebindPendingReceipt: (_, _) async {},
          markPendingReceiptCommitted: (_, _) async => true,
          attachPreserved: (id, _) async {
            if (scenario == 'target scope changed') {
              final target = transactions.values[id]!;
              await transactions.save(
                target.assignPaymentSource(changedScope, target.updatedAt),
              );
            }
            // A backup queued from outside the receipt mutation zone must
            // see the confirmed mapping, not the intermediate receipt alone.
            queuedBackup = outsideMutation.run(
              () => gate.runExclusive(() async {
                aliasesAtQueuedBackup = aliases.values.length;
              }),
            );
            return failAttachment
                ? null
                : _receiptEvidence('learning-evidence');
          },
          completePendingReceipt: (_) async {
            aliasesAtCompletion = aliases.values.length;
            return true;
          },
          listPendingReceiptCaptures: () async => pending,
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: () async => ReceiptCaptureInitialData(
            preference: null,
            snapshot: TransactionMasterDataSnapshot(
              presentation: const TransactionMasterData(),
              merchants: merchants.values.values.toList(),
              categories: const [],
              tags: const [],
              paymentSources: [source],
            ),
          ),
        ),
        onResult: (value) => routeResult = value,
      );
      if (recovered) {
        await tester.tap(find.widgetWithText(FilledButton, 'Resume receipt'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        for (var index = 0; index < 10; index++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      } else {
        await _captureAndAcceptReceipt(tester);
      }
      tester
          .widget<ButlerlyPaymentSourceSelector>(
            find.byType(ButlerlyPaymentSourceSelector),
          )
          .onChanged(source.id.value);
      await tester.pumpAndSettle();
      if (scenario == 'corrected OCR') {
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Description'),
          'Correct merchant descriptor',
        );
        await tester.pumpAndSettle();
      }
      tester
          .widget<ButlerlyMerchantSelector>(
            find.byType(ButlerlyMerchantSelector),
          )
          .onChanged(selected.id.value);
      await tester.pumpAndSettle();
      final remember = find.byType(CheckboxListTile);
      if (scenario == 'corrected OCR') {
        expect(remember, findsNothing);
      } else {
        expect(tester.widget<CheckboxListTile>(remember).value, isTrue);
        if (scenario == 'opt-out') {
          tester.widget<CheckboxListTile>(remember).onChanged!(false);
          await tester.pumpAndSettle();
        }
      }
      expect(aliases.values.length, scenario == 'corrected OCR' ? 1 : 0);
      await _scrollToAndTap(
        tester,
        find.widgetWithText(FilledButton, 'Save receipt transaction'),
      );
      await tester.pumpAndSettle();
      await queuedBackup;
      final expectedCount = expectedLearn || scenario == 'corrected OCR'
          ? 1
          : 0;
      expect(aliases.values, hasLength(expectedCount));
      expect(aliasesAtQueuedBackup, expectedCount);
      if (failAttachment) {
        expect(routeResult, isNull);
        expect(aliasesAtCompletion, isNull);
        expect(transactions.values, isEmpty);
      } else {
        expect(routeResult, isTrue);
        expect(aliasesAtCompletion, expectedCount);
        expect(transactions.values, hasLength(1));
        expect(transactions.values.values.single.merchantId, selected.id);
      }
      if (scenario == 'target scope changed') {
        expect(transactions.values.values.single.paymentSourceId, changedScope);
      }
      if (expectedLearn) {
        expect(aliases.values.values.single.merchantId, selected.id);
        expect(aliases.values.values.single.paymentSourceId, source.id);
      }
      if (scenario == 'corrected OCR') {
        expect(aliases.values.values.single.merchantId, original.merchantId);
        expect(
          transactions.values.values.single.rawCounterparty,
          'Test Merchant',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final (failure, message) in <(OcrFailureCode?, String)>[
    (null, 'Amount needs review'),
    (
      OcrFailureCode.unreadableSource,
      'The saved image could not be opened. You can enter the fields manually.',
    ),
    (
      OcrFailureCode.technicalFailure,
      'On-device text recognition failed. The image is saved and you can enter the fields manually.',
    ),
  ]) {
    testWidgets(
      'keeps preserved receipt editable after ${failure?.name ?? 'ambiguous OCR'}',
      (tester) async {
        final finance = _finance(_ReceiptTransactionRepository());
        final path = _fixturePath();
        var prepared = false;
        var discarded = false;
        _resetView(tester);
        await tester.pumpWidget(
          _localizedApp(
            ReceiptCapturePage(
              finance: finance,
              evidenceStore: _evidenceStore(finance),
              pickImage: (_) async => XFile(path, name: 'receipt.png'),
              preserveEvidence: (_) async => _preservedReceipt,
              fileForPreserved: (_) async => File(path),
              preparePendingReceipt: (_, _) async {
                prepared = true;
              },
              discardPreserved: (_) async {
                discarded = true;
              },
              completePendingReceipt: (_) async => true,
              ocr: (_) async {
                if (failure != null) {
                  throw OcrException(code: failure, stage: 'fixture');
                }
                return ReceiptTextParser.parse(r'''
Transaction Details
$499
Posted on November 23, 2026
DoorDash
Appears on your statement as:
DD *DOORDASHDASHPASS
Made on November 22, 2026
''');
              },
              loadInitialData: _emptyInitialData,
            ),
          ),
        );
        await tester.pump();
        await _captureAndAcceptReceipt(tester);
        expect(find.text(message), findsOneWidget);
        expect(find.text('499'), findsNothing);
        expect(prepared, isTrue);
        expect(discarded, isFalse);
        expect(File(path).existsSync(), isTrue);
        final amount = find.widgetWithText(TextFormField, 'Amount');
        await tester.ensureVisible(amount);
        await tester.enterText(amount, '4.99');
        expect(find.text('4.99'), findsOneWidget);
      },
    );
  }

  testWidgets('replacement receipt clears the preceding OCR currency', (
    tester,
  ) async {
    final finance = _finance(_ReceiptTransactionRepository());
    final path = _fixturePath();
    var scans = 0;
    _resetView(tester);
    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => XFile(path, name: 'receipt.png'),
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(path),
          preparePendingReceipt: (_, _) async {},
          cancelPendingReceiptCapture: (_) async => true,
          discardPreserved: (_) async {},
          ocr: (_) async => ++scans == 1
              ? ReceiptTextParser.parse(
                  'Transaction Details\nCurrency: CAD\nAmount: \$4.99',
                )
              : ReceiptTextParser.parse(
                  r'Transaction Details'
                  '\n'
                  r'$499',
                ),
          loadInitialData: _emptyInitialData,
        ),
      ),
    );
    await tester.pump();
    await _captureAndAcceptReceipt(tester);
    expect(find.text('CAD'), findsOneWidget);
    await _captureAndAcceptReceipt(tester, action: 'Replace');
    expect(find.text('CAD'), findsNothing);
    expect(find.text('USD'), findsOneWidget);
    expect(find.text('Amount needs review'), findsOneWidget);
  });

  testWidgets('shows aligned OCR text using image coordinates on iPhone', (
    tester,
  ) async {
    final finance = _finance(_ReceiptTransactionRepository());
    final path = _fixturePath();
    final source = XFile(path, name: 'receipt.png');

    _resetView(tester);
    // iOS deliberately lets the ancestor horizontal scroll gesture win over
    // SelectableText's text-selection drag recognizer.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(path),
          discardPreserved: (_) async {},
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          ocr: (_) async => ReceiptOcrResult(
            rawText: '9988\nCard\nMerchant\nAPPLE.COM/BILL',
            merchant: 'APPLE.COM/BILL',
            amount: '2.99',
            currency: 'USD',
            date: DateTime(2026, 11, 13),
            observations: const [
              OcrObservation(
                text: '9988',
                confidence: .9,
                bounds: OcrBounds(left: .45, top: .25, width: .11, height: .04),
                order: 0,
              ),
              OcrObservation(
                text: 'Card',
                confidence: .9,
                bounds: OcrBounds(left: .20, top: .25, width: .10, height: .04),
                order: 1,
              ),
              OcrObservation(
                text: 'Merchant',
                confidence: .9,
                bounds: OcrBounds(left: .20, top: .45, width: .20, height: .04),
                order: 2,
              ),
              OcrObservation(
                text: 'APPLE.COM/BILL',
                confidence: .9,
                bounds: OcrBounds(left: .45, top: .45, width: .35, height: .04),
                order: 3,
              ),
            ],
          ),
          loadInitialData: _emptyInitialData,
        ),
      ),
    );
    await tester.pump();
    await _captureAndAcceptReceipt(tester);
    await _scrollToAndTap(tester, find.text('Extracted source text'));
    await tester.pumpAndSettle();

    final preview = tester.widget<SelectableText>(
      find.byKey(const ValueKey('receipt-ocr-layout-preview')),
    );
    final lines = preview.data!.split('\n');
    expect(
      lines.singleWhere((line) => line.contains('Card')),
      matches(RegExp(r'Card\s+9988')),
    );
    expect(
      lines.singleWhere((line) => line.contains('Merchant')),
      matches(RegExp(r'Merchant\s+APPLE.COM/BILL')),
    );
    final horizontal = find.byKey(
      const ValueKey('receipt-ocr-horizontal-scroll'),
    );
    expect(horizontal, findsOneWidget);
    final horizontalScrollable = find.descendant(
      of: horizontal,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            (widget.axisDirection == AxisDirection.left ||
                widget.axisDirection == AxisDirection.right),
      ),
    );
    expect(horizontalScrollable, findsOneWidget);
    final scrollable = tester.state<ScrollableState>(horizontalScrollable);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(horizontal, const Offset(-150, 0));
    await tester.pumpAndSettle();
    // Debug globals are verified before addTearDown callbacks are invoked.
    debugDefaultTargetPlatformOverride = null;
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('consumes injected OCR and exposes missing date for review', (
    tester,
  ) async {
    final events = <String>[];
    final transactions = _ReceiptTransactionRepository();
    final finance = _finance(transactions);
    final fixturePath = _fixturePath();
    final source = XFile(fixturePath, name: 'receipt.png');
    final preserved = _preservedReceipt;

    _resetView(tester);

    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async {
            events.add('picker');
            return source;
          },
          preserveEvidence: (_) async {
            events.add('preserve');
            return preserved;
          },
          fileForPreserved: (_) async {
            events.add('fileForPreserved');
            final file = File(fixturePath);
            events.add('file-exists-${file.existsSync()}');
            return file;
          },
          discardPreserved: (_) async {},
          ocrRecognizer: _FakeOcrRecognizer(events),
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _emptyInitialData,
        ),
      ),
    );
    await tester.pump();
    await _captureAndAcceptReceipt(tester);

    expect(
      events,
      containsAllInOrder([
        'picker',
        'preserve',
        'fileForPreserved',
        'ocr-start',
        'ocr-complete',
      ]),
    );
    expect(find.text('Reading receipt'), findsNothing);
    expect(find.byType(TextFormField), findsWidgets);
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('12.34'), findsOneWidget);

    final saveReceipt = find.widgetWithText(
      FilledButton,
      'Save receipt transaction',
    );
    expect(saveReceipt, findsOneWidget);
    await _scrollToAndTap(tester, saveReceipt);
    await tester.pumpAndSettle();

    expect(find.text('Date needs review'), findsWidgets);
    expect(find.byType(CalendarDatePicker), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(tester.takeException(), isNull);

    // Leave the test with no modal route open so the next widget test starts
    // from the same navigation state as a real user flow.
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
  });

  testWidgets('receipt picker failure leaves a retryable page', (tester) async {
    final finance = _finance(_ReceiptTransactionRepository());

    _resetView(tester);
    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => throw StateError('picker unavailable'),
          loadInitialData: _emptyInitialData,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose from Photos'));
    await tester.pump();

    expect(
      find.text('Receipt capture could not be opened. Please retry.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'iPhone Files receipt picker accepts image UTIs and handles cancel or select',
    (tester) async {
      final finance = _finance(_ReceiptTransactionRepository());
      final path = _fixturePath();
      files.XTypeGroup? requestedTypes;
      String? preservedPath;
      var pickerCalls = 0;

      _resetView(tester);
      await tester.pumpWidget(
        _localizedApp(
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            openFile: (group) async {
              requestedTypes = group;
              pickerCalls++;
              // Cancelling Files must not display a capture error.
              if (pickerCalls == 1) return null;
              return files.XFile(path, name: 'receipt.png');
            },
            preserveEvidence: (source) async {
              preservedPath = source.path;
              return _preservedReceipt;
            },
            discardPreserved: (_) async {},
            loadInitialData: _emptyInitialData,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choose image from Files'));
      await tester.pumpAndSettle();
      expect(pickerCalls, 1);
      expect(requestedTypes?.uniformTypeIdentifiers, contains('public.image'));
      expect(
        requestedTypes?.extensions,
        containsAll(['jpg', 'jpeg', 'png', 'heic', 'webp']),
      );
      expect(
        find.text('Receipt capture could not be opened. Please retry.'),
        findsNothing,
      );

      await tester.tap(find.text('Choose image from Files'));
      await tester.pumpAndSettle();
      expect(pickerCalls, 2);
      expect(preservedPath, path);
      expect(find.text('Use receipt'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Retake / replace'));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'preserves a receipt before confirmation and cleans up explicit replacement',
    (tester) async {
      final events = <String>[];
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      final finance = _finance(_ReceiptTransactionRepository());

      _resetView(tester);
      await tester.pumpWidget(
        _localizedApp(
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            pickImage: (_) async => source,
            preserveEvidence: (_) async {
              events.add('preserve');
              return _preservedReceipt;
            },
            discardPreserved: (_) async => events.add('discard'),
            loadInitialData: _emptyInitialData,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Choose from Photos'));
      await tester.pump();

      expect(events, contains('preserve'));
      expect(find.text('Use receipt'), findsOneWidget);
      final replace = find.text('Retake / replace');
      await tester.ensureVisible(replace);
      await tester.pumpAndSettle();
      await tester.tap(replace);
      await tester.pumpAndSettle();
      expect(events, contains('discard'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saves recognized receipt after transaction and evidence commit',
    (tester) async {
      final playedAssets = <String>[];
      ButlerlySoundFeedback.playbackForTesting = (asset) async {
        playedAssets.add(asset);
      };
      addTearDown(() => ButlerlySoundFeedback.playbackForTesting = null);
      final transactions = _ReceiptTransactionRepository();
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      String? attachedTransactionId;
      bool? routeResult;

      _resetView(tester);

      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (transactionId, _) async {
            attachedTransactionId = transactionId;
            return _receiptEvidence('evidence-success');
          },
          ocr: (_) async => _recognizedReceipt(),
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);

      final saveReceipt = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      await _scrollToAndTap(tester, saveReceipt);
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(attachedTransactionId, transactions.values.keys.single);
      expect(transactions.values.values.single.transactionDate, '2026-09-15');
      expect(find.byType(ReceiptCapturePage), findsNothing);
      expect(playedAssets, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'successful scan shows a toast after navigation and honors enabled sound',
    (tester) async {
      final playedAssets = <String>[];
      ButlerlySoundFeedback.playbackForTesting = (asset) async {
        playedAssets.add(asset);
      };
      addTearDown(() => ButlerlySoundFeedback.playbackForTesting = null);
      final transactions = _ReceiptTransactionRepository();
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      bool? routeResult;

      _resetView(tester);
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (_, _) async => _receiptEvidence('evidence-toast'),
          ocr: (_) async => _recognizedReceipt(),
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _soundEnabledInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);
      final saveReceipt = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      final scrollable = find.ancestor(
        of: saveReceipt,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        saveReceipt,
        400,
        scrollable: scrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(saveReceipt);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      // Advance just the outgoing route transition, not the five-second
      // success-toast timer. Assert the destination still displays the toast.
      for (
        var frame = 0;
        frame < 35 && find.byType(ReceiptCapturePage).evaluate().isNotEmpty;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(find.byType(ReceiptCapturePage), findsNothing);
      expect(
        find.byKey(const ValueKey('butlerly-success-toast')),
        findsOneWidget,
      );
      expect(find.text('Receipt transaction saved locally.'), findsOneWidget);
      expect(playedAssets, [ButlerlySoundFeedback.createdSoundAssetPath]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed evidence attach rolls new transaction back for retry', (
    tester,
  ) async {
    final transactions = _ReceiptTransactionRepository();
    final finance = _finance(transactions);
    final fixturePath = _fixturePath();
    final source = XFile(fixturePath, name: 'receipt.png');
    var cancelled = false;

    _resetView(tester);

    await tester.pumpWidget(
      _localizedApp(
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (_, _) async => null,
          cancelPendingReceiptCapture: (_) async {
            cancelled = true;
            return true;
          },
          ocr: (_) async => _recognizedReceipt(),
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _emptyInitialData,
        ),
      ),
    );
    await tester.pump();
    await _captureAndAcceptReceipt(tester);

    final saveReceipt = find.widgetWithText(
      FilledButton,
      'Save receipt transaction',
    );
    await _scrollToAndTap(tester, saveReceipt);
    await tester.pumpAndSettle();

    expect(transactions.values, isEmpty);
    expect(cancelled, isFalse);
    expect(find.byType(ReceiptCapturePage), findsOneWidget);
    expect(find.text('Evidence could not be stored.'), findsOneWidget);
    expect(find.byKey(const ValueKey('butlerly-error-toast')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('butlerly-toast-details')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Step: receipt attachment.'), findsOneWidget);
    expect(find.text('Save receipt transaction'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final stage in ['journal', 'attachment']) {
    testWidgets(
      'post-commit $stage failure retries the original transaction ID',
      (tester) async {
        final transactions = _ReceiptTransactionRepository();
        final finance = _finance(transactions);
        final fixturePath = _fixturePath();
        final source = XFile(fixturePath, name: 'receipt.png');
        var journalAttempts = 0;
        var attachAttempts = 0;
        var attachedId = '';
        bool? routeResult;

        _resetView(tester);
        await _openReceiptRoute(
          tester,
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            pickImage: (_) async => source,
            preserveEvidence: (_) async => _preservedReceipt,
            fileForPreserved: (_) async => File(fixturePath),
            discardPreserved: (_) async {},
            preparePendingReceipt: (_, _) async {},
            rebindPendingReceipt: (_, _) async {},
            markPendingReceiptCommitted: (_, _) async {
              journalAttempts++;
              if (stage == 'journal' && journalAttempts == 1) {
                throw StateError('injected post-commit journal failure');
              }
              return true;
            },
            attachPreserved: (id, _) async {
              attachAttempts++;
              attachedId = id;
              if (stage == 'attachment' && attachAttempts == 1) {
                throw StateError('injected post-commit attachment failure');
              }
              return _receiptEvidence('receipt-post-commit-$stage');
            },
            completePendingReceipt: (_) async => true,
            ocr: (_) async => _recognizedReceipt(),
            loadInitialData: _emptyInitialData,
          ),
          onResult: (value) => routeResult = value,
        );
        await _captureAndAcceptReceipt(tester);
        final save = find.widgetWithText(
          FilledButton,
          'Save receipt transaction',
        );
        await _scrollToAndTap(tester, save);
        await tester.pumpAndSettle();

        expect(routeResult, isNull);
        expect(transactions.values, hasLength(1));
        final savedId = transactions.values.keys.single;
        expect(find.byType(ReceiptCapturePage), findsOneWidget);
        expect(
          find.textContaining('The transaction was saved, but its receipt'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('butlerly-error-toast')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
        await tester.pumpAndSettle();
        await _scrollToAndTap(tester, save);
        await tester.pumpAndSettle();

        expect(routeResult, isTrue);
        expect(transactions.values.keys, contains(savedId));
        expect(transactions.values, hasLength(1));
        expect(attachedId, savedId);
        expect(journalAttempts, 2);
        expect(attachAttempts, stage == 'journal' ? 1 : 2);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'missing receipt journal is prepared again for same-ID attachment retry',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      var prepareAttempts = 0;
      var markerAttempts = 0;
      String? attachedId;
      bool? routeResult;

      _resetView(tester);
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          preparePendingReceipt: (_, _) async {
            prepareAttempts++;
          },
          rebindPendingReceipt: (_, _) async {},
          markPendingReceiptCommitted: (_, _) async {
            markerAttempts++;
            // The first save and initial retry cannot mark a missing
            // journal. The second retry repairs it before proceeding.
            return markerAttempts >= 3;
          },
          attachPreserved: (transactionId, _) async {
            attachedId = transactionId;
            return _receiptEvidence('repaired-journal-attachment');
          },
          completePendingReceipt: (_) async => true,
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);
      final save = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      await _scrollToAndTap(tester, save);
      await tester.pumpAndSettle();

      expect(routeResult, isNull);
      expect(transactions.values, hasLength(1));
      final savedId = transactions.values.keys.single;
      expect(prepareAttempts, 1);
      expect(markerAttempts, 1);

      await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
      await tester.pumpAndSettle();
      await _scrollToAndTap(tester, save);
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(transactions.values.keys.single, savedId);
      expect(attachedId, savedId);
      expect(markerAttempts, 3);
      expect(prepareAttempts, 2);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'missing journal is restored from verified receipt bytes without overwriting an existing journal',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'butlerly-receipt-repair-',
      );
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final finance = _finance(_ReceiptTransactionRepository());
      final manager = LocalDataManager(
        LocalDatabase(logger: AppLogger()),
        localEvidenceDirectory: Directory('${temp.path}/evidence'),
      );
      final store = LocalEvidenceStore(manager, finance);
      const captureId = 'receipt-repair-capture';
      const transactionId = 'existing-payment';
      final source = await store.preserve(
        XFile(_fixturePath(), name: 'receipt.png'),
        captureKind: 'receipt',
      );
      final planned = await store.preparePendingReceiptCapture(
        transactionId: captureId,
        source: source,
      );
      final root = await manager.evidenceDirectory();
      final journal = File('${root.path}.pending/receipt-$captureId.json');
      expect(await journal.exists(), isTrue);
      await journal.delete();

      final repaired = await store.runFinancialEvidenceMutation(
        () => store.restoreMissingPendingReceiptCaptureWithinMutation(
          captureId: captureId,
          source: source,
          planned: planned,
        ),
      );
      expect(repaired, isTrue);
      expect(
        await store.rebindPendingReceiptCapture(
          captureId: captureId,
          transactionId: transactionId,
        ),
        isTrue,
      );
      expect(
        await store.markPendingReceiptCaptureTransactionCommitted(
          captureId: captureId,
          transactionId: transactionId,
        ),
        isTrue,
      );
      final recoveries = await store.listPendingReceiptCaptures();
      expect(recoveries, hasLength(1));
      expect(recoveries.single.transactionId, transactionId);
      expect(recoveries.single.plannedEvidence.id, planned.id);

      // An invalid existing journal is not recreated or overwritten.
      await journal.writeAsString('invalid journal', flush: true);
      expect(
        await store.runFinancialEvidenceMutation(
          () => store.restoreMissingPendingReceiptCaptureWithinMutation(
            captureId: captureId,
            source: source,
            planned: planned,
          ),
        ),
        isFalse,
      );
      expect(await journal.readAsString(), 'invalid journal');
      expect(await store.fileForPreserved(source), isNotNull);
    },
  );

  testWidgets(
    'receipt error toast is cleared when its owner route is disposed',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      bool? routeResult;

      _resetView(tester);
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => XFile(fixturePath, name: 'receipt.png'),
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (_, _) async => null,
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);
      await _scrollToAndTap(
        tester,
        find.widgetWithText(FilledButton, 'Save receipt transaction'),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('butlerly-error-toast')),
        findsOneWidget,
      );
      expect(transactions.values, isEmpty);

      Navigator.of(tester.element(find.byType(ReceiptCapturePage))).pop();
      await tester.pumpAndSettle();

      expect(routeResult, isNull);
      expect(find.byType(ReceiptCapturePage), findsNothing);
      expect(find.byKey(const ValueKey('butlerly-error-toast')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'restart recovery recognizes a saved transaction with its original capture ID',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      const captureId = 'receipt-restart-committed';
      await transactions.save(_receiptTransaction(captureId));
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      String? attachedId;
      bool? routeResult;

      _resetView(tester);
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          fileForPreserved: (_) async => File(fixturePath),
          preserveEvidence: (_) async => _preservedReceipt,
          discardPreserved: (_) async {},
          preparePendingReceipt: (_, _) async {},
          rebindPendingReceipt: (_, _) async {},
          markPendingReceiptCommitted: (_, _) async => true,
          attachPreserved: (id, _) async {
            attachedId = id;
            return _receiptEvidence('receipt-restart-attachment');
          },
          completePendingReceipt: (_) async => true,
          listPendingReceiptCaptures: () async => [
            PendingReceiptCapture(
              captureId: captureId,
              transactionId: captureId,
              source: _preservedReceipt,
              plannedEvidence: _receiptEvidence('receipt-restart-planned'),
            ),
          ],
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Resume receipt'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (var index = 0; index < 10; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _scrollToAndTap(
        tester,
        find.widgetWithText(FilledButton, 'Save receipt transaction'),
      );
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(attachedId, captureId);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failed replacement keeps the existing review values when cancellation fails',
    (tester) async {
      final finance = _finance(_ReceiptTransactionRepository());
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      var ocrCount = 0;
      var cancelCount = 0;
      final pendingCapture = PendingReceiptCapture(
        captureId: 'receipt-replacement-recovery',
        transactionId: 'receipt-replacement-transaction',
        source: _preservedReceipt,
        plannedEvidence: _receiptEvidence('receipt-replacement-evidence'),
      );
      final pending = <PendingReceiptCapture>[pendingCapture];

      _resetView(tester);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        _localizedApp(
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            pickImage: (_) async => source,
            preserveEvidence: (_) async => _preservedReceipt,
            fileForPreserved: (_) async => File(fixturePath),
            discardPreserved: (_) async {},
            preparePendingReceipt: (_, _) async {},
            cancelPendingReceiptCapture: (_) async {
              cancelCount++;
              return false;
            },
            completePendingReceipt: (_) async => true,
            listPendingReceiptCaptures: () async => pending,
            ocr: (_) async {
              ocrCount++;
              return _recognizedReceipt();
            },
            loadInitialData: _emptyInitialData,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Resume receipt'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (var index = 0; index < 10; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final replace = find.widgetWithText(TextButton, 'Replace');
      expect(replace, findsOneWidget);
      await tester.ensureVisible(replace);
      await tester.tap(replace);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final useReceipt = find.widgetWithText(FilledButton, 'Use receipt');
      await tester.ensureVisible(useReceipt);
      await tester.pump();
      await tester.tap(useReceipt);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (var index = 0; index < 10; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(cancelCount, 1);
      expect(ocrCount, 1);
      expect(pending, hasLength(1));
      expect(find.text('12.34'), findsOneWidget);
      expect(
        find.text('Receipt could not be stored locally. Please retry.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'resumes a rebound receipt against its persisted target transaction',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      final target = _receiptTransaction('rebound-target');
      await transactions.save(target);
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      final pending = <PendingReceiptCapture>[
        PendingReceiptCapture(
          captureId: 'rebound-capture',
          transactionId: target.id.value,
          source: _preservedReceipt,
          plannedEvidence: _receiptEvidence('rebound-evidence'),
        ),
      ];
      final source = XFile(fixturePath, name: 'receipt.png');
      String? attachedTransactionId;
      bool? routeResult;

      _resetView(tester);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (transactionId, _) async {
            attachedTransactionId = transactionId;
            return _receiptEvidence('rebound-attached-evidence');
          },
          rebindPendingReceipt: (_, _) async {},
          markPendingReceiptCommitted: (_, _) async => true,
          completePendingReceipt: (_) async => true,
          listPendingReceiptCaptures: () async => pending,
          ocr: (_) async => _recognizedReceipt(),
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Resume receipt'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      for (var index = 0; index < 10; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final save = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      expect(save, findsOneWidget);
      await tester.tap(save);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(attachedTransactionId, target.id.value);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'surfaces an interrupted receipt capture and allows explicit discard',
    (tester) async {
      final finance = _finance(_ReceiptTransactionRepository());
      final pendingCapture = PendingReceiptCapture(
        captureId: 'receipt-recovery-ui',
        transactionId: 'receipt-recovery-transaction',
        source: _preservedReceipt,
        plannedEvidence: EvidenceItem(
          id: EvidenceId('evidence-recovery-ui'),
          type: EvidenceType.receiptImage,
          originalName: 'receipt.png',
          mediaType: 'image/png',
          localFileName: 'receipt.png',
          provenance: Provenance(
            id: ProvenanceId('provenance-recovery-ui'),
            sourceType: ProvenanceSourceType.scan,
            capturedAt: DateTime.utc(2026, 9, 15),
            originalRepresentation: 'receipt.png',
          ),
          createdAt: DateTime.utc(2026, 9, 15),
        ),
      );
      final secondPendingCapture = PendingReceiptCapture(
        captureId: 'receipt-recovery-ui-second',
        transactionId: 'receipt-recovery-transaction-second',
        source: _preservedReceipt,
        plannedEvidence: _receiptEvidence('evidence-recovery-ui-second'),
      );
      var pending = <PendingReceiptCapture>[
        pendingCapture,
        secondPendingCapture,
      ];
      var cancelled = false;

      _resetView(tester);
      await tester.pumpWidget(
        _localizedApp(
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            listPendingReceiptCaptures: () async => pending,
            cancelPendingReceiptCapture: (captureId) async {
              cancelled = captureId == pendingCapture.captureId;
              pending = pending.skip(1).toList(growable: false);
              return cancelled;
            },
            loadInitialData: _emptyInitialData,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Receipt capture needs review'), findsNWidgets(2));
      expect(find.text('Resume receipt'), findsNWidgets(2));
      expect(find.text('Discard capture'), findsNWidgets(2));

      await tester.tap(find.text('Discard capture').first);
      await tester.pump();
      await tester.pump();

      expect(find.text('Receipt capture needs review'), findsOneWidget);
      expect(find.text('Resume receipt'), findsOneWidget);
      expect(cancelled, isTrue);
      expect(pending, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rollback failure stays on receipt and retries the saved ID without creating a duplicate',
    (tester) async {
      final playedAssets = <String>[];
      ButlerlySoundFeedback.playbackForTesting = (asset) async {
        playedAssets.add(asset);
      };
      addTearDown(() => ButlerlySoundFeedback.playbackForTesting = null);
      final transactions = _ReceiptTransactionRepository(failDelete: true);
      final finance = _finance(transactions);
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      var discarded = false;
      var attachAttempts = 0;
      bool? routeResult;

      _resetView(tester);

      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {
            discarded = true;
          },
          attachPreserved: (_, _) async {
            attachAttempts++;
            return attachAttempts == 1
                ? null
                : _receiptEvidence('evidence-after-retry');
          },
          ocr: (_) async => _recognizedReceipt(),
          preparePendingReceipt: (_, _) async {},
          rebindPendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _soundEnabledInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);

      final saveReceipt = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      await _scrollToAndTap(tester, saveReceipt);
      await tester.pumpAndSettle();

      expect(routeResult, isNull);
      expect(transactions.values, hasLength(1));
      final savedId = transactions.values.keys.single;
      expect(discarded, isFalse);
      expect(find.byType(ReceiptCapturePage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('butlerly-error-toast')),
        findsOneWidget,
      );
      expect(
        find.textContaining('transaction was saved, but its receipt'),
        findsOneWidget,
      );
      expect(playedAssets, isEmpty);
      await tester.tap(find.byKey(const ValueKey('butlerly-toast-details')));
      await tester.pumpAndSettle();
      expect(find.text('Receipt operation needs attention'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Close'));
      await tester.pumpAndSettle();
      // The persistent error toast can cover the bottom Save button until
      // dismissed, so close it before requesting another attachment attempt.
      await tester.tap(find.byKey(const ValueKey('butlerly-toast-close')));
      await tester.pumpAndSettle();

      await _scrollToAndTap(tester, saveReceipt);
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values.keys.single, savedId);
      expect(transactions.values, hasLength(1));
      expect(attachAttempts, 2);
      expect(discarded, isFalse);
      expect(find.byType(ReceiptCapturePage), findsNothing);
      expect(playedAssets, [ButlerlySoundFeedback.updatedSoundAssetPath]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rechecks a concurrent duplicate before creating a receipt transaction',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      final concurrent = _receiptTransaction('concurrent-receipt');
      transactions.afterFirstQuery = () async {
        await transactions.save(concurrent);
        transactions.hideFromListAll.add(concurrent.id.value);
      };
      final finance = _finance(
        transactions,
        consistencyGate: AnalysisConsistencyGate(),
      );
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');

      _resetView(tester);
      await tester.pumpWidget(
        _localizedApp(
          ReceiptCapturePage(
            finance: finance,
            evidenceStore: _evidenceStore(finance),
            pickImage: (_) async => source,
            preserveEvidence: (_) async => _preservedReceipt,
            fileForPreserved: (_) async => File(fixturePath),
            discardPreserved: (_) async {},
            attachPreserved: (_, _) async => _receiptEvidence('evidence-race'),
            ocr: (_) async => _recognizedReceipt(),
            preparePendingReceipt: (_, _) async {},
            completePendingReceipt: (_) async => true,
            loadInitialData: _emptyInitialData,
          ),
        ),
      );
      await tester.pump();
      await _captureAndAcceptReceipt(tester);
      await _scrollToAndTap(
        tester,
        find.widgetWithText(FilledButton, 'Save receipt transaction'),
      );
      await tester.pumpAndSettle();

      expect(transactions.values.keys, contains(concurrent.id.value));
      expect(transactions.values, hasLength(1));
      expect(
        find.text(
          'A matching transaction appeared while saving. Review it before trying again.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'post-commit extraction failure still closes with one saved transaction',
    (tester) async {
      final transactions = _ReceiptTransactionRepository();
      final finance = _finance(
        transactions,
        evidence: _ThrowingExtractionEvidence(),
      );
      final fixturePath = _fixturePath();
      final source = XFile(fixturePath, name: 'receipt.png');
      bool? routeResult;

      _resetView(tester);

      await _openReceiptRoute(
        tester,
        ReceiptCapturePage(
          finance: finance,
          evidenceStore: _evidenceStore(finance),
          pickImage: (_) async => source,
          preserveEvidence: (_) async => _preservedReceipt,
          fileForPreserved: (_) async => File(fixturePath),
          discardPreserved: (_) async {},
          attachPreserved: (_, _) async => _receiptEvidence('evidence-throw'),
          ocr: (_) async => _recognizedReceipt(),
          preparePendingReceipt: (_, _) async {},
          completePendingReceipt: (_) async => true,
          loadInitialData: _emptyInitialData,
        ),
        onResult: (value) => routeResult = value,
      );
      await _captureAndAcceptReceipt(tester);

      final saveReceipt = find.widgetWithText(
        FilledButton,
        'Save receipt transaction',
      );
      await _scrollToAndTap(tester, saveReceipt);
      await tester.pumpAndSettle();

      expect(routeResult, isTrue);
      expect(transactions.values, hasLength(1));
      expect(find.byType(ReceiptCapturePage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

const _preservedReceipt = PreservedEvidenceSource(
  originalName: 'receipt.png',
  localFileName: 'receipt.png',
  mediaType: 'image/png',
);

String _fixturePath() =>
    '${Directory.current.path}/test/features/analysis/goldens/analysis_empty_390x844.png';

ReceiptOcrResult _recognizedReceipt() => ReceiptOcrResult(
  rawText: 'Test Merchant\n09/15/2026\nTOTAL 12.34 USD',
  merchant: 'Test Merchant',
  amount: '12.34',
  currency: 'USD',
  date: DateTime(2026, 9, 15),
);

FinanceServices _finance(
  TransactionRepository transactions, {
  EvidenceRepository? evidence,
  AnalysisConsistencyGate? consistencyGate,
}) => FinanceServices(
  transactions,
  MemoryPaymentSources(),
  MemoryMerchants(),
  MemoryCategories(),
  MemoryTags(),
  evidence ?? MemoryEvidence(),
  MemoryUserPreferences(),
  consistencyGate: consistencyGate,
);

LocalEvidenceStore _evidenceStore(FinanceServices finance) =>
    LocalEvidenceStore(
      LocalDataManager(
        LocalDatabase(logger: AppLogger()),
        localEvidenceDirectory: Directory(
          '${Directory.current.path}/.test-evidence',
        ),
      ),
      finance,
    );

Future<ReceiptCaptureInitialData> _emptyInitialData() async =>
    const ReceiptCaptureInitialData(
      preference: null,
      snapshot: TransactionMasterDataSnapshot(
        presentation: TransactionMasterData(),
        merchants: [],
        categories: [],
        tags: [],
        paymentSources: [],
      ),
    );

Future<ReceiptCaptureInitialData> _soundEnabledInitialData() async {
  final initial = await _emptyInitialData();
  return ReceiptCaptureInitialData(
    preference: UserPreference(
      locale: 'en',
      baseCurrency: CurrencyCode('USD'),
      timeZoneId: 'UTC',
      transactionSaveSoundEnabled: true,
    ),
    snapshot: initial.snapshot,
  );
}

Widget _localizedApp(Widget home) => MaterialApp(
  localizationsDelegates: const [AppLocalizations.delegate],
  supportedLocales: const [Locale('en')],
  home: home,
);

void _resetView(WidgetTester tester) {
  tester.view.viewInsets = FakeViewPadding.zero;
  tester.view.padding = FakeViewPadding.zero;
  tester.view.viewPadding = FakeViewPadding.zero;
  addTearDown(tester.view.reset);
}

Future<void> _openReceiptRoute(
  WidgetTester tester,
  ReceiptCapturePage page, {
  required ValueChanged<bool?> onResult,
}) async {
  await tester.pumpWidget(
    _localizedApp(
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () async {
                final result = await Navigator.of(
                  context,
                ).push<bool>(MaterialPageRoute(builder: (_) => page));
                onResult(result);
              },
              child: const Text('Open receipt'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open receipt'));
  await tester.pumpAndSettle();
}

Future<void> _captureAndAcceptReceipt(
  WidgetTester tester, {
  String action = 'Choose from Photos',
}) async {
  final capture = find.text(action);
  await tester.ensureVisible(capture);
  await tester.tap(capture);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  final useReceipt = find.widgetWithText(FilledButton, 'Use receipt');
  expect(useReceipt, findsOneWidget);
  await tester.ensureVisible(useReceipt);
  await tester.pump();
  await tester.tap(useReceipt);
  for (var index = 0; index < 6; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    await File(_fixturePath()).exists();
  });
  for (var index = 0; index < 3; index++) {
    await tester.pump();
  }
  expect(tester.takeException(), isNull);
}

Future<void> _scrollToAndTap(WidgetTester tester, Finder target) async {
  final scrollable = find.ancestor(
    of: target,
    matching: find.byType(Scrollable),
  );
  expect(scrollable, findsWidgets);
  await tester.scrollUntilVisible(target, 400, scrollable: scrollable.first);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
}

EvidenceItem _receiptEvidence(String id) {
  final now = DateTime.utc(2026, 9, 15, 12);
  return EvidenceItem(
    id: EvidenceId(id),
    type: EvidenceType.receiptImage,
    originalName: 'receipt.png',
    mediaType: 'image/png',
    localFileName: 'receipt.png',
    provenance: Provenance(
      id: ProvenanceId('provenance-$id'),
      sourceType: ProvenanceSourceType.scan,
      capturedAt: now,
      originalRepresentation: 'receipt.png',
    ),
    createdAt: now,
  );
}

final class _ReceiptTransactionRepository implements TransactionRepository {
  _ReceiptTransactionRepository({this.failDelete = false});

  final bool failDelete;
  final values = <String, Transaction>{};
  final hideFromListAll = <String>{};
  Future<void> Function()? afterFirstQuery;
  var _queryCount = 0;

  @override
  Future<Transaction?> findById(TransactionId id) async => values[id.value];

  @override
  Future<List<Transaction>> listAll() async => values.values
      .where((transaction) => !hideFromListAll.contains(transaction.id.value))
      .toList();

  @override
  Future<List<Transaction>> query(TransactionRepositoryQuery query) async {
    final result = values.values.where((transaction) {
      if (query.status != null && transaction.status != query.status) {
        return false;
      }
      if (query.direction != null && transaction.direction != query.direction) {
        return false;
      }
      if (query.currency != null &&
          transaction.money.currency.value != query.currency) {
        return false;
      }
      if (query.from != null || query.to != null) {
        final dateText = transaction.transactionDate;
        final date = dateText == null ? null : DateTime.tryParse(dateText);
        if (date == null) return false;
        if (query.from != null && date.isBefore(query.from!)) return false;
        if (query.to != null && date.isAfter(query.to!)) return false;
      }
      return true;
    }).toList();
    if (_queryCount++ == 0 && afterFirstQuery != null) {
      await afterFirstQuery!();
    }
    return result;
  }

  @override
  Future<void> removePermanently(TransactionId id) async {
    if (failDelete) {
      throw const RepositoryException(
        RepositoryFailureCode.unavailable,
        'forced rollback failure',
      );
    }
    values.remove(id.value);
  }

  @override
  Future<void> save(Transaction transaction) async {
    values[transaction.id.value] = transaction;
  }
}

Transaction _receiptTransaction(String id) {
  final now = DateTime.utc(2026, 9, 15, 12);
  return Transaction(
    id: TransactionId(id),
    timing: KnownTransactionTime(now),
    money: Money(
      amount: DecimalValue.parse('12.34'),
      currency: CurrencyCode('USD'),
    ),
    direction: TransactionDirection.expense,
    sourceType: TransactionSourceType.manual,
    transactionDate: '2026-09-15',
    provenance: [
      Provenance(
        id: ProvenanceId('$id-provenance'),
        sourceType: ProvenanceSourceType.userEntry,
        capturedAt: now,
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );
}

final class _ThrowingExtractionEvidence implements EvidenceRepository {
  @override
  Future<EvidenceItem?> findById(EvidenceId id) async => null;

  @override
  Future<void> link(AttachmentLink link) async {}
  @override
  Future<void> unlinkFromTransaction(
    TransactionId transactionId,
    EvidenceId evidenceId,
  ) async {}

  @override
  Future<List<EvidenceItem>> listForTransaction(TransactionId id) async =>
      const [];

  @override
  Future<void> remove(EvidenceId id) async {}

  @override
  Future<void> save(EvidenceItem evidence) async {}

  @override
  Future<void> saveExtraction(Extraction extraction) async {
    throw StateError('forced extraction failure');
  }
}

final class _FakeOcrRecognizer implements OcrRecognizer {
  _FakeOcrRecognizer(this.events);
  final List<String> events;

  @override
  Future<OcrAvailability> availability() async => OcrAvailability.available;

  @override
  Future<OcrDocument> recognize(OcrRequest request) async {
    events.add('ocr-start');
    final observations = <OcrObservation>[
      const OcrObservation(text: 'Test Merchant', confidence: .9, order: 0),
      const OcrObservation(text: 'TOTAL 12.34 USD', confidence: .9, order: 1),
    ];
    events.add('ocr-complete');
    return OcrDocument(
      pages: [OcrPage(index: 0, observations: observations)],
      diagnostics: OcrDiagnostics(
        sourceKind: OcrSourceKind.image,
        sourceOpened: true,
        pageCount: 1,
        observationCount: 2,
        recognizedLineCount: 2,
        observationsWithBounds: 0,
      ),
    );
  }
}
