import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/more_previews.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Account _account(String id, int balance, {String currency = 'HNL'}) =>
    Account.fromJson({
      'id': id,
      'name': id,
      'currency': currency,
      'kind': 'cash',
      'balance_minor': '$balance',
      'include_in_total': true,
      'archived_at': null,
    });

void main() {
  Future<List<String>> render(WidgetTester tester) async {
    final taps = <String>[];
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(Brightness.light),
        home: Scaffold(
          body: MoreScreen(
            profile: MoreProfile(
              name: 'Marvin',
              detail: 'Personal',
              initial: 'M',
              onTap: () => taps.add('perfil'),
            ),
            entries: [
              MoreEntry(
                group: 'Tu dinero',
                icon: LucideIcons.wallet,
                title: 'Cuentas',
                subtitle: 'Saldos, tipos y archivado',
                preview: AccountsPreview(
                  load: () async => [
                    _account('a', 250000),
                    _account('b', 100000),
                    _account('c', 120000, currency: 'USD'),
                  ],
                  currency: 'HNL',
                ),
                onTap: () => taps.add('cuentas'),
              ),
              MoreEntry(
                group: 'Tu dinero',
                icon: LucideIcons.tag,
                title: 'Categorías',
                subtitle: 'Ingresos y gastos',
                onTap: () => taps.add('categorías'),
              ),
              MoreEntry(
                group: 'La app',
                icon: LucideIcons.settings,
                title: 'Configuración',
                subtitle: 'Perfil y espacio',
                onTap: () => taps.add('configuración'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return taps;
  }

  testWidgets('the profile card opens the profile', (tester) async {
    final taps = await render(tester);
    expect(find.text('Marvin'), findsOneWidget);
    await tester.tap(find.text('Marvin'));
    await tester.pumpAndSettle();
    expect(taps, ['perfil']);
  });

  testWidgets('an entry with a preview is a tile with a live total', (
    tester,
  ) async {
    final taps = await render(tester);
    // Solo suma la moneda principal: los dólares no se mezclan con lempiras.
    expect(find.text('L 3,500.00'), findsOneWidget);
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    expect(taps, ['cuentas']);
    // Las entradas sin vista previa siguen siendo filas.
    expect(find.byType(ListTile), findsNWidgets(2));
  });
}
