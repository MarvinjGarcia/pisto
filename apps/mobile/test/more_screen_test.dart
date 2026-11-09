import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';

void main() {
  final entries = [
    for (final (icon, title, subtitle) in [
      (Icons.wallet_outlined, 'Cuentas', 'Saldos, tipos y archivado'),
      (Icons.sell_outlined, 'Categorías', 'Ingresos y gastos'),
      (Icons.settings_outlined, 'Configuración', 'Perfil y espacio'),
    ])
      MoreEntry(icon: icon, title: title, subtitle: subtitle, onTap: () {}),
  ];

  Future<void> render(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(body: MoreScreen(entries: entries)),
      ),
    );
  }

  testWidgets('Más is a flat list with no big title', (tester) async {
    await render(tester);
    // La barra de abajo ya dice dónde estás, como en las demás pestañas.
    expect(find.text('Más'), findsNothing);
    for (final entry in entries) {
      expect(find.text(entry.title), findsOneWidget);
      expect(find.text(entry.subtitle), findsOneWidget);
    }
  });

  testWidgets('the rows are told apart by a thin line, not by cards', (
    tester,
  ) async {
    await render(tester);
    // Una línea entre cada par de filas, ninguna antes de la primera ni después
    // de la última.
    expect(find.byType(Divider), findsNWidgets(entries.length - 1));
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('tapping a row runs its action', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MoreScreen(
            entries: [
              MoreEntry(
                icon: Icons.info_outline,
                title: 'Acerca de',
                subtitle: 'Versión',
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Acerca de'));
    expect(taps, 1);
  });
}
