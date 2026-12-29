import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/recents_cover.dart';
import 'package:money_manager/core/auth/workspace_protection.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'biometric_test.dart' show FakeBiometrics, FakePreferences;
import 'workspace_protection_test.dart' show ProtectionPreferences;

/// Lo que se le pide al teléfono: tapar o no la app en las recientes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pisto/recents');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Object?> asked;
  late bool oldAndroid;
  late FakePreferences prefs;
  late BiometricLock lock;
  setUp(() {
    asked = [];
    oldAndroid = false;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'cover');
      asked.add(call.arguments);
      return oldAndroid;
    });
    prefs = FakePreferences();
    lock = BiometricLock(gateway: FakeBiometrics(), preferences: prefs);
  });
  tearDown(() {
    lock.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('with the lock on it is always covered', () async {
    prefs.values['a'] = true;
    final cover = RecentsCover(lock: lock);
    addTearDown(cover.dispose);
    await cover.load();
    expect(asked, [false], reason: 'sin sesión no hay nada que tapar');
    // Mientras no se sepa si hay bloqueo, también.
    final reading = lock.bind('a');
    expect(cover.covered, isTrue);
    await reading;
    await lock.unlock();
    await pumpEventQueue();
    expect(cover.required, isTrue);
    expect(asked, [false, true]);
    // Al quitarlo, se vuelve a ver.
    await lock.setEnabled(false);
    await pumpEventQueue();
    expect(asked, [false, true, false]);
  });

  test(
    'without the lock, only if it was chosen; and it is remembered',
    () async {
      final cover = RecentsCover(lock: lock);
      addTearDown(cover.dispose);
      await lock.bind('a');
      await cover.load();
      await pumpEventQueue();
      expect(cover.covered, isFalse);
      await cover.choose(true);
      expect(asked.last, true);
      final next = RecentsCover(lock: lock);
      addTearDown(next.dispose);
      await next.load();
      expect(next.chosen, isTrue);
      expect(next.covered, isTrue);
    },
  );

  test('a protected space on screen is covered too', () async {
    final spaces = ProtectionPreferences()..values[('a', 'two')] = true;
    final protection = WorkspaceProtection(
      gateway: FakeBiometrics(),
      preferences: spaces,
    )..bind('a');
    addTearDown(protection.dispose);
    final cover = RecentsCover(protection: protection);
    addTearDown(cover.dispose);
    await cover.load();
    await protection.load({'one': 'Personal', 'two': 'Negocio'});
    protection.restore('one');
    expect(cover.covered, isFalse);
    await protection.enter('two');
    await pumpEventQueue();
    expect(protection.allows('two'), isTrue);
    expect(asked, [false, true]);
  });

  test('it says when covering also blocks screenshots', () async {
    oldAndroid = true;
    final cover = RecentsCover();
    addTearDown(cover.dispose);
    await cover.choose(true);
    expect(cover.blocksScreenshots, isTrue);
  });

  test('a phone without the native side does not fail', () async {
    messenger.setMockMethodCallHandler(channel, null);
    final cover = RecentsCover();
    addTearDown(cover.dispose);
    await cover.choose(true);
    expect(cover.covered, isTrue);
  });
}
