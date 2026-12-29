import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/auth/biometric_lock.dart';
import 'package:money_manager/core/auth/phone_unlock.dart';
import 'package:money_manager/core/auth/recents_cover.dart';
import 'package:money_manager/core/auth/workspace_protection.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/settings/security_screen.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'biometric_test.dart' show FakeBiometrics, FakePreferences;
import 'more_screen_test.dart' show loadFonts;
import 'widget_test.dart' show FakeAuth;
import 'workspace_protection_test.dart' show ProtectionPreferences;

void main() {
  late FakeBiometrics bio, spaceBio;
  late FakePreferences prefs;
  late BiometricLock lock;
  late RecentsCover recents;
  late WorkspaceProtection protection;
  late ProtectionPreferences spaces;
  late PrivacyController privacy;
  late FakeAuth auth;
  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    bio = FakeBiometrics();
    spaceBio = FakeBiometrics();
    prefs = FakePreferences();
    lock = BiometricLock(gateway: bio, preferences: prefs);
    spaces = ProtectionPreferences()..values[('a', 'two')] = true;
    protection = WorkspaceProtection(gateway: spaceBio, preferences: spaces)
      ..bind('a');
    await protection.load({
      'one': 'Personal',
      'two': 'Negocio',
      'three': 'Casa',
    });
    protection.restore('one');
    recents = RecentsCover(lock: lock, protection: protection);
    privacy = PrivacyController();
    auth = FakeAuth('a');
    await lock.bind('a', authenticated: true);
  });
  tearDown(() {
    recents.dispose();
    protection.dispose();
    lock.dispose();
    privacy.dispose();
  });

  Future<void> render(
    WidgetTester tester, {
    Size size = const Size(390, 1200),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      PrivacyScope(
        controller: privacy,
        child: BiometricScope(
          controller: lock,
          child: RecentsScope(
            controller: recents,
            child: MaterialApp(
              theme: pistoTheme(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SecurityScreen(protection: protection, auth: auth),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Una opción por lo que oye quien usa lector de pantalla.
  Finder option(String label) => find.bySemanticsLabel(label);
  bool on(WidgetTester tester, String label) =>
      tester.getSemantics(option(label)).flagsCollection.isToggled ==
      Tristate.isTrue;
  const cover = 'Tapar Pisto en las apps recientes';
  const totals = 'Ocultar saldos y totales';
  const amounts = 'Ocultar el importe de cada movimiento';
  const lockButton = 'Bloquear con huella o PIN';

  testWidgets('the shield says it and has the button to fix it', (
    tester,
  ) async {
    await protection.setProtected('two', false);
    await render(tester);
    expect(find.text('Pisto está abierta'), findsOneWidget);
    expect(find.byIcon(LucideIcons.shieldOff), findsOneWidget);
    expect(find.text('Al salir'), findsNothing, reason: 'nada que elegir aún');
    await tester.tap(find.text(lockButton));
    await tester.pumpAndSettle();
    expect(find.text('Pisto está protegida'), findsOneWidget);
    expect(find.byIcon(LucideIcons.shieldCheck), findsOneWidget);
    expect(prefs.values['a'], isTrue);
    await tester.tap(find.text('Quitar el bloqueo'));
    await tester.pumpAndSettle();
    expect(find.text('Pisto está abierta'), findsOneWidget);
    expect(prefs.values['a'], isFalse);
    expect(bio.prompts, 2, reason: 'quitarlo también pide confirmar');
  });

  testWidgets('protected spaces count, here and in Más', (tester) async {
    late BuildContext context;
    Future<String> summary() async {
      await tester.pumpWidget(
        BiometricScope(
          controller: lock,
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      return securitySummary(context, protection: protection);
    }

    await render(tester);
    expect(find.text('Protegida en parte'), findsOneWidget);
    expect(find.textContaining('1 de 3 espacios pide tu huella.'), findsOne);
    expect(await summary(), '1 espacio protegido');
    await protection.setProtected('one', true);
    await protection.setProtected('three', true);
    await render(tester);
    expect(
      find.textContaining('Tus 3 espacios piden tu huella al entrar, pero'),
      findsOneWidget,
    );
    expect(await summary(), '3 espacios protegidos');
    await lock.setEnabled(true);
    expect(await summary(), 'Bloqueo activado');
  });

  testWidgets('how long you can be away is chosen in one tap', (tester) async {
    prefs.values['a'] = true;
    await lock.bind('a', authenticated: true);
    final semantics = tester.ensureSemantics();
    await render(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Después de 5 minutos fuera')),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    await tester.tap(find.text('Al salir'));
    await tester.pumpAndSettle();
    expect(lock.grace, Duration.zero);
    expect(prefs.grace, {'a': 0});
    // Elegirlo no pide la huella.
    expect(bio.prompts, 0);
    semantics.dispose();
  });

  testWidgets('each small screen shows what is seen and covers it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await render(tester);
    for (final label in [cover, totals, amounts]) {
      expect(on(tester, label), isFalse, reason: label);
      expect(
        tester.getSemantics(option(label)),
        isSemantics(isButton: true, hasTapAction: true),
        reason: label,
      );
    }
    expect(find.text('L 12,450'), findsNWidgets(2));
    expect(find.text(maskedAmount), findsNothing);
    tester.semantics.tap(find.semantics.byLabel(totals));
    await tester.pumpAndSettle();
    expect(privacy.hideTotals, isTrue);
    expect(privacy.hideAmounts, isFalse);
    expect(find.text(maskedAmount), findsOneWidget);
    expect(find.text('−L 450'), findsOneWidget);
    await tester.tap(find.text('Importes'));
    await tester.pumpAndSettle();
    expect(privacy.hideAmounts, isTrue);
    expect(find.text('−L 450'), findsNothing);
    await tester.tap(find.text('Recientes'));
    await tester.pumpAndSettle();
    expect(recents.chosen, isTrue);
    expect(find.text('Tapada'), findsOneWidget);
    expect(find.text('L 12,450'), findsNothing);
    semantics.dispose();
  });

  testWidgets('it is read aloud in the order it is seen', (tester) async {
    prefs.values['a'] = true;
    await lock.bind('a', authenticated: true);
    final semantics = tester.ensureSemantics();
    await render(tester);
    final read = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ];
    final places = [
      for (final start in [
        'Pisto está protegida',
        'Quitar el bloqueo',
        'Qué se ve sin querer',
        cover,
        totals,
        amounts,
        '«Saldos» es el ojo',
        'Espacios con su propio bloqueo',
        'Proteger Personal',
        'Tu acceso',
        'Cambiar contraseña',
      ])
        read.indexWhere((label) => label.startsWith(start)),
    ];
    expect(places, isNot(contains(-1)), reason: '$read');
    expect(places, [...places]..sort(), reason: '$read');
    // Cada título va solo, sin lo que tiene debajo.
    expect(read, contains('Qué se ve sin querer'));
    semantics.dispose();
  });

  testWidgets('covering the recent apps comes with the lock', (tester) async {
    final semantics = tester.ensureSemantics();
    await render(tester);
    await tester.tap(find.text(lockButton));
    await tester.pumpAndSettle();
    expect(find.text('Va con el bloqueo'), findsOneWidget);
    expect(on(tester, cover), isTrue);
    // No hay nada que elegir: no se ofrece tocarla.
    expect(
      tester.getSemantics(option(cover)),
      isSemantics(isEnabled: false, hasTapAction: false),
    );
    await tester.tap(find.text('Recientes'));
    await tester.pumpAndSettle();
    expect(recents.chosen, isFalse);
    semantics.dispose();
  });

  testWidgets('a protected space already covers it, and it is said', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    protection.restore('two');
    await render(tester);
    expect(on(tester, cover), isTrue);
    expect(find.text('Tapada aquí'), findsOneWidget);
    final why = find.textContaining('mientras estés en «Negocio»');
    expect(why, findsOneWidget);
    // Se puede pedir también para los demás.
    await tester.tap(find.text('Recientes'));
    await tester.pumpAndSettle();
    expect(recents.chosen, isTrue);
    expect(find.text('Tapada'), findsOneWidget);
    expect(why, findsNothing);
    semantics.dispose();
  });

  testWidgets('an older Android says it blocks screenshots', (tester) async {
    const channel = MethodChannel('pisto/recents');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => true,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await render(tester);
    await tester.tap(find.text('Recientes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('capturas de pantalla'), findsOneWidget);
  });

  testWidgets('it says which space and can be the same in all', (tester) async {
    await privacy.useWorkspace('a', 'one');
    await render(tester);
    const all = 'Usar igual en todos mis espacios';
    expect(find.textContaining('solo en «Personal»'), findsOneWidget);
    expect(find.text(all), findsNothing, reason: 'ya son iguales');
    await tester.tap(find.text('Saldos'));
    await tester.pumpAndSettle();
    expect(await privacy.sameIn('a', ['two']), isFalse);
    await tester.tap(find.text(all));
    await tester.pumpAndSettle();
    expect(find.text('Quedó igual en tus 3 espacios.'), findsOneWidget);
    expect(find.text(all), findsNothing);
    for (final space in ['two', 'three']) {
      await privacy.useWorkspace('a', space);
      expect(privacy.hideTotals, isTrue, reason: space);
      expect(privacy.hideAmounts, isFalse, reason: space);
    }
  });

  testWidgets('each space is protected from here', (tester) async {
    final semantics = tester.ensureSemantics();
    await render(tester);
    expect(on(tester, 'Proteger Negocio'), isTrue);
    expect(on(tester, 'Proteger Casa'), isFalse);
    // Sin confirmar la identidad no cambia, y se dice.
    spaceBio.accepted = false;
    await tester.tap(find.text('Casa'));
    await tester.pumpAndSettle();
    expect(on(tester, 'Proteger Casa'), isFalse);
    final problem = find.textContaining('No se confirmó tu identidad');
    expect(problem, findsOneWidget);
    // Al volver a entrar ya no está.
    await render(tester);
    expect(problem, findsNothing);
    spaceBio.accepted = true;
    await tester.tap(find.text('Casa'));
    await tester.pumpAndSettle();
    expect(on(tester, 'Proteger Casa'), isTrue);
    expect(find.text('Pide tu huella al entrar'), findsNWidgets(2));
    expect(find.textContaining('2 de 3 espacios piden'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a problem is told here in its own words and then forgotten', (
    tester,
  ) async {
    bio.supported = false;
    await render(tester);
    await tester.tap(find.text(lockButton));
    await tester.pumpAndSettle();
    final problem = find.textContaining('no tiene huella ni bloqueo');
    expect(problem, findsOneWidget);
    // Aquí ya se está dentro: ese botón no existe en esta pantalla.
    expect(find.textContaining('iniciar sesión'), findsNothing);
    expect(lock.enabled, isFalse);
    // Al volver a entrar ya no está.
    await render(tester);
    expect(problem, findsNothing);
  });

  testWidgets('an iPhone talks about Face ID, or Touch ID if it has it', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => PhoneUnlock.touchId = false);
    try {
      await render(tester);
      expect(find.text('Bloquear con Face ID'), findsOneWidget);
      expect(find.byIcon(LucideIcons.scanFace), findsOneWidget);
      expect(find.text('Pide Face ID al entrar'), findsOneWidget);
      expect(find.textContaining('huella'), findsNothing);
      expect(find.textContaining('PIN'), findsNothing);
      PhoneUnlock.touchId = true;
      await render(tester);
      expect(find.text('Bloquear con Touch ID'), findsOneWidget);
      expect(find.byIcon(LucideIcons.scanFace), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the password is changed from here too', (tester) async {
    await render(tester);
    await tester.tap(find.text('Cambiar contraseña'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'la de antes');
    await tester.enterText(fields.at(1), 'una mucho mejor');
    await tester.enterText(fields.at(2), 'una mucho mejor');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar'));
    await tester.pumpAndSettle();
    expect(auth.passwords, ['una mucho mejor']);
    expect(find.text('Contraseña cambiada.'), findsOneWidget);
  });

  testWidgets('the other phones are signed out, asking first', (tester) async {
    await render(tester);
    final row = find.text('Cerrar sesión en otros teléfonos');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(auth.othersClosed, 0);
    // Si falla, no dice que quedó hecho.
    auth.failOthers = true;
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar en los demás'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No pudimos cerrar'), findsOneWidget);
    expect(find.textContaining('solo está abierta'), findsNothing);
    auth.failOthers = false;
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar en los demás'));
    await tester.pumpAndSettle();
    expect(auth.othersClosed, 1);
    expect(auth.userId, 'a', reason: 'aquí se sigue dentro');
    expect(
      find.text('Tu cuenta ya solo está abierta en este teléfono.'),
      findsOneWidget,
    );
  });

  testWidgets('at 200 % on a narrow phone nothing splits or overflows', (
    tester,
  ) async {
    prefs.values['a'] = true;
    await lock.bind('a', authenticated: true);
    await render(tester, size: const Size(320, 3200), scale: 2);
    expect(tester.takeException(), isNull);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    // Una opción por fila, con su nombre al lado del dibujo.
    expect(top('Saldos'), greaterThan(top('Recientes') + 60));
    expect(top('Importes'), greaterThan(top('Saldos') + 60));
    for (final name in ['Recientes', 'Importes', 'Negocio', 'Al salir']) {
      expect(tester.getRect(find.text(name)).right, lessThanOrEqualTo(320));
    }
  });
}
