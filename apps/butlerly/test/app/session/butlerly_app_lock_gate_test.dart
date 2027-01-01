import 'dart:async';

import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/design_system/components/butlerly_financial_input.dart';
import 'package:butlerly_finance_application/butlerly_finance_application.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _nativeForegroundEvent(
  MethodChannel channel,
  String method, [
  Object? args,
]) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  await messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
    null,
  );
}

void _mockFrameViews() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    SystemChannels.platform_views,
    (_) async => null,
  );
  addTearDown(
    () =>
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null),
  );
}

void main() {
  testWidgets('an unlocked command cannot start from the queue after relock', (
    tester,
  ) async {
    final session = AppLockSession(
      readPolicy: () async => const AppLockPolicy(),
      authenticate: () =>
          AppLockChallenge(result: Future.value(true), cancel: () async {}),
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    await tester.pumpWidget(
      MaterialApp(
        home: ButlerlyAppLockGate(
          session: session,
          unenrolledChild: const SizedBox.shrink(),
          child: const Text('Review workspace'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pumpAndSettle();
    final authorized = AppLockWorkspace.authorizeCommand(
      tester.element(find.text('Review workspace')),
    );
    final gate = AnalysisConsistencyGate();
    final blocker = Completer<void>();
    final held = gate.runExclusive(() => blocker.future);
    var wrote = false;
    final command = AppLockWorkspace.runAuthorized(authorized, gate, () async {
      wrote = true;
      return true;
    });

    session.lock();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pumpAndSettle();
    blocker.complete();
    await held;
    expect(await command, isNull);
    expect(wrote, isFalse);
  });

  testWidgets(
    'a device-lock signal keeps a background opt-out workspace concealed',
    (tester) async {
      const channel = MethodChannel('butlerly/test_foreground');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      _mockFrameViews();
      final resumed = Completer<Map<String, Object>>();
      final attempts = <int>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'readPolicy':
            return 'enrolled-v2:5:0';
          case 'authenticate':
            return true;
          case 'configurePrivacyCover':
            return null;
          case 'foregroundState':
            attempts.add(call.arguments['attempt'] as int);
            return attempts.length == 1
                ? {'privacy': 0, 'deviceLock': 0, 'covered': false}
                : await resumed.future;
          default:
            throw StateError('Unexpected method: ${call.method}');
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final adapter = MobileAppLock(
        elapsedTime: () => Duration.zero,
        channel: channel,
      );
      addTearDown(adapter.session.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          home: ButlerlyAppLockGate(
            session: adapter.session,
            mobileLock: adapter,
            unenrolledChild: const SizedBox.shrink(),
            child: const Text('Private workspace'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unlock Butlerly'));
      await tester.pumpAndSettle();
      expect(find.text('Private workspace'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Private workspace'), findsNothing);
      resumed.complete({'privacy': 1, 'deviceLock': 1, 'covered': true});
      await tester.pumpAndSettle();
      expect(find.text('Private workspace', skipOffstage: false), findsNothing);
      expect(find.byType(PlatformViewLink), findsOneWidget);
      await _nativeForegroundEvent(
        channel,
        'safeFramePresented',
        attempts.last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlatformViewLink), findsNothing);
      expect(find.text('Unlock Butlerly'), findsOneWidget);
    },
  );
  testWidgets(
    'authorized warm resume keeps the workspace and skips authentication',
    (tester) async {
      const channel = MethodChannel('butlerly/test_warm_resume');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      _mockFrameViews();
      var attempts = 0;
      var prompts = 0;
      Map<Object?, Object?>? coverAppearance;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'configurePrivacyCover') {
          coverAppearance = call.arguments as Map<Object?, Object?>;
          return null;
        }
        return switch (call.method) {
          'readPolicy' => 'enrolled-v2:5:0',
          'authenticate' => ++prompts == 1,
          'foregroundState' => {
            'privacy': attempts,
            'deviceLock': 0,
            'covered': attempts++ > 0,
          },
          _ => throw StateError('Unexpected method: ${call.method}'),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final adapter = MobileAppLock(
        elapsedTime: () => Duration.zero,
        channel: channel,
      );
      addTearDown(adapter.session.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          home: ButlerlyAppLockGate(
            session: adapter.session,
            mobileLock: adapter,
            unenrolledChild: const SizedBox.shrink(),
            child: const Text('Private workspace'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unlock Butlerly'));
      await tester.pumpAndSettle();
      final tagline = find.byKey(const ValueKey('butlerly-launch-tagline'));
      expect(coverAppearance?['title'], 'Butlerly');
      expect(
        coverAppearance?['tagline'],
        'YOUR MONEY. YOUR DEVICE. YOUR CONTROL.',
      );
      expect(coverAppearance?['taglineColor'], isA<int>());
      final workspace = tester.element(find.text('Private workspace'));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(find.text('Private workspace'), findsNothing);
      expect(tagline, findsOneWidget);
      expect(find.text('Butlerly is locked'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(PlatformViewLink), findsOneWidget);
      await _nativeForegroundEvent(channel, 'safeFramePresented', 2);
      await tester.pumpAndSettle();

      expect(tester.element(find.text('Private workspace')), same(workspace));
      expect(find.byType(PlatformViewLink), findsNothing);
      expect(tagline, findsNothing);
      expect(prompts, 1);
    },
  );

  for (final covered in [false, true]) {
    testWidgets(
      'exhausted foreground reads recover on explicit retry, covered=$covered',
      (tester) async {
        const channel = MethodChannel('butlerly/test_foreground_exhausted');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        _mockFrameViews();
        var reads = 0;
        var prompts = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'readPolicy':
              return 'enrolled-v2:5:1';
            case 'configurePrivacyCover':
              return null;
            case 'foregroundState':
              if (++reads <= 3) throw PlatformException(code: 'not_ready');
              return {'privacy': 1, 'deviceLock': 0, 'covered': covered};
            case 'authenticate':
              prompts++;
              return false;
            default:
              throw StateError('Unexpected method: ${call.method}');
          }
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final adapter = MobileAppLock(
          elapsedTime: () => Duration.zero,
          channel: channel,
        );
        addTearDown(adapter.session.dispose);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: ButlerlyAppLockGate(
              session: adapter.session,
              mobileLock: adapter,
              autoUnlockOnColdLaunch: true,
              unenrolledChild: const SizedBox.shrink(),
              child: const Text('Private workspace'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(reads, 3);
        expect(prompts, 0);
        expect(find.text('Try again'), findsOneWidget);
        expect(
          find.text('Private workspace', skipOffstage: false),
          findsNothing,
        );

        if (covered) {
          await _nativeForegroundEvent(channel, 'retryForeground');
        } else {
          await tester.tap(find.text('Try again'));
        }
        await tester.pumpAndSettle();
        expect(reads, 4);
        if (covered) {
          expect(prompts, 0);
          expect(find.byType(PlatformViewLink), findsOneWidget);
          await _nativeForegroundEvent(channel, 'safeFramePresented', 4);
          await tester.pumpAndSettle();
        }
        expect(prompts, 1);
        expect(find.byType(PlatformViewLink), findsNothing);
        expect(find.text('Try again'), findsNothing);
        expect(find.text('Unlock Butlerly'), findsOneWidget);
        expect(
          find.text('Private workspace', skipOffstage: false),
          findsNothing,
        );
      },
    );
  }

  testWidgets('native retry ignores stale frame acknowledgments', (
    tester,
  ) async {
    const channel = MethodChannel('butlerly/test_foreground_retry');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    _mockFrameViews();
    final attempts = <int>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'readPolicy':
          return 'enrolled-v2:5:0';
        case 'configurePrivacyCover':
          return null;
        case 'foregroundState':
          attempts.add(call.arguments['attempt'] as int);
          if (attempts.length == 1) throw PlatformException(code: 'temporary');
          return {'privacy': 1, 'deviceLock': 0, 'covered': true};
        default:
          throw StateError('Unexpected method');
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final adapter = MobileAppLock(
      elapsedTime: () => Duration.zero,
      channel: channel,
    );
    addTearDown(adapter.session.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: ButlerlyAppLockGate(
          session: adapter.session,
          mobileLock: adapter,
          unenrolledChild: const SizedBox.shrink(),
          child: const Text('Private workspace'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(attempts, [1, 2]);
    expect(find.byType(PlatformViewLink), findsOneWidget);

    await _nativeForegroundEvent(channel, 'retryForeground');
    await tester.pumpAndSettle();
    expect(attempts, [1, 2, 3]);
    await _nativeForegroundEvent(channel, 'safeFramePresented', 2);
    await tester.pumpAndSettle();
    expect(find.byType(PlatformViewLink), findsOneWidget);

    await _nativeForegroundEvent(channel, 'safeFramePresented', 3);
    await tester.pumpAndSettle();
    expect(find.byType(PlatformViewLink), findsNothing);
    expect(find.text('Private workspace'), findsNothing);
    expect(find.text('Unlock Butlerly'), findsOneWidget);
  });

  testWidgets(
    'foreground cold launch prompts once and cancellation requires explicit retry',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      var attempts = 0;
      final session = AppLockSession(
        readPolicy: () async => const AppLockPolicy(),
        authenticate: () => AppLockChallenge(
          result: Future.value(++attempts == 2),
          cancel: () async {},
        ),
        elapsedTime: () => Duration.zero,
      );
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ButlerlyAppLockGate(
            session: session,
            autoUnlockOnColdLaunch: true,
            unenrolledChild: const SizedBox.shrink(),
            child: const Text('Private workspace'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(attempts, 0);
      expect(find.text('Private workspace'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(find.text('Private workspace'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(attempts, 1);
      await tester.tap(find.text('Unlock Butlerly'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Private workspace'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('cold launch holds the workspace until device verification', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final policy = Completer<AppLockPolicy?>();
    final verification = Completer<bool>();
    final session = AppLockSession(
      readPolicy: () => policy.future,
      authenticate: () =>
          AppLockChallenge(result: verification.future, cancel: () async {}),
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    var mountedWorkspace = false;
    await tester.pumpWidget(
      _host(
        session,
        Builder(
          builder: (_) {
            mountedWorkspace = true;
            return const Text('Private workspace');
          },
        ),
      ),
    );
    expect(mountedWorkspace, isFalse);
    policy.complete(const AppLockPolicy());
    await tester.pumpAndSettle();
    expect(mountedWorkspace, isFalse);
    final lockScreen = find.byKey(const ValueKey('butlerly-app-lock-screen'));
    final tagline = find.descendant(
      of: lockScreen,
      matching: find.text('YOUR MONEY. YOUR DEVICE. YOUR CONTROL.'),
    );
    final unlock = find.descendant(
      of: lockScreen,
      matching: find.widgetWithText(FilledButton, 'Unlock Butlerly'),
    );
    expect(tagline, findsOneWidget);
    expect(
      tester.getBottomLeft(tagline).dy,
      lessThan(tester.getTopLeft(unlock).dy),
    );
    await tester.tap(unlock);
    await tester.pumpAndSettle();
    expect(mountedWorkspace, isFalse);
    verification.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Private workspace'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Private workspace'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Unlock Butlerly'), findsOneWidget);
    expect(find.text('Private workspace', skipOffstage: false), findsNothing);
  });

  testWidgets('unreadable policy keeps workspace and fallback unmounted', (
    tester,
  ) async {
    final session = AppLockSession(
      readPolicy: () async => throw const FormatException(),
      authenticate: _verifiedChallenge,
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    await tester.pumpWidget(_host(session, const Text('Private workspace')));
    await tester.pumpAndSettle();
    expect(find.text('Private workspace'), findsNothing);
    expect(find.text('Unenrolled workspace'), findsNothing);
    expect(find.text('Unlock Butlerly'), findsNothing);
  });

  testWidgets('unenrolled policy uses the existing workspace path', (
    tester,
  ) async {
    final session = AppLockSession(
      readPolicy: () async => null,
      authenticate: () => throw StateError('Unexpected prompt'),
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    await tester.pumpWidget(_host(session, const Text('Private workspace')));
    await tester.pumpAndSettle();
    expect(find.text('Unenrolled workspace'), findsOneWidget);
  });

  testWidgets('unsaved amount survives a covered workspace round trip', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    final session = _timedSession(tester, lockOnBackground: false);
    await _openWorkspace(tester, session, _amountEditor(controller, focus));
    final field = find.byType(EditableText);
    await tester.enterText(field, '42.16');
    final editor = tester.state<EditableTextState>(field);
    expect(focus.hasFocus, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.bySemanticsLabel('Draft amount'), findsNothing);
    expect(focus.hasFocus, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(tester.state<EditableTextState>(field), same(editor));
    expect(controller.text, '42.16');
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });

  testWidgets(
    'software keyboard edits reset idle but controller writes do not',
    (tester) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      final session = _timedSession(tester);
      await _openWorkspace(tester, session, _amountEditor(controller, focus));
      await tester.showKeyboard(find.byType(EditableText));
      await tester.pump(const Duration(minutes: 4));
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '12.50',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange(start: 3, end: 5),
        ),
      );
      await tester.pump();
      expect(controller.text, '12.50');
      await tester.pump(const Duration(minutes: 4));
      expect(find.byType(EditableText), findsOneWidget);
      controller.text = '27.50';
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Unlock Butlerly'), findsOneWidget);
      expect(find.byType(EditableText, skipOffstage: false), findsNothing);
    },
  );

  testWidgets('ongoing touch scrolling extends the idle deadline', (
    tester,
  ) async {
    final session = _timedSession(tester);
    await _openWorkspace(
      tester,
      session,
      Scaffold(
        body: ListView.builder(
          itemBuilder: (_, index) => ListTile(title: Text('Row $index')),
          itemCount: 100,
        ),
      ),
    );
    final list = find.byType(ListView);
    final gesture = await tester.startGesture(tester.getCenter(list));
    await tester.pump(const Duration(minutes: 4));
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(minutes: 2));
    expect(list, findsOneWidget);
    await gesture.up();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

AppLockChallenge _verifiedChallenge() =>
    AppLockChallenge(result: Future.value(true), cancel: () async {});

AppLockSession _timedSession(
  WidgetTester tester, {
  bool lockOnBackground = true,
}) {
  final clock = tester.binding.clock;
  final startedAt = clock.now();
  final session = AppLockSession(
    readPolicy: () async => AppLockPolicy(lockOnBackground: lockOnBackground),
    authenticate: _verifiedChallenge,
    elapsedTime: () => clock.now().difference(startedAt),
  );
  addTearDown(session.dispose);
  return session;
}

Widget _amountEditor(TextEditingController controller, FocusNode focus) =>
    Scaffold(
      body: ButlerlyAmountField(
        controller: controller,
        focusNode: focus,
        decoration: const InputDecoration(labelText: 'Draft amount'),
        validator: (_) => null,
      ),
    );

Future<void> _openWorkspace(
  WidgetTester tester,
  AppLockSession session,
  Widget workspace,
) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(_host(session, workspace));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Unlock Butlerly'));
  await tester.pumpAndSettle();
}

Widget _host(AppLockSession session, Widget workspace) => MaterialApp(
  home: workspace,
  builder: (context, child) => ButlerlyAppLockGate(
    session: session,
    unenrolledChild: const Text('Unenrolled workspace'),
    child: child!,
  ),
);
