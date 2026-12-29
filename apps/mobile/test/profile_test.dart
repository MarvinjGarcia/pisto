import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/avatar/avatar.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/profile/profile_screen.dart';
import 'package:money_manager/features/settings/settings_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'settings_test.dart' show FakeSettings;
import 'widget_test.dart' show FakeAuth;

/// Solo reconoce su contraseña.
class StrictAuth extends FakeAuth {
  StrictAuth() : super('user');
  final attempts = <(String, String)>[];
  @override
  Future<void> signIn(String email, String password) async {
    attempts.add((email, password));
    if (password != 'la-de-ahora') {
      throw const AuthException('no', code: 'invalid_credentials');
    }
  }
}

void main() {
  late StrictAuth auth;
  late FakeSettings settings;
  final saved = <ProfileSettings>[];
  var signOuts = 0;

  Future<void> open(WidgetTester tester, {ProfileSettings? initial}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    saved.clear();
    signOuts = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: ProfileScreen(
            auth: auth,
            settings: settings,
            initial: initial,
            onSaved: saved.add,
            onSignOut: () => signOuts++,
          ),
        ),
      ),
    );
  }

  setUp(() {
    auth = StrictAuth();
    settings = FakeSettings();
  });
  tearDown(() => auth.events.close());

  Future<void> write(WidgetTester tester, String name) async {
    await tester.tap(find.text('Nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), name);
    await tester.pump();
  }

  testWidgets('everything about the person is on one page', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(tester.widget<PistoAvatar>(find.byType(PistoAvatar)).size, 88);
    expect(find.text('test@example.invalid'), findsOneWidget);
    expect(find.text('Marvin'), findsOneWidget);
    for (final row in ['Nombre', 'Zona horaria', 'Cambiar contraseña']) {
      expect(find.text(row), findsOneWidget);
    }
    // Salir va al final, lejos de lo que se toca a diario.
    expect(
      tester.getTopLeft(find.text('Cerrar sesión')).dy,
      greaterThan(tester.getBottomLeft(find.text('Cambiar contraseña')).dy),
    );
    await tester.tap(find.text('Cerrar sesión'));
    expect(signOuts, 1);
    // El avatar se cambia aquí mismo.
    await tester.tap(find.byTooltip('Cambiar avatar'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('leaving with an unsaved name asks before losing it', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await write(tester, 'Zoila');
    // Tocar fuera, el botón de atrás y «Cancelar»: los tres preguntan.
    for (final leave in [
      () => tester.tapAt(const Offset(10, 10)),
      () => tester.binding.handlePopRoute(),
      () => tester.tap(find.text('Cancelar')),
    ]) {
      await leave();
      await tester.pumpAndSettle();
      expect(find.text('¿Descartar cambios?'), findsOneWidget);
      await tester.tap(find.text('Seguir editando'));
      await tester.pumpAndSettle();
      expect(find.text('Zoila'), findsOneWidget);
    }
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Tu nombre'), findsNothing);
    expect(find.text('Marvin'), findsOneWidget);
    expect(settings.profiles, 0);
  });

  testWidgets('without changes the sheet just closes', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await write(tester, 'Marvin');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar cambios?'), findsNothing);
    expect(find.text('Tu nombre'), findsNothing);
    // «Guardar» sin haber cambiado nada tampoco molesta al servidor.
    await write(tester, ' Marvin ');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Tu nombre'), findsNothing);
    expect(settings.profiles, 0);
  });

  testWidgets('a failed save keeps what was written and says why', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();
    await write(tester, '  ');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe tu nombre.'), findsOneWidget);
    settings.fail = true;
    await tester.enterText(find.byType(TextFormField), 'Zoila');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Revisa tu conexión'), findsOneWidget);
    expect(find.textContaining('private error'), findsNothing);
    expect(find.text('Zoila'), findsOneWidget);
    expect(saved, isEmpty);
    settings.fail = false;
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(saved.single.displayName, 'Zoila');
  });

  testWidgets('the time zone is saved on choosing it', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zona horaria'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tegucigalpa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tegucigalpa'));
    await tester.pumpAndSettle();
    expect(settings.profileValues, ['Marvin', 'America/Tegucigalpa']);
    expect(find.text('Honduras'), findsOneWidget);
    expect(find.text('Zona horaria guardada.'), findsOneWidget);
  });

  testWidgets('a person without a name is asked for it, and both are saved', (
    tester,
  ) async {
    settings.stored = const ProfileSettings('', 'UTC');
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Escríbelo aquí'), findsOneWidget);
    await tester.tap(find.text('Zona horaria'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tegucigalpa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tegucigalpa'));
    await tester.pumpAndSettle();
    expect(settings.profiles, 0);
    await tester.enterText(find.byType(TextFormField), 'Zoila');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(settings.profileValues, ['Zoila', 'America/Tegucigalpa']);
  });

  testWidgets('a late reading never undoes what was just saved', (
    tester,
  ) async {
    settings.pending = Completer();
    await open(tester, initial: const ProfileSettings('Marvin', 'UTC'));
    await tester.pump();
    // Lo que ya se sabía se ve desde el principio, sin esperar.
    expect(find.text('Marvin'), findsOneWidget);
    await write(tester, 'Zoila');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    settings.pending!.complete(const ProfileSettings('Marvin', 'UTC'));
    await tester.pumpAndSettle();
    expect(find.text('Zoila'), findsOneWidget);
    expect(find.text('Marvin'), findsNothing);
  });

  testWidgets('the password changes only with the current one', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar contraseña'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Cambiar');
    Future<void> fill(String current, String next, String again) async {
      for (final (i, text) in [current, next, again].indexed) {
        await tester.enterText(find.byType(TextFormField).at(i), text);
      }
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    await fill('la-de-ahora', 'corta', 'corta');
    expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);
    await fill('la-de-ahora', 'la-de-ahora', 'la-de-ahora');
    expect(find.text('Elige una distinta de la actual.'), findsOneWidget);
    await fill('la-de-ahora', 'otra-nueva', 'otra-nuevo');
    expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
    expect(auth.attempts, isEmpty);
    await fill('una-mala', 'otra-nueva', 'otra-nueva');
    expect(find.text('La contraseña actual no es esa.'), findsOneWidget);
    expect(auth.passwords, isEmpty);
    await fill('la-de-ahora', 'otra-nueva', 'otra-nueva');
    expect(auth.attempts.last, ('test@example.invalid', 'la-de-ahora'));
    expect(auth.passwords, ['otra-nueva']);
    expect(find.text('Contraseña cambiada.'), findsOneWidget);
  });

  test('password errors never show the server words', () {
    expect(
      passwordFailure(const AuthException('secret', code: 'weak_password')),
      startsWith('Esa contraseña es fácil de adivinar'),
    );
    expect(passwordFailure(Exception('secret')), isNot(contains('secret')));
  });

  test('a time zone is named by its country, or its city if it is unknown', () {
    expect(timezoneLabel('America/Tegucigalpa'), 'Honduras');
    expect(timezoneLabel('America/Tijuana'), 'México · Tijuana');
    expect(timezoneLabel('Asia/Somewhere_New'), 'Somewhere New');
  });
}
