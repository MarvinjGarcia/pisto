import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  Future<void> render(
    WidgetTester tester,
    List<MoreEntry> entries, {
    VoidCallback? onSignOut,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: pistoTheme(brightness),
        home: Scaffold(
          body: MoreScreen(entries: entries, onSignOut: onSignOut),
        ),
      ),
    );
  }

  /// Las entradas tal como las pasa hoy el shell: sin ficha explícita, con los
  /// iconos y textos de la lista de antes.
  List<MoreEntry> legacy(List<String> taps) => [
    for (final (icon, title, subtitle) in [
      (LucideIcons.wallet, 'Cuentas', 'Saldos, tipos y archivado'),
      (LucideIcons.tag, 'Categorías', 'Ingresos y gastos, colores e iconos'),
      (LucideIcons.layers, 'Espacios', 'Crear, editar y cambiar de espacio'),
      (LucideIcons.upload, 'Exportar respaldo', 'Guardar un archivo'),
      (LucideIcons.download, 'Importar respaldo', 'Restaurar un archivo'),
      (LucideIcons.settings, 'Configuración', 'Perfil, apariencia…'),
      (LucideIcons.piggyBank, 'Junta pisto', 'El minijuego de la espera'),
      (LucideIcons.info, 'Acerca de Pisto', 'Versión, lema y tus datos'),
    ])
      MoreEntry(
        group: 'Un grupo',
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => taps.add(title),
      ),
  ];

  testWidgets('Más is titled and shows the board tiles, two by two', (
    tester,
  ) async {
    await render(tester, legacy([]));
    expect(find.text('Más'), findsOneWidget);
    const board = [
      'Cuentas',
      'Categorías',
      'Espacios',
      'Respaldos',
      'Apariencia',
      'Junta pisto',
      'Acerca de',
    ];
    for (final title in board) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    // Detalles cortos del tablero, una línea cada uno.
    expect(find.text('Exportar o importar'), findsOneWidget);
    expect(find.text('El juego de la espera'), findsOneWidget);
    // Los nombres de grupo ya no se dibujan.
    expect(find.text('Un grupo'), findsNothing);
    // Dos columnas: Cuentas y Categorías comparten fila; Espacios baja.
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(top('Cuentas'), top('Categorías'));
    expect(left('Cuentas'), left('Espacios'));
    expect(left('Categorías'), greaterThan(left('Cuentas') + 100));
    expect(top('Espacios'), greaterThan(top('Cuentas')));
    expect(find.byType(Divider), findsNothing);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('each tile opens its destination', (tester) async {
    final taps = <String>[];
    await render(tester, legacy(taps));
    for (final (tile, destination) in [
      ('Cuentas', 'Cuentas'),
      ('Categorías', 'Categorías'),
      ('Espacios', 'Espacios'),
      ('Apariencia', 'Configuración'),
      ('Junta pisto', 'Junta pisto'),
      ('Acerca de', 'Acerca de Pisto'),
    ]) {
      await tester.ensureVisible(find.text(tile));
      await tester.tap(find.text(tile));
      await tester.pumpAndSettle();
      expect(taps.last, destination, reason: tile);
    }
  });

  testWidgets('Respaldos offers export and import in a sheet', (tester) async {
    final taps = <String>[];
    await render(tester, legacy(taps));
    await tester.tap(find.text('Respaldos'));
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Exportar respaldo'), findsOneWidget);
    expect(find.text('Importar respaldo'), findsOneWidget);
    await tester.tap(find.text('Importar respaldo'));
    await tester.pumpAndSettle();
    // La hoja se cierra antes de abrir el destino.
    expect(find.byType(BottomSheet), findsNothing);
    expect(taps, ['Importar respaldo']);

    await tester.tap(find.text('Respaldos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar respaldo'));
    await tester.pumpAndSettle();
    expect(taps, ['Importar respaldo', 'Exportar respaldo']);
  });

  testWidgets('with a single backup action the tile opens it directly', (
    tester,
  ) async {
    final taps = <String>[];
    await render(
      tester,
      legacy(taps).where((e) => e.title != 'Importar respaldo').toList(),
    );
    // El detalle dice cuál es la única acción.
    expect(find.text('Exportar respaldo'), findsOneWidget);
    await tester.tap(find.text('Respaldos'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(taps, ['Exportar respaldo']);
  });

  testWidgets('an explicit tile keeps its own words and joins its kind', (
    tester,
  ) async {
    final taps = <String>[];
    await render(tester, [
      MoreEntry(
        tile: MoreTile.spaces,
        icon: LucideIcons.users,
        title: 'Espacios',
        subtitle: 'Personal',
        onTap: () => taps.add('espacios'),
      ),
      MoreEntry(
        tile: MoreTile.security,
        icon: LucideIcons.fingerprint,
        title: 'Seguridad',
        subtitle: 'Huella activa',
        onTap: () => taps.add('seguridad'),
      ),
      MoreEntry(
        icon: LucideIcons.star,
        title: 'Suelta',
        subtitle: 'Sin ficha conocida',
        onTap: () => taps.add('suelta'),
      ),
    ]);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Huella activa'), findsOneWidget);
    // Una entrada sin ficha conocida también es una ficha, con sus textos.
    expect(find.text('Suelta'), findsOneWidget);
    expect(find.text('Sin ficha conocida'), findsOneWidget);
    await tester.tap(find.text('Seguridad'));
    await tester.tap(find.text('Suelta'));
    expect(taps, ['seguridad', 'suelta']);
  });

  testWidgets('the icon square is tinted with its tile colour', (tester) async {
    await render(tester, legacy([]));
    final square = tester.widget<Container>(
      find
          .ancestor(
            of: find.byIcon(MoreTile.accounts.icon),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((square.decoration! as BoxDecoration).color, MoreTile.accounts.soft);
    expect(
      tester.widget<Icon>(find.byIcon(MoreTile.accounts.icon)).color,
      MoreTile.accounts.strong,
    );
  });

  testWidgets('dark mode keeps the tiles legible', (tester) async {
    await render(tester, legacy([]), brightness: Brightness.dark);
    final icon = tester.widget<Icon>(find.byIcon(MoreTile.accounts.icon));
    // Un trazo más claro que el de papel sobre la superficie oscura.
    expect(
      icon.color!.computeLuminance(),
      greaterThan(MoreTile.accounts.strong.computeLuminance()),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign out sits at the end, in the negative red', (tester) async {
    var signOuts = 0;
    await render(tester, legacy([]), onSignOut: () => signOuts++);
    final button = find.widgetWithText(TextButton, 'Cerrar sesión');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(tester.getTopLeft(find.text('Acerca de')).dy),
    );
    final context = tester.element(button);
    final style = tester.widget<TextButton>(button).style!;
    expect(
      style.foregroundColor!.resolve({}),
      PistoColors.of(context).negative,
    );
    await tester.tap(button);
    expect(signOuts, 1);
  });

  testWidgets('without onSignOut there is no sign-out button', (tester) async {
    await render(tester, legacy([]));
    await tester.scrollUntilVisible(
      find.text('Acerca de'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('tiles are buttons for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await render(tester, legacy([]));
    expect(
      tester.getSemantics(find.text('Cuentas')),
      matchesSemantics(
        label: 'Cuentas\nSaldos y tarjetas',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });
}
