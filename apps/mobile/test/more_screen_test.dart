import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  final entries = [
    for (final (icon, title, subtitle) in [
      (LucideIcons.wallet, 'Cuentas', 'Saldos, tipos y archivado'),
      (LucideIcons.tag, 'Categorías', 'Ingresos y gastos'),
      (LucideIcons.settings, 'Configuración', 'Perfil y espacio'),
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

  testWidgets('Más is titled and lists its modules flat', (tester) async {
    await render(tester);
    expect(find.text('Más'), findsOneWidget);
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

  group('grouped', () {
    MoreEntry entry(String title, String? group) => MoreEntry(
      group: group,
      icon: LucideIcons.circle,
      title: title,
      subtitle: 'Detalle de $title',
      onTap: () {},
    );

    Future<void> renderGroups(
      WidgetTester tester,
      List<MoreEntry> items,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          home: Scaffold(body: MoreScreen(entries: items)),
        ),
      );
    }

    final items = [
      entry('Cuentas', 'Tu dinero'),
      entry('Categorías', 'Tu dinero'),
      entry('Espacios', 'Espacios y respaldos'),
      entry('Exportar', 'Espacios y respaldos'),
      entry('Importar', 'Espacios y respaldos'),
      entry('Configuración', 'La app'),
    ];

    testWidgets('each group has its title once, above its rows, in order', (
      tester,
    ) async {
      await renderGroups(tester, items);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      for (final group in ['Tu dinero', 'Espacios y respaldos', 'La app']) {
        expect(find.text(group), findsOneWidget);
      }
      final order = [
        'Más',
        'Tu dinero',
        'Cuentas',
        'Categorías',
        'Espacios y respaldos',
        'Espacios',
        'Exportar',
        'Importar',
        'La app',
        'Configuración',
      ];
      expect([
        for (final text in order) top(text),
      ], [for (final text in order) top(text)]..sort());
    });

    testWidgets(
      'a thin line separates rows of a group, not one group from the next',
      (tester) async {
        await renderGroups(tester, items);
        // Tu dinero: 1 · Espacios y respaldos: 2 · La app: 0.
        expect(find.byType(Divider), findsNWidgets(3));
        // Entre el último de un grupo y el título del siguiente hay aire, no línea.
        double top(String text) => tester.getTopLeft(find.text(text)).dy;
        expect(
          top('Espacios y respaldos') - top('Categorías'),
          greaterThan(40),
        );
      },
    );

    testWidgets(
      'group titles are headers for screen readers, in sentence case',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await renderGroups(tester, items);
        for (final group in ['Tu dinero', 'Espacios y respaldos', 'La app']) {
          expect(
            tester.getSemantics(find.text(group)),
            matchesSemantics(label: group, isHeader: true),
          );
          // Ni etiquetas en mayúsculas: la frase se pinta tal cual está escrita.
          expect(tester.widget<Text>(find.text(group)).data, group);
        }
        semantics.dispose();
      },
    );

    testWidgets('only consecutive entries are grouped; the caller orders them', (
      tester,
    ) async {
      // La lista se pinta en el orden dado: una entrada de otro grupo en medio
      // parte el grupo en dos (y cada parte lleva su título).
      await renderGroups(tester, [
        entry('Cuentas', 'Tu dinero'),
        entry('Configuración', 'La app'),
        entry('Categorías', 'Tu dinero'),
      ]);
      expect(find.text('Tu dinero'), findsNWidgets(2));
    });

    testWidgets('a mix with ungrouped rows still lists everything', (
      tester,
    ) async {
      await renderGroups(tester, [
        entry('Suelta', null),
        entry('Cuentas', 'Tu dinero'),
      ]);
      expect(find.text('Suelta'), findsOneWidget);
      expect(find.text('Tu dinero'), findsOneWidget);
    });
  });

  testWidgets('tapping a row runs its action', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MoreScreen(
            entries: [
              MoreEntry(
                icon: LucideIcons.info,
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
