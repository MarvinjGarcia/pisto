import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/categories/category.dart';

class FakeAuth implements AuthGateway {
  FakeAuth([this.userId]);
  @override
  String? userId;
  @override
  String? get email => userId == null ? null : 'test@example.invalid';
  final events = StreamController<String?>.broadcast();
  int signIns = 0;
  @override
  Future<bool> signUp(String email, String password) async => false;
  bool fail = false;
  @override
  Stream<String?> get changes => events.stream;
  @override
  Future<String> accessToken() async => 'synthetic-token';
  @override
  Future<void> signIn(String email, String password) async {
    signIns++;
    if (fail) throw Exception('Private server error');
    userId = 'user';
    events.add(userId);
  }

  @override
  Future<void> signOut() async {
    userId = null;
    events.add(null);
  }

  /// Veces que se cerró la sesión en los demás teléfonos.
  int othersClosed = 0;
  bool failOthers = false;
  @override
  Future<void> signOutOthers() async {
    if (failOthers) throw Exception('Private sign-out error');
    othersClosed++;
  }

  /// Correos a los que se pidió un enlace de restablecimiento.
  final resets = <String>[];
  bool failReset = false;
  @override
  Future<void> sendPasswordReset(String email) async {
    resets.add(email);
    if (failReset) throw Exception('Private reset error');
  }

  final recoveryEvents = StreamController<void>.broadcast();
  @override
  Stream<void> get recoveries => recoveryEvents.stream;
  final passwords = <String>[];
  bool failPassword = false;
  @override
  Future<void> updatePassword(String password) async {
    if (failPassword) throw Exception('Private password error');
    passwords.add(password);
  }
}

class FakeFinance implements FinanceRepository {
  @override
  Future<Account> saveAccount(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) => throw UnimplementedError();
  @override
  Future<Account> archiveAccount(
    String workspaceId,
    String id,
    bool archived,
  ) => throw UnimplementedError();
  @override
  Future<List<Category>> categories(String workspaceId) async => [];
  @override
  Future<Category> saveCategory(
    String workspaceId,
    Map<String, Object?> data, {
    String? id,
  }) => throw UnimplementedError();
  @override
  Future<Category> archiveCategory(
    String workspaceId,
    String id,
    bool archived,
  ) => throw UnimplementedError();
  final calls = <String>[];
  bool fail = false;
  final pending = <String, Completer<List<Account>>>{};
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'owner'),
    Workspace(id: 'two', name: 'Respaldo', currency: 'USD', role: 'viewer'),
  ];
  @override
  Future<List<Account>> accounts(String id) async {
    calls.add(id);
    if (pending.containsKey(id)) return pending[id]!.future;
    if (fail) throw Exception('API no disponible');
    return [
      Account(
        id: id,
        name: 'Cuenta $id',
        currency: id == 'one' ? 'HNL' : 'USD',
        balance: BigInt.from(id == 'one' ? 2500 : 700),
        included: true,
        archived: false,
      ),
    ];
  }
}

void main() {
  late FakeAuth auth;
  late FakeFinance finance;
  late SessionController session;
  late ThemeController theme;
  Future<void> render(WidgetTester tester, {bool signedIn = false}) async {
    auth = FakeAuth(signedIn ? 'user' : null);
    finance = FakeFinance();
    session = SessionController(auth);
    theme = ThemeController(persist: false);
    await tester.pumpWidget(
      MoneyManagerApp(session: session, repository: finance, theme: theme),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    session.dispose();
    theme.dispose();
    await auth.events.close();
  });
  testWidgets(
    'validates login, toggles password and opens summary after authentication',
    (tester) async {
      await render(tester);
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(auth.signIns, 0);
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.invalid',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
      await tester.tap(find.byTooltip('Mostrar contraseña'));
      await tester.pump();
      expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(find.text('Tienes en total'), findsOneWidget);
      // El saldo total y, debajo, la única cuenta en la billetera.
      expect(find.text('L 25.00'), findsNWidgets(2));
    },
  );
  testWidgets(
    'sanitizes failed authentication without exposing server errors',
    (tester) async {
      await render(tester);
      auth.fail = true;
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'test@example.invalid',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'test-password');
      await tester.tap(find.text('Ingresar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisa tus credenciales'), findsOneWidget);
      expect(find.textContaining('Private server'), findsNothing);
    },
  );
  testWidgets(
    'changes workspace without mixing balances and navigates accounts independently',
    (tester) async {
      await render(tester, signedIn: true);
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar espacio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Respaldo').last);
      await tester.pumpAndSettle();
      // El saldo grande separa el símbolo de la cifra.
      expect(find.text(r'$ 7.00'), findsOneWidget);
      expect(find.text('L 25.00'), findsNothing);
      expect(find.textContaining('Solo lectura'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(PistoNavBar),
          matching: find.byTooltip('Más'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cuentas'));
      await tester.pumpAndSettle();
      expect(find.text('Cuenta two'), findsOneWidget);
      expect(finance.calls.last, 'two');
    },
  );
  testWidgets(
    'late response from the previous workspace cannot replace current data',
    (tester) async {
      await render(tester, signedIn: true);
      final pending = Completer<List<Account>>();
      finance.pending['one'] = pending;
      // Tocar Inicio lo actualiza en segundo plano y deja su consulta pendiente.
      await tester.tap(
        find.descendant(
          of: find.byType(PistoNavBar),
          matching: find.byTooltip('Billetera'),
        ),
      );
      await tester.pump();
      await tester.pump();
      // Con una consulta pendiente `pumpAndSettle` no termina: se avanza a mano.
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Cambiar espacio'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Respaldo').last);
      await tester.pumpAndSettle();
      pending.complete([]);
      await tester.pumpAndSettle();
      expect(find.text(r'$ 7.00'), findsOneWidget);
      expect(find.text('L 25.00'), findsNothing);
    },
  );
  testWidgets(
    'theme changes rebuild consistently and logout removes financial views',
    (tester) async {
      await render(tester, signedIn: true);
      await theme.setMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('L 25.00'), findsNothing);
    },
  );
  testWidgets('session expiration also removes open financial dialogs', (
    tester,
  ) async {
    await render(tester, signedIn: true);
    await tester.tap(
      find.descendant(
        of: find.byType(PistoNavBar),
        matching: find.byTooltip('Más'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nueva cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuánto hay hoy?'), findsOneWidget);
    // Aunque haya algo escrito: con la sesión caducada no se pregunta.
    await tester.enterText(find.byType(TextFormField).first, 'BAC');
    await tester.pumpAndSettle();
    auth.userId = null;
    auth.events.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('¿Cuánto hay hoy?'), findsNothing);
    expect(find.text('BAC'), findsNothing);
  });
}
