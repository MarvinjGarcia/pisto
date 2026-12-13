import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/auth/login_screen.dart';
import 'package:money_manager/features/auth/new_password_screen.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

void main() {
  late FakeAuth auth;
  setUp(() => auth = FakeAuth());
  tearDown(() async => auth.events.close());

  Future<void> login(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
  }

  group('asking for the reset link', () {
    testWidgets('the login offers it and shows only the email field', (
      tester,
    ) async {
      await login(tester);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Tu pisto, en orden'), findsOneWidget);
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pump();
      expect(find.text('Restablecer contraseña'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Enviar enlace'), findsOneWidget);
      expect(find.text('¿Olvidaste tu contraseña?'), findsNothing);
    });

    testWidgets(
      'it validates the email and sends the link with the typed one',
      (tester) async {
        await login(tester);
        await tester.tap(find.text('¿Olvidaste tu contraseña?'));
        await tester.pump();
        await tester.tap(find.text('Enviar enlace'));
        await tester.pump();
        expect(find.text('Escribe un correo válido.'), findsOneWidget);
        expect(auth.resets, isEmpty);
        await tester.enterText(find.byType(TextFormField), ' ana@example.com ');
        await tester.tap(find.text('Enviar enlace'));
        await tester.pumpAndSettle();
        expect(auth.resets, ['ana@example.com']);
      },
    );

    testWidgets(
      'the answer is the same whether or not the email has an account',
      (tester) async {
        await login(tester);
        await tester.tap(find.text('¿Olvidaste tu contraseña?'));
        await tester.pump();
        await tester.enterText(find.byType(TextFormField), 'nadie@example.com');
        await tester.tap(find.text('Enviar enlace'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Si ese correo tiene una cuenta'),
          findsOneWidget,
        );
        expect(find.textContaining('spam'), findsOneWidget);
      },
    );

    testWidgets('a network failure gives a generic, retryable message', (
      tester,
    ) async {
      auth.failReset = true;
      await login(tester);
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField), 'ana@example.com');
      await tester.tap(find.text('Enviar enlace'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No pudimos enviar el enlace'),
        findsOneWidget,
      );
      expect(find.textContaining('Private reset error'), findsNothing);
      expect(find.text('Si ese correo tiene una cuenta'), findsNothing);
      auth.failReset = false;
      await tester.tap(find.text('Enviar enlace'));
      await tester.pumpAndSettle();
      expect(auth.resets, hasLength(2));
      expect(find.textContaining('No pudimos enviar el enlace'), findsNothing);
    });

    testWidgets('going back restores the sign-in form and clears the notices', (
      tester,
    ) async {
      await login(tester);
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField), 'ana@example.com');
      await tester.tap(find.text('Enviar enlace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a iniciar sesión'));
      await tester.pump();
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Ingresar'), findsOneWidget);
      expect(find.textContaining('Si ese correo'), findsNothing);
    });

    testWidgets('no screen of the login mentions the web', (tester) async {
      await login(tester);
      void expectNoWeb() {
        expect(find.textContaining('web'), findsNothing);
        expect(find.textContaining('Web'), findsNothing);
      }

      expectNoWeb();
      await tester.tap(find.text('Crear cuenta'));
      await tester.pump();
      expectNoWeb();
      await tester.tap(find.text('Ya tengo cuenta · Iniciar sesión'));
      await tester.pump();
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pump();
      expectNoWeb();
    });

    testWidgets('registering does not offer the reset', (tester) async {
      await login(tester);
      await tester.tap(find.text('Crear cuenta'));
      await tester.pump();
      expect(find.text('¿Olvidaste tu contraseña?'), findsNothing);
    });
  });

  group('choosing the new password', () {
    var done = 0;
    setUp(() => done = 0);

    Future<void> screen(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: NewPasswordScreen(auth: auth, onDone: () => done++),
        ),
      );
    }

    testWidgets('both fields are validated before anything is sent', (
      tester,
    ) async {
      await screen(tester);
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pump();
      expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'corta');
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pump();
      expect(find.text('Usa al menos 8 caracteres.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'clave-larga-1');
      await tester.enterText(find.byType(TextFormField).at(1), 'clave-larga-2');
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pump();
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(auth.passwords, isEmpty);
      expect(done, 0);
    });

    testWidgets('a valid pair is saved once and the flow continues', (
      tester,
    ) async {
      await screen(tester);
      await tester.enterText(find.byType(TextFormField).at(0), 'clave-larga-1');
      await tester.enterText(find.byType(TextFormField).at(1), 'clave-larga-1');
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pumpAndSettle();
      expect(auth.passwords, ['clave-larga-1']);
      expect(done, 1);
    });

    testWidgets(
      'a failure is generic, keeps the screen and allows another try',
      (tester) async {
        auth.failPassword = true;
        await screen(tester);
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'clave-larga-1',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'clave-larga-1',
        );
        await tester.tap(find.text('Guardar contraseña'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('No pudimos guardar la contraseña'),
          findsOneWidget,
        );
        expect(find.textContaining('Private password error'), findsNothing);
        expect(done, 0);
        auth.failPassword = false;
        await tester.tap(find.text('Guardar contraseña'));
        await tester.pumpAndSettle();
        expect(done, 1);
      },
    );

    testWidgets('"Ahora no" continues without changing the password', (
      tester,
    ) async {
      await screen(tester);
      await tester.tap(find.text('Ahora no'));
      expect(done, 1);
      expect(auth.passwords, isEmpty);
    });

    testWidgets('the password can be revealed to check it', (tester) async {
      await screen(tester);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .obscureText,
        isTrue,
      );
      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .obscureText,
        isFalse,
      );
    });
  });

  group('opening the link from the email', () {
    late SessionController session;
    late ThemeController theme;

    Future<void> app(WidgetTester tester) async {
      auth = FakeAuth('user');
      session = SessionController(auth);
      theme = ThemeController(persist: false);
      await tester.pumpWidget(
        MoneyManagerApp(
          session: session,
          repository: FakeFinance(),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
    }

    tearDown(() {
      session.dispose();
      theme.dispose();
    });

    testWidgets('a recovery link asks for the new password before the app', (
      tester,
    ) async {
      await app(tester);
      expect(find.text('Tienes en total'), findsOneWidget);
      auth.recoveryEvents.add(null);
      await tester.pumpAndSettle();
      expect(session.recovering, isTrue);
      expect(find.text('Crea una contraseña nueva'), findsOneWidget);
      expect(find.text('Tienes en total'), findsNothing);
      await tester.enterText(find.byType(TextFormField).at(0), 'clave-larga-1');
      await tester.enterText(find.byType(TextFormField).at(1), 'clave-larga-1');
      await tester.tap(find.text('Guardar contraseña'));
      await tester.pumpAndSettle();
      expect(auth.passwords, ['clave-larga-1']);
      expect(session.recovering, isFalse);
      expect(find.text('Tienes en total'), findsOneWidget);
    });

    testWidgets('skipping goes back to the app, still signed in', (
      tester,
    ) async {
      await app(tester);
      auth.recoveryEvents.add(null);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
      expect(auth.passwords, isEmpty);
    });

    testWidgets('signing out cancels a pending recovery', (tester) async {
      await app(tester);
      auth.recoveryEvents.add(null);
      await tester.pumpAndSettle();
      expect(session.recovering, isTrue);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(session.recovering, isFalse);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      await auth.signIn('a@example.com', 'secret-password');
      await tester.pumpAndSettle();
      expect(find.text('Crea una contraseña nueva'), findsNothing);
    });
  });
}
