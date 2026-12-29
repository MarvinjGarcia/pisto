import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:money_manager/core/avatar/avatar.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_dot.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';
import 'package:money_manager/features/workspaces/more_screen.dart';
import 'package:money_manager/features/workspaces/more_tiles.dart';
import 'package:money_manager/core/widgets/pressable.dart';

Account _account(String id, String color, {bool archived = false}) => Account(
  id: id,
  name: id,
  currency: 'HNL',
  balance: BigInt.from(250000),
  included: true,
  archived: archived,
  kind: 'bank',
  color: color,
);

Category _category(int i, {bool archived = false}) => Category(
  id: '$i',
  name: 'Categoría $i',
  kind: i.isEven ? 'expense' : 'income',
  color: const ['#d9622b', '#2e7d4f', '#1f3fa0', '#8e2f5a'][i % 4],
  icon: const ['house', 'shopping-cart', 'pizza', 'fuel'][i % 4],
  archived: archived,
);

final accounts = [
  _account('BAC', '#8b0000'),
  _account('Ahorro', '#14573a'),
  _account('Efectivo', '#3b4742'),
  _account('Vieja', '#6a3fc4', archived: true),
];

/// La letra de la app, para medir como se verá; con [icons], también los iconos.
Future<void> loadFonts({bool icons = false}) async {
  final text = FontLoader('Gabarito');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    text.addFont(rootBundle.load('assets/fonts/Gabarito-$weight.ttf'));
  }
  await text.load();
  if (!icons) return;
  await (FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(
        rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
      ))
      .load();
}

/// Ningún texto se recorta: ni con puntos suspensivos ni partido a media
/// palabra.
void expectWholeTexts(WidgetTester tester, String reason) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final text = paragraph.text.toPlainText();
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '$reason: «$text» se corta',
    );
    // Un correo largo no tiene espacios: baja de línea donde quepa.
    if (text.contains('@')) continue;
    final longest = text
        .split(RegExp(r'\s+'))
        .map((word) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: paragraph.text.style),
            textDirection: TextDirection.ltr,
            textScaler: paragraph.textScaler,
          )..layout();
          return painter.width;
        })
        .reduce((a, b) => a > b ? a : b);
    expect(
      longest,
      lessThanOrEqualTo(paragraph.size.width + .5),
      reason: '$reason: «$text» se parte a media palabra',
    );
  }
}

void main() {
  final taps = <String>[];
  setUp(taps.clear);

  MoreScreen screen({
    Future<List<Account>> Function()? loadAccounts,
    Future<List<Category>> Function()? loadCategories,
    int? notices = 0,
    Listenable? refresh,
  }) => MoreScreen(
    refresh: refresh,
    profile: MoreProfile(
      name: 'Mario López',
      detail: 'mario@ejemplo.com',
      initial: 'M',
      onTap: () => taps.add('perfil'),
    ),
    notices: notices == null
        ? null
        : MoreNotices(
            count: () async => notices,
            onTap: () => taps.add('avisos'),
          ),
    accounts: loadAccounts ?? () async => accounts,
    categories:
        loadCategories ??
        () async => [
          for (var i = 0; i < 20; i++) _category(i),
          _category(99, archived: true),
        ],
    onAccounts: () => taps.add('cuentas'),
    onCategories: () => taps.add('categorías'),
    options: [
      for (final (icon, title, status) in [
        (LucideIcons.palette, 'Apariencia', 'Papel · Navidad'),
        (LucideIcons.fingerprint, 'Seguridad', 'Bloqueo activado'),
        (LucideIcons.archive, 'Respaldos', 'Hace 12 días'),
        (LucideIcons.puzzle, 'Juegos', 'Racha de 4 días'),
        (LucideIcons.info, 'Acerca de Pisto', '1.0.0'),
      ])
        MoreOption(
          icon: icon,
          title: title,
          status: (_) => status,
          onTap: () => taps.add(title),
        ),
    ],
  );

  Future<void> render(
    WidgetTester tester,
    MoreScreen more, {
    Size size = const Size(390, 844),
    double scale = 1,
    Brightness brightness = Brightness.light,
    GlobalKey? capture,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: pistoTheme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RepaintBoundary(
          key: capture,
          child: Scaffold(body: more),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('only Cuentas and Categorías are tiles; the rest is one list', (
    tester,
  ) async {
    await render(tester, screen());
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Cuentas'), top('Categorías'));
    // Una debajo de otra, en este orden y a la misma distancia del borde.
    final rows = [
      'Avisos del banco',
      'Apariencia',
      'Seguridad',
      'Respaldos',
      'Juegos',
      'Acerca de Pisto',
    ];
    for (var i = 0; i < rows.length; i++) {
      final above = i == 0 ? 'Cuentas' : rows[i - 1];
      expect(top(rows[i]), greaterThan(top(above)), reason: rows[i]);
      expect(
        tester.getTopLeft(find.text(rows[i])).dx,
        tester.getTopLeft(find.text(rows[0])).dx,
      );
    }
    // Una línea fina entre filas, no una caja por opción.
    expect(find.byType(Divider), findsNWidgets(rows.length - 1));
    // Cómo está cada cosa, a la derecha de su nombre.
    for (final (name, status) in [
      ('Apariencia', 'Papel · Navidad'),
      ('Seguridad', 'Bloqueo activado'),
      ('Respaldos', 'Hace 12 días'),
      ('Juegos', 'Racha de 4 días'),
      ('Acerca de Pisto', '1.0.0'),
    ]) {
      final row = tester.getRect(find.text(name));
      final value = tester.getRect(find.text(status));
      expect(value.center.dy, closeTo(row.center.dy, 2), reason: name);
      expect(value.left, greaterThan(row.right), reason: name);
    }
    // La sesión se cierra en el perfil.
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('everything opens its own destination', (tester) async {
    await render(tester, screen());
    for (final (text, destination) in [
      ('Mario López', 'perfil'),
      ('Cuentas', 'cuentas'),
      ('Categorías', 'categorías'),
      ('Avisos del banco', 'avisos'),
      ('Apariencia', 'Apariencia'),
      ('Seguridad', 'Seguridad'),
      ('Respaldos', 'Respaldos'),
      ('Juegos', 'Juegos'),
      ('Acerca de Pisto', 'Acerca de Pisto'),
    ]) {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      expect(taps.last, destination, reason: text);
    }
    expect(taps, hasLength(9));
  });

  testWidgets('the tiles draw the real cards and icons, with honest counts', (
    tester,
  ) async {
    await render(tester, screen());
    // Tres activas; la archivada ni se cuenta ni se dibuja. Son cuentas, no
    // tarjetas: el efectivo también.
    expect(find.text('3 cuentas'), findsOneWidget);
    expect(find.textContaining('tarjeta'), findsNothing);
    LinearGradient card(String id) =>
        (tester
                        .widget<DecoratedBox>(
                          find.descendant(
                            of: find.byKey(ValueKey('more-card-$id')),
                            matching: find.byType(DecoratedBox),
                          ),
                        )
                        .decoration
                    as BoxDecoration)
                .gradient!
            as LinearGradient;
    expect(card('BAC').colors.first, const Color(0xFF8B0000));
    expect(card('Ahorro').colors.first, const Color(0xFF14573A));
    expect(find.byKey(const ValueKey('more-card-Vieja')), findsNothing);
    // La primera va delante: su borde de arriba queda más abajo.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('more-card-BAC'))).dy,
      greaterThan(
        tester.getTopLeft(find.byKey(const ValueKey('more-card-Ahorro'))).dy,
      ),
    );
    // Siete iconos y cuántas faltan para las 20.
    expect(find.text('20 categorías'), findsOneWidget);
    expect(find.byType(CategoryDot), findsNWidgets(7));
    expect(find.text('+13'), findsOneWidget);
    // Sin importes: no hay nada que ocultar.
    expect(find.textContaining('L '), findsNothing);
  });

  testWidgets('each card says which account it is', (tester) async {
    Finder inCard(String id, Finder what) => find.descendant(
      of: find.byKey(ValueKey('more-card-$id')),
      matching: what,
    );
    Rect card(String id) =>
        tester.getRect(find.byKey(ValueKey('more-card-$id')));
    final wallet = Account(
      id: 'Billetera',
      name: 'Billetera',
      currency: 'HNL',
      balance: BigInt.zero,
      included: true,
      archived: false,
      kind: 'cash',
      color: '#f5e6a8',
    );
    await render(
      tester,
      screen(loadAccounts: () async => [accounts[0], wallet]),
    );
    for (final (id, icon) in [
      ('BAC', LucideIcons.landmark),
      ('Billetera', LucideIcons.banknote),
    ]) {
      expect(inCard(id, find.text(id)), findsOneWidget);
      expect(inCard(id, find.byIcon(icon)), findsOneWidget, reason: id);
    }
    // El nombre de la de detrás se ve entero: la de delante no lo tapa.
    expect(
      tester.getRect(find.text('Billetera')).bottom,
      lessThanOrEqualTo(card('BAC').top),
    );
    // Ni aplastado: la franja da para su letra.
    expect(tester.getSize(find.text('Billetera')).height, greaterThan(12));
    expect(card('Billetera').bottom, lessThan(card('BAC').bottom));
    // Con la tinta que contrasta con cada color.
    Color ink(String id) => tester.widget<Text>(find.text(id)).style!.color!;
    expect(ink('BAC'), Colors.white);
    expect(ink('Billetera'), Colors.black);

    // Con tres, de la última solo asoma el color; con una, va a todo lo alto.
    await tester.pumpWidget(const SizedBox());
    await render(tester, screen());
    expect(inCard('BAC', find.text('BAC')), findsOneWidget);
    expect(
      tester.getRect(find.text('Ahorro')).bottom,
      lessThanOrEqualTo(card('BAC').top),
    );
    expect(tester.getSize(find.text('Ahorro')).height, greaterThan(12));
    expect(find.text('Efectivo'), findsNothing);
    expect(card('Efectivo').top, lessThan(card('Ahorro').top));
    await tester.pumpWidget(const SizedBox());
    await render(
      tester,
      screen(loadAccounts: () async => accounts.take(1).toList()),
    );
    expect(card('BAC').height, 58);
  });

  testWidgets('a long account name is shortened, not squeezed out', (
    tester,
  ) async {
    const long = 'Cooperativa Sagrada Familia de Tegucigalpa';
    await render(
      tester,
      screen(
        loadAccounts: () async => [_account(long, '#0f6e73'), accounts[0]],
      ),
      size: const Size(320, 844),
      scale: 2,
    );
    expect(tester.takeException(), isNull);
    final name = tester.getRect(find.text(long));
    final card = tester.getRect(find.byKey(const ValueKey('more-card-$long')));
    expect(name.right, lessThanOrEqualTo(card.right));
    expect(name.height, lessThan(20), reason: 'una sola línea');
  });

  testWidgets('with few categories every icon shows and nothing is left', (
    tester,
  ) async {
    await render(
      tester,
      screen(
        loadAccounts: () async => accounts.take(1).toList(),
        loadCategories: () async => [for (var i = 0; i < 8; i++) _category(i)],
      ),
    );
    expect(find.text('1 cuenta'), findsOneWidget);
    expect(find.byType(CategoryDot), findsNWidgets(8));
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('empty, loading and failed tiles still open their module', (
    tester,
  ) async {
    await render(
      tester,
      screen(loadAccounts: () async => [], loadCategories: () async => []),
    );
    expect(find.text('Crea la primera'), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: screen(
            loadAccounts: () => Completer<List<Account>>().future,
            loadCategories: () async => throw Exception('sin red'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Saldos y movimientos'), findsOneWidget);
    expect(find.text('Ingresos y gastos'), findsOneWidget);
    await tester.tap(find.text('Cuentas'));
    await tester.tap(find.text('Categorías'));
    expect(taps, ['cuentas', 'categorías']);
  });

  testWidgets('the amber strip shows how many notices wait, only if any', (
    tester,
  ) async {
    await render(tester, screen(notices: 3));
    final strip = find.text('3 avisos del banco por confirmar');
    expect(strip, findsOneWidget);
    // Lo primero, sobre las fichas; y una sola puerta a los avisos.
    expect(
      tester.getTopLeft(strip).dy,
      lessThan(tester.getTopLeft(find.text('Cuentas')).dy),
    );
    expect(find.text('Avisos del banco'), findsNothing);
    await tester.tap(strip);
    expect(taps, ['avisos']);

    await tester.pumpWidget(const SizedBox());
    await render(tester, screen(notices: 1));
    expect(find.text('1 aviso del banco por confirmar'), findsOneWidget);

    // Sin ninguno no hay franja, pero se siguen pudiendo conectar.
    await tester.pumpWidget(const SizedBox());
    await render(tester, screen(notices: 0));
    expect(find.textContaining('avisos del banco por'), findsNothing);
    expect(find.text('Al día'), findsOneWidget);

    // Quien no puede anotar no los ve.
    await tester.pumpWidget(const SizedBox());
    await render(tester, screen(notices: null));
    expect(find.text('Avisos del banco'), findsNothing);
  });

  testWidgets('a refresh keeps what is on screen until the new data arrives', (
    tester,
  ) async {
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    var next = Future.value(accounts);
    await render(tester, screen(refresh: refresh, loadAccounts: () => next));
    final pending = Completer<List<Account>>();
    next = pending.future;
    refresh.value++;
    await tester.pump();
    expect(find.text('3 cuentas'), findsOneWidget);
    pending.complete(accounts.take(2).toList());
    await tester.pumpAndSettle();
    expect(find.text('2 cuentas'), findsOneWidget);
    // Un fallo al ponerlas al día tampoco las quita.
    next = Future.error(Exception('sin red'))..ignore();
    refresh.value++;
    await tester.pumpAndSettle();
    expect(find.text('2 cuentas'), findsOneWidget);
  });

  testWidgets('the profile row has the avatar, the name and the email', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await render(tester, screen());
    expect(find.text('mario@ejemplo.com'), findsOneWidget);
    expect(tester.getSize(find.byType(PistoAvatar)), const Size(46, 46));
    expect(
      find.bySemanticsLabel('Mi perfil: Mario López, mario@ejemplo.com'),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.text('Cuentas')),
      matchesSemantics(
        // Lo que se ve en las tarjetas también se oye.
        label: 'Cuentas\n3 cuentas: BAC, Ahorro y 1 más',
        isButton: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  group('with the real font', () {
    setUpAll(loadFonts);
    for (final width in [320.0, 360.0, 412.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('nothing is cut at ${width.toInt()} px and ${scale}x', (
          tester,
        ) async {
          await render(
            tester,
            screen(notices: 3),
            size: Size(width, 1600),
            scale: scale,
          );
          expect(tester.takeException(), isNull);
          expectWholeTexts(tester, '$width px, ${scale}x');
        });
      }
    }
  });

  testWidgets('dark mode keeps the strip and the tiles legible', (
    tester,
  ) async {
    await render(tester, screen(notices: 3), brightness: Brightness.dark);
    final ink = tester
        .widget<Text>(find.text('3 avisos del banco por confirmar'))
        .style!
        .color!;
    expect(ink.computeLuminance(), greaterThan(.4));
    expect(tester.takeException(), isNull);
  });

  // `--dart-define=MORE_CAPTURES=<carpeta>` guarda imágenes para mirarlas.
  const captures = String.fromEnvironment('MORE_CAPTURES');
  for (final (name, brightness, size, scale, notices) in [
    ('claro', Brightness.light, const Size(390, 760), 1.0, 3),
    ('oscuro', Brightness.dark, const Size(390, 760), 1.0, 3),
    ('chico', Brightness.light, const Size(320, 760), 1.0, 0),
    ('grande', Brightness.light, const Size(360, 1180), 2.0, 3),
  ]) {
    testWidgets('capture $name', skip: captures.isEmpty, (tester) async {
      await tester.runAsync(() => loadFonts(icons: true));
      final key = GlobalKey();
      await render(
        tester,
        screen(notices: notices),
        size: size,
        scale: scale,
        brightness: brightness,
        capture: key,
      );
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$captures/mas-$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      });
    });
  }

  testWidgets('only the two big cards are where their screen grows from', (
    tester,
  ) async {
    PressOrigin.forget();
    addTearDown(PressOrigin.forget);
    await render(tester, screen());
    for (final (name, tile) in [
      ('Cuentas', find.byType(AccountsTile)),
      ('Categorías', find.byType(CategoriesTile)),
    ]) {
      final card = tester.getRect(
        find.descendant(of: tile, matching: find.byType(Pressable)),
      );
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(PressOrigin.take(), (card, 20.0), reason: name);
    }
    // Una fila de la lista no: su pantalla entra de lado.
    await tester.tap(find.text('Apariencia'));
    await tester.pumpAndSettle();
    expect(PressOrigin.take(), isNull);
    await tester.tap(find.text('Mario López'));
    await tester.pumpAndSettle();
    expect(PressOrigin.take(), isNull);
  });

  testWidgets('a tile sinks a little while pressed', (tester) async {
    await render(tester, screen());
    // Lo que se ve: el rótulo de la tarjeta se achica con ella.
    double shown() => tester.getRect(find.text('Cuentas')).width;
    final rest = shown();
    final gesture = await tester.press(find.text('Cuentas'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(), closeTo(rest * .94, .01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(shown(), rest);
  });
}
