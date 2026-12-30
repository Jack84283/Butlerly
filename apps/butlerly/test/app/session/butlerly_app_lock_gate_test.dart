import 'dart:async';

import 'package:butlerly/app/session/butlerly_app_lock_gate.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cold launch holds the workspace until device verification', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final policy = Completer<AppLockPolicy?>();
    final verification = Completer<bool>();
    final session = AppLockSession(
      readPolicy: () => policy.future,
      authenticate: () => verification.future,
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
    await tester.tap(find.text('Unlock Butlerly'));
    await tester.pumpAndSettle();
    expect(mountedWorkspace, isFalse);
    verification.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Private workspace'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Private workspace', skipOffstage: false), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Unlock Butlerly'), findsOneWidget);
  });

  testWidgets('unreadable policy keeps workspace and fallback unmounted', (
    tester,
  ) async {
    final session = AppLockSession(
      readPolicy: () async => throw const FormatException(),
      authenticate: () async => true,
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
      authenticate: () async => throw StateError('Unexpected prompt'),
      elapsedTime: () => Duration.zero,
    );
    addTearDown(session.dispose);
    await tester.pumpWidget(_host(session, const Text('Private workspace')));
    await tester.pumpAndSettle();
    expect(find.text('Unenrolled workspace'), findsOneWidget);
  });
}

Widget _host(AppLockSession session, Widget workspace) => MaterialApp(
  home: ButlerlyAppLockGate(
    session: session,
    unenrolledChild: const Text('Unenrolled workspace'),
    child: workspace,
  ),
);
