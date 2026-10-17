import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/biometric_gate.dart';
import 'package:money_manager/core/auth/session_controller.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

import 'package:money_manager/app.dart';
import 'package:money_manager/core/theme/theme_controller.dart';

class FakeBiometrics implements BiometricGateway {
  bool supported = true, accepted = true;
  Completer<bool>? pending;
  @override
  Future<bool> available() async => supported;
  @override
  Future<bool> authenticate() async =>
      pending == null ? accepted : await pending!.future;
}

class FakePreferences implements BiometricPreferences {
  final values = <String, bool>{};
  Completer<bool>? pending;
  bool fail = false;
  @override
  Future<bool> read(String user) async {
    if (fail) throw Exception();
    if (pending != null) return pending!.future;
    return values[user] ?? false;
  }

  @override
  Future<void> write(String user, bool value) async {
    if (fail) throw Exception();
    values[user] = value;
  }
}

class FailedSignOutAuth extends FakeAuth {
  FailedSignOutAuth() : super('user');
  @override
  Future<void> signOut() async => throw Exception('Synthetic failure');
}

void main() {
  late FakeBiometrics bio;
  late FakePreferences prefs;
  late BiometricLock lock;
  setUp(() {
    bio = FakeBiometrics();
    prefs = FakePreferences();
    lock = BiometricLock(gateway: bio, preferences: prefs);
  });
  tearDown(() => lock.dispose());
  testWidgets(
    'password login opens the app; next launch still requires biometrics',
    (tester) async {
      final auth = FakeAuth();
      final session = SessionController(auth);
      final theme = ThemeController(persist: false);
      prefs.values['user'] = true;
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          biometricLock: lock,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.invalid',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'synthetic-password',
      );
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(auth.signIns, 1);
      expect(lock.enabled, true);
      expect(lock.blocked, false);
      expect(find.text('Bienvenido de nuevo'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await lock.bind('user');
      expect(lock.blocked, true);
      session.dispose();
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    },
  );
  testWidgets('failed sign-out never removes the lock or saved preference', (
    tester,
  ) async {
    final auth = FailedSignOutAuth();
    final session = SessionController(auth);
    final theme = ThemeController(persist: false);
    prefs.values['user'] = true;
    await lock.bind('user');
    await tester.pumpWidget(
      MoneyManagerApp(
        session: session,
        repository: FakeFinance(),
        theme: theme,
        biometricLock: lock,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Volver a iniciar sesión'));
    await tester.pumpAndSettle();
    expect(lock.blocked, true);
    expect(prefs.values['user'], true);
    expect(auth.userId, 'user');
    expect(
      find.text('No pudimos cerrar sesión. Intenta nuevamente.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    theme.dispose();
    await auth.events.close();
    await auth.recoveryEvents.close();
  });
  testWidgets(
    'fallback signs out before removing protection and account changes are bound',
    (tester) async {
      final auth = FakeAuth('user');
      final session = SessionController(auth);
      final theme = ThemeController(persist: false);
      prefs.values['user'] = true;
      await lock.bind('user');
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
          biometricLock: lock,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bienvenido de nuevo'), findsOneWidget);
      await tester.tap(find.text('Volver a iniciar sesión'));
      await tester.pumpAndSettle();
      expect(auth.userId, null);
      expect(lock.user, null);
      expect(prefs.values['user'], false);
      prefs.values['user'] = true;
      await auth.signIn('test@example.invalid', 'synthetic-password');
      await tester.pumpAndSettle();
      expect(lock.user, 'user');
      expect(find.text('Bienvenido de nuevo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      theme.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    },
  );
  test('opt-in requires successful biometrics, disabling too', () async {
    await lock.bind('a');
    expect(lock.blocked, false);
    bio.accepted = false;
    await lock.setEnabled(true);
    expect(prefs.values, isEmpty);
    bio.accepted = true;
    await lock.setEnabled(true);
    expect(prefs.values['a'], true);
    lock.lock();
    expect(lock.blocked, true);
    bio.accepted = false;
    await lock.unlock();
    expect(lock.blocked, true);
    await lock.setEnabled(false);
    expect(lock.enabled, true);
    bio.accepted = true;
    await lock.unlock();
    expect(lock.blocked, false);
    await lock.setEnabled(false);
    expect(prefs.values['a'], false);
  });
  test('cold start is locked and unsupported device cannot bypass', () async {
    prefs.values['a'] = true;
    await lock.bind('a');
    expect(lock.blocked, true);
    bio.supported = false;
    await lock.unlock();
    expect(lock.blocked, true);
    expect(lock.message, isNotNull);
  });
  test(
    'backgrounding during fresh-login preferences still protects the session',
    () async {
      prefs.pending = Completer<bool>();
      final binding = lock.bind('a', authenticated: true);
      lock.lock();
      prefs.pending!.complete(true);
      await binding;
      expect(lock.ready, true);
      expect(lock.blocked, true);
    },
  );
  test('storage errors fail closed', () async {
    prefs.fail = true;
    await lock.bind('a');
    expect(lock.blocked, true);
    expect(lock.ready, false);
  });
  test('late biometric completion cannot unlock another account or a backgrounded app', () async {
    prefs.values['a'] = true;
    await lock.bind('a');
    bio.pending = Completer<bool>();
    final future = lock.unlock();
    await Future<void>.delayed(Duration.zero);
    lock.lock();
    bio.pending!.complete(true);
    await future;
    expect(lock.blocked, true);
    bio.pending = Completer<bool>();
    final other = lock.unlock();
    await Future<void>.delayed(Duration.zero);
    prefs.values['b'] = true;
    await lock.bind('b');
    bio.pending!.complete(true);
    await other;
    expect(lock.blocked, true);
    expect(lock.user, 'b');
    await lock.bind(null);
    expect(lock.blocked, false);
  });
  testWidgets('gate hides routes and honors the five-minute grace period', (
    tester,
  ) async {
    final auth = FakeAuth('a');
    final session = SessionController(auth);
    var now = DateTime(2026, 10, 17, 12);
    prefs.values['a'] = true;
    await lock.bind('a');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => BiometricGate(
          lock: lock,
          session: session,
          now: () => now,
          child: child!,
        ),
        home: const Scaffold(body: Text('Financial data')),
      ),
    );
    expect(find.text('Financial data'), findsNothing);
    await tester.tap(find.text('Desbloquear'));
    await tester.pumpAndSettle();
    expect(find.text('Financial data'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Financial data'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(lock.blocked, false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(lock.blocked, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(lock.blocked, false);
    expect(find.text('Financial data'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    now = now.add(const Duration(minutes: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Bienvenido de nuevo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    await auth.events.close();
  });
}
