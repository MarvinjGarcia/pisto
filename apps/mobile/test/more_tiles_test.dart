import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/avatar/avatar.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/more_previews.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Account _account(
  String id,
  int balance, {
  String currency = 'HNL',
  bool archived = false,
}) => Account.fromJson({
  'id': id,
  'name': id,
  'currency': currency,
  'kind': 'cash',
  'balance_minor': '$balance',
  'include_in_total': true,
  'archived_at': archived ? '2026-01-01T00:00:00Z' : null,
});

Category _category(String id, String? icon) => Category.fromJson({
  'id': id,
  'name': id,
  'kind': 'expense',
  'color': '#d9622b',
  'icon': icon,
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
                    _account('d', 5000, archived: true),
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

  testWidgets('the profile card has the avatar and a Perfil button', (
    tester,
  ) async {
    final taps = await render(tester);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);
    // Sin elegir otro: la inicial en un círculo de tinta.
    final avatar = find.byType(PistoAvatar);
    expect(avatar, findsOneWidget);
    final circle = tester.widget<AnimatedContainer>(
      find.descendant(of: avatar, matching: find.byType(AnimatedContainer)),
    );
    expect((circle.decoration! as BoxDecoration).color, avatarColors.first);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(taps, ['perfil']);
  });

  testWidgets('a preview replaces the detail with a live count', (
    tester,
  ) async {
    final taps = await render(tester);
    // Tres tarjetas activas; la archivada no cuenta. Sin saldos a la vista.
    expect(find.text('3 tarjetas'), findsOneWidget);
    expect(find.text('Saldos y tarjetas'), findsNothing);
    expect(find.textContaining('L '), findsNothing);
    await tester.tap(find.text('Cuentas'));
    await tester.pumpAndSettle();
    expect(taps, ['cuentas']);
    // Las entradas sin vista previa también son fichas: ninguna fila.
    expect(find.byType(ListTile), findsNothing);
    expect(find.text('Apariencia'), findsOneWidget);
  });

  testWidgets('categories count says «con ícono» when all have one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(List<Category> categories) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(
            body: MoreScreen(
              entries: [
                MoreEntry(
                  icon: LucideIcons.tag,
                  title: 'Categorías',
                  subtitle: 'Ingresos y gastos',
                  preview: CategoriesPreview(
                    key: UniqueKey(),
                    load: () async => categories,
                  ),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show([_category('a', 'cart'), _category('b', 'home')]);
    expect(find.text('2 con ícono'), findsOneWidget);
    await show([_category('a', 'cart'), _category('b', null)]);
    expect(find.text('2 categorías'), findsOneWidget);
  });

  testWidgets('while loading, a preview shows the usual detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MoreScreen(
            entries: [
              MoreEntry(
                icon: LucideIcons.wallet,
                title: 'Cuentas',
                subtitle: 'Saldos, tipos y archivado',
                preview: AccountsPreview(
                  load: () => Completer<List<Account>>().future,
                  currency: 'HNL',
                ),
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Saldos y tarjetas'), findsOneWidget);
  });
}
