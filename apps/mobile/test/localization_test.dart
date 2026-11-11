import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/app.dart';
import 'package:money_manager/core/brand/pisto_logo.dart';
import 'package:money_manager/core/auth/session_controller.dart';
import 'package:money_manager/core/theme/theme_controller.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'widget_test.dart' show FakeAuth, FakeFinance;

class SingleWorkspaceFinance extends FakeFinance {
  @override
  Future<List<Workspace>> workspaces() async => const [
    Workspace(id: 'one', name: 'Personal', currency: 'HNL', role: 'owner'),
  ];
}

void main() {
  late FakeAuth auth;
  late SessionController session;
  late ThemeController theme;

  Future<void> render(WidgetTester tester, FakeFinance finance) async {
    auth = FakeAuth('user');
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

  testWidgets('system widgets use Spanish whatever the device language is', (
    tester,
  ) async {
    await render(tester, FakeFinance());
    final context = tester.element(find.byType(Scaffold).first);
    final texts = MaterialLocalizations.of(context);
    expect(texts.okButtonLabel.toLowerCase(), 'aceptar');
    expect(texts.cancelButtonLabel.toLowerCase(), 'cancelar');
    expect(texts.datePickerHelpText, 'Seleccionar fecha');
    expect(texts.backButtonTooltip, isNot('Back'));
  });

  testWidgets('the app is called Pisto', (tester) async {
    await render(tester, FakeFinance());
    // El nombre se ve como el logotipo, no como texto; la app se titula Pisto.
    expect(find.byType(PistoLogo), findsOneWidget);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, 'Pisto');
    expect(find.text('Money Manager'), findsNothing);
  });

  testWidgets(
    'the profile provides workspace access with one or several spaces',
    (tester) async {
      await render(tester, FakeFinance());
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar espacio'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
      theme.dispose();
      await auth.events.close();
      await render(tester, SingleWorkspaceFinance());
      await tester.tap(find.byTooltip('Mi cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar espacio'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsOneWidget);
    },
  );
}
