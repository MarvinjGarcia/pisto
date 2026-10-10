import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/features/auth/login_screen.dart';

import 'widget_test.dart' show FakeAuth;

class RegistrationAuth extends FakeAuth {
  int registrations = 0;
  bool registrationFails = false;
  String? lastEmail, password;
  Completer<bool>? pending;
  @override
  Future<bool> signUp(String email, String password) async {
    registrations++;
    lastEmail = email;
    this.password = password;
    if (registrationFails) throw Exception('private server details');
    return pending == null ? false : pending!.future;
  }
}

void main() {
  late RegistrationAuth auth;
  setUp(() => auth = RegistrationAuth());
  tearDown(() => auth.events.close());
  Future<void> render(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(
    WidgetTester tester, {
    String confirmation = 'password123',
  }) async {
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'person@example.invalid',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.enterText(find.byType(TextFormField).at(2), confirmation);
    await tester.ensureVisible(find.text('Registrarme'));
  }

  testWidgets(
    'registration validates confirmation and both password visibility controls',
    (tester) async {
      await render(tester);
      await fill(tester, confirmation: 'different');
      await tester.tap(find.text('Registrarme'));
      await tester.pumpAndSettle();
      expect(auth.registrations, 0);
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Mostrar contraseña'));
      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Mostrar confirmación'));
      await tester.tap(find.byTooltip('Mostrar confirmación'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byType(TextField).at(1))
            .obscureText,
        isFalse,
      );
      expect(
        tester
            .widget<TextField>(find.byType(TextField).at(2))
            .obscureText,
        isFalse,
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'short');
      await tester.ensureVisible(find.text('Registrarme'));
      await tester.tap(find.text('Registrarme'));
      await tester.pumpAndSettle();
      expect(auth.registrations, 0);
      expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);
    },
  );
  testWidgets('email confirmation returns to login and clears passwords', (
    tester,
  ) async {
    await render(tester);
    await fill(tester);
    await tester.tap(find.text('Registrarme'));
    await tester.pumpAndSettle();
    expect(auth.registrations, 1);
    expect(auth.lastEmail, 'person@example.invalid');
    expect(auth.password, 'password123');
    expect(
      find.text(
        'Revisa tu correo y confirma tu cuenta antes de iniciar sesión.',
      ),
      findsOneWidget,
    );
    expect(find.text('Confirmar contraseña'), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(1))
          .controller!
          .text,
      isEmpty,
    );
    expect(find.text('Ingresar'), findsOneWidget);
  });
  testWidgets(
    'busy registration blocks duplicate attempts and errors are sanitized',
    (tester) async {
      auth.pending = Completer<bool>();
      await render(tester);
      await fill(tester);
      await tester.tap(find.text('Registrarme'));
      await tester.pump();
      expect(auth.registrations, 1);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );
      auth.pending!.completeError(Exception('private server details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('private server details'), findsNothing);
      expect(
        find.textContaining('No pudimos crear la cuenta.'),
        findsOneWidget,
      );
    },
  );
}
