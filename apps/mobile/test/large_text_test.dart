import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide fail;
import 'package:money_manager/core/widgets/empty_state.dart';
import 'package:money_manager/features/accounts/account_classifier.dart';
import 'package:money_manager/features/accounts/account_form.dart';
import 'package:money_manager/features/accounts/accounts_screen.dart';
import 'package:money_manager/features/auth/login_screen.dart';
import 'package:money_manager/features/auth/new_password_screen.dart';
import 'package:money_manager/features/categories/categories_screen.dart';
import 'package:money_manager/features/categories/category_form.dart';
import 'package:money_manager/features/categories/category_organizer.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/features/profile/password_sheet.dart';
import 'package:money_manager/features/profile/profile_screen.dart';
import 'package:money_manager/features/settings/appearance_screen.dart';
import 'package:money_manager/features/settings/security_screen.dart';
import 'package:money_manager/core/theme/theme_controller.dart';

import 'catalog_test.dart' show CatalogFake, workspace;
import 'presentation_test.dart' show account, category;
import 'settings_test.dart' show FakeSettings;
import 'widget_test.dart' show FakeAuth;

/// Cada pantalla de 10.6 a 390 px de ancho con la fuente al 200 %. En las
/// pruebas la tipografía (Ahem) ocupa el doble que la real, así que si cabe
/// aquí cabe en el teléfono.
void main() {
  final errors = <FlutterErrorDetails>[];

  /// Falla con el widget que desborda, no solo con «overflowed by N pixels».
  void expectNoOverflow() {
    final report = errors
        .map(
          (e) => e
              .toString()
              .split('\n')
              .where((l) => l.contains('file:///') || l.contains('overflowed'))
              .take(3)
              .join(' | '),
        )
        .join('\n');
    expect(errors, isEmpty, reason: report);
  }

  setUp(() {
    errors.clear();
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: screen,
      ),
    );
    await tester.pumpAndSettle();
  }

  late CatalogFake repository;
  setUp(() {
    repository = CatalogFake()
      ..accountRows.addAll([
        account('a', 'Banco Atlántida', balance: 13448700),
        account('b', 'Ahorros en dólares', currency: 'USD', balance: -120000),
        account('c', 'Tarjeta Visa', kind: 'credit', balance: 667400),
      ])
      ..categoryRows.addAll([
        category('x', 'Supermercado y despensa del hogar'),
        category('y', 'Salario', kind: 'income'),
        category('z', 'Transporte', icon: 'car', color: '#2f6fb3'),
      ]);
  });

  testWidgets('accounts list', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: AccountsScreen(repository: repository, workspace: workspace),
      ),
    );
    expectNoOverflow();
    expect(find.text('Banco Atlántida'), findsOneWidget);
  });

  testWidgets('categories list', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: CategoriesScreen(repository: repository, workspace: workspace),
      ),
    );
    expectNoOverflow();
  });

  testWidgets('empty states', (tester) async {
    await pump(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: EmptyState(
            title: 'Crea tu primera cuenta',
            message: 'Una cuenta es donde está tu dinero.',
            actionLabel: 'Crear mi primera cuenta',
            onAction: null,
          ),
        ),
      ),
    );
    expectNoOverflow();
  });

  testWidgets('category organizer', (tester) async {
    await pump(
      tester,
      CategoryOrganizerScreen(workspace: workspace, repository: repository),
    );
    expectNoOverflow();
    expect(find.textContaining('Con propuesta'), findsOneWidget);
  });

  testWidgets('account classifier', (tester) async {
    await pump(
      tester,
      AccountClassifierScreen(workspace: workspace, repository: repository),
    );
    expectNoOverflow();
  });

  testWidgets('category form', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCategoryEditor(
              context,
              workspace: workspace,
              repository: repository,
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expectNoOverflow();
  });

  testWidgets('account form', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAccountEditor(
              context,
              workspace: workspace,
              repository: repository,
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expectNoOverflow();
  });

  testWidgets('profile, appearance and security', (tester) async {
    final theme = ThemeController(persist: false);
    final auth = FakeAuth('user');
    addTearDown(theme.dispose);
    addTearDown(auth.events.close);
    await pump(
      tester,
      Scaffold(
        body: ProfileScreen(
          auth: auth,
          settings: FakeSettings(),
          onSignOut: () {},
        ),
      ),
    );
    expectNoOverflow();
    await tester.tap(find.text('Nombre'));
    await tester.pumpAndSettle();
    expectNoOverflow();
    await pump(tester, Scaffold(body: PasswordSheet(auth: auth)));
    expectNoOverflow();
    await pump(tester, Scaffold(body: AppearanceScreen(theme: theme)));
    expectNoOverflow();
    final privacy = PrivacyController();
    addTearDown(privacy.dispose);
    await pump(
      tester,
      PrivacyScope(
        controller: privacy,
        child: Scaffold(body: SecurityScreen(auth: auth)),
      ),
    );
    expectNoOverflow();
  });

  testWidgets('sign-in, reset and new password', (tester) async {
    final auth = FakeAuth();
    addTearDown(auth.events.close);
    await pump(tester, LoginScreen(auth: auth));
    expectNoOverflow();
    await tester.tap(find.text('¿Olvidaste tu contraseña?'));
    await tester.pumpAndSettle();
    expectNoOverflow();
    await pump(tester, NewPasswordScreen(auth: auth, onDone: () {}));
    expectNoOverflow();
  });
}
