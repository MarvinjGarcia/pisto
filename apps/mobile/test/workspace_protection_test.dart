import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/auth/workspace_protection.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/shortcuts/app_shortcuts.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/workspaces/workspace_selection.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;
import 'workspaces_test.dart' show Spaces, press, openWorkspacePicker;
import 'movements_test.dart' show FakeMovements;
import 'shell_tabs_test.dart' show ColdStartShortcuts;
import 'biometric_test.dart' show FakePreferences;

class ProtectionPreferences implements WorkspaceProtectionPreferences {
  final values = <(String, String), bool>{};
  bool failRead = false, failWrite = false;
  @override
  Future<bool> read(String user, String workspace) async {
    if (failRead) throw StateError('Read failed');
    return values[(user, workspace)] ?? false;
  }

  @override
  Future<void> write(String user, String workspace, bool protected) async {
    if (failWrite) throw StateError('Write failed');
    values[(user, workspace)] = protected;
  }
}

class DeviceAuthentication implements BiometricGateway {
  bool supported = true, accepted = true, fail = false;
  int calls = 0;
  Completer<bool>? pending;
  @override
  Future<bool> available() async => supported;
  @override
  Future<bool> authenticate() async {
    calls++;
    if (fail) throw StateError('Authentication failed');
    return pending == null ? accepted : await pending!.future;
  }
}

void main() {
  late DeviceAuthentication device;
  late ProtectionPreferences prefs;
  late WorkspaceProtection protection;
  late DateTime clock;
  const catalog = {'one': 'Personal', 'two': 'Respaldo'};
  setUp(() {
    device = DeviceAuthentication();
    prefs = ProtectionPreferences();
    clock = DateTime(2026, 12, 12, 9);
    protection = WorkspaceProtection(
      gateway: device,
      preferences: prefs,
      now: () => clock,
    );
    protection.bind('user');
  });
  tearDown(() => protection.dispose());

  group('reusing the app biometric unlock', () {
    late BiometricLock lock;
    late DeviceAuthentication appDevice;
    late DateTime now;
    setUp(() async {
      now = DateTime(2026, 11, 11);
      appDevice = DeviceAuthentication();
      lock = BiometricLock(
        gateway: appDevice,
        preferences: FakePreferences()..values['user'] = true,
        now: () => now,
      );
      await lock.bind('user');
      protection.dispose();
      protection = WorkspaceProtection(
        gateway: device,
        preferences: prefs,
        biometricLock: lock,
        now: () => clock,
      )..bind('user');
      prefs.values[('user', 'one')] = true;
      prefs.values[('user', 'two')] = true;
      await protection.load(catalog);
    });
    tearDown(() => lock.dispose());

    test('unlocks the restored space with a single system prompt', () async {
      protection.restore('one');
      await lock.unlock();
      expect(protection.allows('one'), true);
      expect(appDevice.calls, 1);
      expect(device.calls, 0);
      await protection.enter('two');
      expect(device.calls, 1);
    });

    test(
      'also works when workspace loading finishes after app unlock',
      () async {
        await lock.unlock();
        protection.restore('one');
        expect(protection.allows('one'), true);
        expect(device.calls, 0);
      },
    );

    test('first protected selection reuses the unlock only once', () async {
      prefs.values[('user', 'one')] = false;
      await protection.load(catalog);
      protection.restore('one');
      await lock.unlock();
      expect(await protection.enter('two'), true);
      expect(device.calls, 0);
      await protection.enter('one');
      await protection.enter('two');
      expect(device.calls, 1);
    });

    test('an unlock expires after 30 seconds', () async {
      await lock.unlock();
      now = now.add(const Duration(seconds: 30));
      protection.restore('one');
      expect(protection.blocked, true);
      await protection.enter('one');
      expect(device.calls, 1);
    });

    test(
      'background and account changes invalidate the pending unlock',
      () async {
        await lock.unlock();
        protection.lock();
        protection.resume();
        protection.restore('one');
        expect(protection.blocked, true);
        await lock.bind('user');
        await lock.unlock();
        await lock.bind('other');
        protection.restore('one');
        expect(protection.blocked, true);
      },
    );

    test(
      'password login, cancelled biometrics and settings grant no entry',
      () async {
        await lock.bind('user', authenticated: true);
        protection.restore('one');
        expect(protection.blocked, true);
        appDevice.accepted = false;
        await lock.unlock();
        expect(protection.blocked, true);
        appDevice.accepted = true;
        await lock.setEnabled(true);
        expect(protection.blocked, true);
      },
    );

    test('security settings always require a fresh verification', () async {
      await lock.unlock();
      await protection.setProtected('one', false);
      expect(device.calls, 1);
    });
  });

  test(
    'protected entries require fresh verification after leaving or restoring',
    () async {
      prefs.values[('user', 'one')] = true;
      await protection.load(catalog);
      protection.restore('one');
      expect(protection.blocked, true);
      expect(await protection.enter('one'), true);
      expect(await protection.enter('one'), true);
      expect(device.calls, 1);
      expect(await protection.enter('two'), true);
      expect(await protection.enter('one'), true);
      expect(device.calls, 2);
      protection.restore('one');
      expect(protection.blocked, true);
      expect(await protection.enter('one'), true);
      expect(device.calls, 3);
    },
  );

  for (final failure in ['cancel', 'unavailable', 'exception']) {
    test(
      '$failure preserves the active space and denies protected entry',
      () async {
        prefs.values[('user', 'two')] = true;
        await protection.load(catalog);
        protection.restore('one');
        device.accepted = failure != 'cancel';
        device.supported = failure != 'unavailable';
        device.fail = failure == 'exception';
        expect(await protection.enter('two'), false);
        expect(protection.active, 'one');
        expect(protection.allows('one'), true);
        expect(protection.allows('two'), false);
      },
    );
  }

  test('both protection changes authenticate and failed writes preserve the setting', () async {
    await protection.load(catalog);
    protection.restore('one');
    await protection.setProtected('one', true);
    expect(protection.isProtected('one'), true);
    expect(device.calls, 1);
    device.accepted = false;
    await protection.setProtected('one', false);
    expect(protection.isProtected('one'), true);
    device.accepted = true;
    prefs.failWrite = true;
    await protection.setProtected('one', false);
    expect(protection.isProtected('one'), true);
    prefs.failWrite = false;
    await protection.setProtected('one', false);
    expect(protection.isProtected('one'), false);
    expect(device.calls, 4);
  });

  test('settings are separate by user and a pending old-user authentication is discarded', () async {
    prefs.values[('user', 'two')] = true;
    await protection.load(catalog);
    protection.restore('one');
    device.pending = Completer<bool>();
    final entering = protection.enter('two');
    await Future<void>.delayed(Duration.zero);
    expect(await protection.enter('two'), false); // No parallel prompts.
    protection.bind('other');
    await protection.load(catalog);
    device.pending!.complete(true);
    expect(await entering, false);
    expect(protection.active, isNull);
    expect(protection.isProtected('two'), false);
    protection.bind('user');
    await protection.load(catalog);
    expect(protection.isProtected('two'), true);
  });

  test('storage errors never default to unprotected access', () async {
    prefs.failRead = true;
    await expectLater(protection.load(catalog), throwsStateError);
    expect(protection.ready, false);
    expect(await protection.enter('one'), false);
    expect(protection.isProtected('one'), true);
  });

  test('a quick trip to another app keeps the open space', () async {
    prefs.values[('user', 'one')] = true;
    await protection.load(catalog);
    protection.restore('one');
    await protection.enter('one');
    expect(device.calls, 1);
    // Android reports hidden and then paused for one trip away.
    protection.lock();
    protection.lock();
    expect(protection.blocked, true, reason: 'covered in recent apps');
    clock = clock.add(const Duration(minutes: 4));
    protection.resume();
    expect(protection.blocked, false);
    expect(device.calls, 1);
  });

  test('grace never restores a space that changed or was not open', () async {
    prefs.values[('user', 'one')] = true;
    prefs.values[('user', 'two')] = true;
    await protection.load(catalog);
    protection.restore('one');
    protection.lock();
    protection.resume();
    expect(protection.blocked, true, reason: 'was locked before leaving');
    await protection.enter('one');
    protection.lock();
    protection.restore('two');
    protection.resume();
    expect(protection.blocked, true, reason: 'selection changed meanwhile');
    protection.bind('other');
    expect(protection.allows('one'), false);
  });

  test(
    'a long absence revokes the active grant and rejects background results',
    () async {
      prefs.values[('user', 'one')] = true;
      await protection.load(catalog);
      protection.restore('one');
      await protection.enter('one');
      protection.lock();
      expect(protection.blocked, true);
      clock = clock.add(const Duration(minutes: 5));
      protection.resume();
      expect(protection.blocked, true);
      device.pending = Completer<bool>();
      final entering = protection.enter('one');
      await Future<void>.delayed(Duration.zero);
      protection.lock();
      device.pending!.complete(true);
      expect(await entering, false);
      expect(protection.blocked, true);
    },
  );

  group('in the app', () {
    late FakeAuth auth;
    late SessionController session;
    late ThemeController theme;
    late FakeFinance finance;
    late MemoryWorkspaceSelection selection;
    late MemoryUsageStore usage;
    late PrivacyController privacy;

    Future<void> render(
      WidgetTester tester, {
      bool management = false,
      AppShortcuts? shortcuts,
      BiometricLock? biometricLock,
    }) async {
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      finance = management ? Spaces() : FakeFinance();
      selection = MemoryWorkspaceSelection();
      usage = MemoryUsageStore();
      privacy = PrivacyController(usage);
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: finance,
          theme: theme,
          workspaceProtection: protection,
          biometricLock: biometricLock,
          workspaceSelection: selection,
          workspaces: management ? finance as Spaces : null,
          usage: usage,
          privacy: privacy,
          shortcuts: shortcuts,
          movements: shortcuts == null ? null : FakeMovements(),
        ),
      );
      await tester.pumpAndSettle();
    }

    tearDown(() async {
      session.dispose();
      theme.dispose();
      privacy.dispose();
      await auth.events.close();
      await auth.recoveryEvents.close();
    });

    testWidgets(
      'app unlock reveals the protected space without a second prompt',
      (tester) async {
        final appDevice = DeviceAuthentication();
        final lock = BiometricLock(
          gateway: appDevice,
          preferences: FakePreferences()..values['user'] = true,
        );
        addTearDown(lock.dispose);
        await lock.bind('user');
        protection.dispose();
        protection = WorkspaceProtection(
          gateway: device,
          preferences: prefs,
          biometricLock: lock,
          now: () => clock,
        );
        prefs.values[('user', 'one')] = true;
        await render(tester, biometricLock: lock);
        expect(find.text('Bienvenido de nuevo'), findsOneWidget);
        expect(finance.calls, isEmpty);
        await press(tester, 'Desbloquear');
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text('Espacio protegido'), findsNothing);
        expect(appDevice.calls, 1);
        expect(device.calls, 0);
      },
    );

    testWidgets(
      'cold protected space never builds financial content before unlock',
      (tester) async {
        prefs.values[('user', 'one')] = true;
        await render(tester);
        expect(find.text('Espacio protegido'), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
        expect(finance.calls, isEmpty);
        device.accepted = false;
        await press(tester, 'Desbloquear espacio');
        expect(finance.calls, isEmpty);
        device.accepted = true;
        await press(tester, 'Desbloquear espacio');
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(finance.calls, contains('one'));
      },
    );

    testWidgets(
      'cancelled switching keeps the active selection; success enters and relocks after a long absence',
      (tester) async {
        prefs.values[('user', 'two')] = true;
        await render(tester);
        device.accepted = false;
        await openWorkspacePicker(tester);
        await press(tester, 'Respaldo');
        expect(
          tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
          'one',
        );
        expect(await selection.read('user'), 'one');
        expect(finance.calls, isNot(contains('two')));
        device.accepted = true;
        await openWorkspacePicker(tester);
        await press(tester, 'Respaldo');
        expect(
          tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
          'two',
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        expect(protection.blocked, true);
        clock = clock.add(const Duration(minutes: 6));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Espacio protegido'), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);
        await press(tester, 'Desbloquear espacio');
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'cold lock offers another space and privacy follows each selection',
      (tester) async {
        prefs.values[('user', 'one')] = true;
        await render(tester);
        await press(tester, 'Usar Respaldo');
        expect(
          tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
          'two',
        );
        privacy.setHideTotals(true);
        privacy.setHideAmounts(true);
        await tester.pumpAndSettle();
        await openWorkspacePicker(tester);
        await press(tester, 'Personal');
        expect(privacy.hideTotals, false);
        expect(privacy.hideAmounts, false);
        await openWorkspacePicker(tester);
        await press(tester, 'Respaldo');
        expect(privacy.hideTotals, true);
        expect(privacy.hideAmounts, true);
        expect(
          await usage.hideBalances(
            scope: PrivacyController.scopeKey('user', 'two'),
          ),
          true,
        );
        expect(
          await usage.hideBalances(
            scope: PrivacyController.scopeKey('user', 'one'),
          ),
          false,
        );
      },
    );

    testWidgets('switching apps briefly keeps the space and its routes', (
      tester,
    ) async {
      prefs.values[('user', 'one')] = true;
      await render(tester, management: true);
      await press(tester, 'Desbloquear espacio');
      await openWorkspacePicker(tester);
      await press(tester, 'Gestionar espacios');
      final prompts = device.calls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // Frames stop while paused; the controller already covers the space.
      expect(protection.blocked, true);
      clock = clock.add(const Duration(minutes: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Espacio protegido'), findsNothing);
      expect(find.text('Espacios'), findsOneWidget);
      expect(device.calls, prompts);
    });

    testWidgets('cold shortcuts wait for workspace verification', (
      tester,
    ) async {
      prefs.values[('user', 'one')] = true;
      await render(tester, shortcuts: ColdStartShortcuts());
      expect(find.text('Espacio protegido'), findsOneWidget);
      expect(find.text('Nuevo movimiento'), findsNothing);
      expect(finance.calls, isEmpty);
      await press(tester, 'Desbloquear espacio');
      expect(find.text('Nuevo movimiento'), findsOneWidget);
    });

    testWidgets(
      'background locking preserves routes until the active space is verified',
      (tester) async {
        prefs.values[('user', 'one')] = true;
        await render(tester, management: true);
        await press(tester, 'Desbloquear espacio');
        await openWorkspacePicker(tester);
        await press(tester, 'Gestionar espacios');
        expect(find.text('Espacios'), findsOneWidget);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        clock = clock.add(const Duration(minutes: 6));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Espacio protegido'), findsOneWidget);
        expect(find.text('Usar Compartido'), findsNothing);
        expect(find.text('Espacios'), findsNothing);
        await press(tester, 'Desbloquear espacio');
        expect(find.text('Espacios'), findsOneWidget);
        await press(tester, 'Abrir espacio');
        expect(
          tester.widget<HomeScreen>(find.byType(HomeScreen)).workspace.id,
          'two',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Espacios'), findsNothing);
      },
    );

    testWidgets(
      'management exposes independent protection toggles including viewer spaces',
      (tester) async {
        await render(tester, management: true);
        await openWorkspacePicker(tester);
        await press(tester, 'Gestionar espacios');
        expect(find.text('Proteger este espacio'), findsNWidgets(2));
        final toggles = find.byType(SwitchListTile);
        await tester.ensureVisible(toggles.first);
        await tester.tap(toggles.first);
        await tester.pumpAndSettle();
        expect(protection.isProtected('one'), true);
        expect(protection.isProtected('two'), false);
        device.accepted = false;
        await tester.tap(toggles.first);
        await tester.pumpAndSettle();
        expect(protection.isProtected('one'), true);
        expect(find.text('Espacio protegido'), findsNothing);
        expect(find.text('Proteger este espacio'), findsNWidgets(2));
        expect(Navigator.of(tester.element(toggles.first)).canPop(), true);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      },
    );
  });
}
