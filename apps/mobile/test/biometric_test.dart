import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/biometric_gate.dart';
import 'package:money_manager/core/auth/session_controller.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

import 'package:money_manager/app.dart';
import 'package:money_manager/core/theme/theme_controller.dart';

class FakeBiometrics implements BiometricGateway {
  bool supported = true, accepted = true;
  int prompts = 0;
  Completer<bool>? pending;

  /// The system closed or refused the prompt.
  LocalAuthExceptionCode? throws;
  @override
  Future<bool> available() async => supported;
  @override
  Future<bool> authenticate() async {
    prompts++;
    if (throws case final code?) throw LocalAuthException(code: code);
    return pending == null ? accepted : await pending!.future;
  }
}

/// What the app asks of the system prompt.
class SystemPrompt extends LocalAuthPlatform with MockPlatformInterfaceMixin {
  AuthenticationOptions? asked;
  @override
  Future<bool> isDeviceSupported() async => true;
  @override
  Future<bool> deviceSupportsBiometrics() async => false;
  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => [];
  @override
  Future<bool> stopAuthentication() async => true;
  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    asked = options;
    return true;
  }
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

  final grace = <String, int>{};
  bool failGrace = false;
  @override
  Future<int?> readGrace(String user) async => grace[user];
  @override
  Future<void> writeGrace(String user, int minutes) async {
    if (failGrace) throw Exception();
    grace[user] = minutes;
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
    bio.accepted = false;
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
    await tester.tap(find.text('Cerrar sesión'));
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
      bio.accepted = false;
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
      // It says what it does before doing it, and it can be cancelled.
      await tester.tap(find.text('Volver a iniciar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar la sesión?'), findsOneWidget);
      expect(find.textContaining('El bloqueo quedará apagado'), findsOneWidget);
      expect(auth.userId, 'user');
      expect(prefs.values['user'], true);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Bienvenido de nuevo'), findsOneWidget);
      expect(auth.userId, 'user');
      expect(lock.blocked, true);
      await tester.tap(find.text('Volver a iniciar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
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
    expect(lock.issue, LockIssue.unavailable);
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
  testWidgets('the lock asks for what the phone has', (tester) async {
    final auth = FakeAuth('a');
    final session = SessionController(auth);
    prefs.values['a'] = true;
    bio.accepted = false;
    await lock.bind('a');
    final gate = MaterialApp(
      builder: (_, child) =>
          BiometricGate(lock: lock, session: session, child: child!),
      home: const SizedBox(),
    );
    await tester.pumpWidget(gate);
    await tester.pumpAndSettle();
    expect(find.textContaining('tu huella o el PIN'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.pumpWidget(gate);
      await tester.pumpAndSettle();
      expect(find.textContaining('Face ID o el código'), findsOneWidget);
      expect(find.textContaining('huella'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    await auth.events.close();
    await auth.recoveryEvents.close();
  });

  testWidgets('gate hides routes and honors the five-minute grace period', (
    tester,
  ) async {
    final auth = FakeAuth('a');
    final session = SessionController(auth);
    var now = DateTime(2026, 10, 17, 12);
    prefs.values['a'] = true;
    bio.accepted = false;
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
    await tester.pumpAndSettle();
    expect(find.text('Financial data'), findsNothing);
    bio.accepted = true;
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
    bio.accepted = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Bienvenido de nuevo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    await auth.events.close();
  });

  group('the prompt opens by itself', () {
    late FakeAuth auth;
    late SessionController session;
    late DateTime now;
    setUp(() {
      now = DateTime(2026, 12, 28, 9);
      auth = FakeAuth('a');
      session = SessionController(auth);
      prefs.values['a'] = true;
      lock.dispose();
      lock = BiometricLock(gateway: bio, preferences: prefs, now: () => now);
    });
    tearDown(() async {
      session.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    });

    Future<void> render(WidgetTester tester, {bool still = false}) async {
      await lock.bind('a');
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: BiometricGate(
              lock: lock,
              session: session,
              now: () => now,
              child: child!,
            ),
          ),
          home: const Scaffold(body: Text('Financial data')),
        ),
      );
    }

    void leave(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    void comeBack(WidgetTester tester) => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    testWidgets('on opening, without touching anything', (tester) async {
      await render(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 1);
      expect(find.text('Financial data'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('only once: after a «no» it waits for the button', (
      tester,
    ) async {
      bio.throws = LocalAuthExceptionCode.userCanceled;
      await render(tester);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(bio.prompts, 1);
      // Closing it is an answer, not a failure: nothing to explain.
      expect(lock.issue, isNull);
      expect(find.text('Desbloquear'), findsOneWidget);
      bio.throws = null;
      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();
      expect(bio.prompts, 2);
      expect(find.text('Financial data'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('again on coming back after the chosen time', (tester) async {
      prefs.grace['a'] = 1;
      await render(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 1);
      leave(tester);
      now = now.add(const Duration(seconds: 59));
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 1, reason: 'menos de un minuto fuera');
      expect(lock.blocked, isFalse);
      leave(tester);
      now = now.add(const Duration(minutes: 1));
      bio.accepted = false;
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 2);
      expect(lock.blocked, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('never while the app is behind', (tester) async {
      bio.accepted = false;
      await render(tester);
      await tester.pumpAndSettle();
      leave(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(bio.prompts, 1);
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 2);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a PIN typed in the system screen opens Pisto on return', (
      tester,
    ) async {
      // On Android 10 and earlier the PIN is another screen: the app goes behind
      // and the answer arrives before it is back in front.
      bio.pending = Completer<bool>();
      await render(tester);
      await tester.pump();
      expect(bio.prompts, 1);
      leave(tester);
      bio.pending!.complete(true);
      await tester.idle();
      expect(lock.blocked, isTrue, reason: 'todavía está atrás');
      now = now.add(const Duration(seconds: 2));
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(lock.blocked, isFalse);
      expect(bio.prompts, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a prompt closed by a call is asked again on return', (
      tester,
    ) async {
      final call = Completer<bool>();
      bio.pending = call;
      await render(tester);
      await tester.pump();
      leave(tester);
      call.completeError(
        const LocalAuthException(code: LocalAuthExceptionCode.systemCanceled),
      );
      await tester.idle();
      bio.pending = null;
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(bio.prompts, 2);
      expect(lock.blocked, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the welcome waits until the logo is in its place', (
      tester,
    ) async {
      bio.accepted = false;
      PistoBrandIntro.progress.value = 0;
      addTearDown(() => PistoBrandIntro.progress.value = 1);
      await render(tester);
      await tester.pump();
      double shown() => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.text('Bienvenido de nuevo'),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      PistoBrandIntro.progress.value = .3;
      await tester.pump();
      expect(shown(), 0, reason: 'el círculo todavía pasa por encima');
      PistoBrandIntro.progress.value = 1;
      await tester.pump();
      expect(shown(), 1);
      // Without animations it is there from the start.
      await tester.pumpWidget(const SizedBox());
      PistoBrandIntro.progress.value = 0;
      await render(tester, still: true);
      await tester.pump();
      expect(shown(), 1);
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('the prompt is offered once per lock and never from behind', () async {
    prefs.values['a'] = true;
    await lock.bind('a');
    lock.lock(rememberBackgroundSession: true);
    expect(lock.takePrompt(), isFalse, reason: 'la app está atrás');
    lock.resumeAfterBackground(const Duration(hours: 1), lock.grace);
    expect(lock.takePrompt(), isTrue);
    expect(lock.takePrompt(), isFalse);
  });

  test('each problem is told apart', () async {
    prefs.values['a'] = true;
    await lock.bind('a');
    for (final (code, issue) in [
      (LocalAuthExceptionCode.userCanceled, null),
      (LocalAuthExceptionCode.timeout, null),
      (LocalAuthExceptionCode.temporaryLockout, LockIssue.tooMany),
      (LocalAuthExceptionCode.biometricLockout, LockIssue.tooMany),
      (LocalAuthExceptionCode.noCredentialsSet, LockIssue.unavailable),
      (LocalAuthExceptionCode.unknownError, LockIssue.failed),
    ]) {
      bio.throws = code;
      await lock.unlock();
      expect(lock.issue, issue, reason: '$code');
      expect(lock.blocked, isTrue, reason: '$code');
    }
  });

  test(
    'the chosen time is remembered per account; anything else is five',
    () async {
      await lock.bind('a');
      expect(lock.grace, const Duration(minutes: 5));
      await lock.setGrace(const Duration(minutes: 15));
      expect(prefs.grace, {'a': 15});
      await lock.bind('b');
      expect(lock.grace, const Duration(minutes: 5));
      await lock.bind('a');
      expect(lock.grace, const Duration(minutes: 15));
      prefs.grace['a'] = 600;
      await lock.bind('a');
      expect(lock.grace, const Duration(minutes: 5));
      // If it cannot be saved it does not pretend.
      prefs.failGrace = true;
      await lock.setGrace(Duration.zero);
      expect(lock.grace, const Duration(minutes: 5));
      expect(lock.issue, LockIssue.failed);
    },
  );

  test(
    'the phone PIN is accepted, also without a fingerprint reader',
    () async {
      final before = LocalAuthPlatform.instance;
      final system = SystemPrompt();
      LocalAuthPlatform.instance = system;
      addTearDown(() => LocalAuthPlatform.instance = before);
      final device = DeviceBiometrics();
      expect(await device.available(), isTrue);
      expect(await device.authenticate(), isTrue);
      expect(system.asked!.biometricOnly, isFalse);
    },
  );
}
