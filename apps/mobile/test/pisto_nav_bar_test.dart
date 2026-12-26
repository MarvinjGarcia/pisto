import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/tokens.g.dart';
import 'package:money_manager/core/widgets/pisto_nav_bar.dart';
import 'package:money_manager/core/widgets/waking.dart';
import 'package:money_manager/features/accounts/account_style.dart';
import 'package:money_manager/features/categories/category.dart';
import 'package:money_manager/features/categories/category_palette.dart';

const _items = [
  NavItem(label: 'Billetera', glyph: NavGlyph.wallet),
  NavItem(label: 'Movimientos', glyph: NavGlyph.movements),
  NavItem(label: 'Estadísticas', glyph: NavGlyph.statistics),
  NavItem(label: 'Más', glyph: NavGlyph.more),
];
const _names = ['Billetera', 'Movimientos', 'Registrar', 'Estadísticas', 'Más'];

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  late List<Object?> haptics;
  late List<int> selected;
  late int creates, plays, drops, behind;

  // Con la letra de la app: la de las pruebas dibuja cuadrados y no diría nada
  // del aire que les queda a los nombres.
  setUpAll(() async {
    final font = FontLoader('Gabarito');
    for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      font.addFont(rootBundle.load('assets/fonts/Gabarito-$weight.ttf'));
    }
    await font.load();
  });

  setUp(() {
    haptics = [];
    selected = [];
    creates = plays = drops = behind = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Finder inBar(Finder matching) =>
      find.descendant(of: find.byType(PistoNavBar), matching: matching);
  Finder tab(String label) => inBar(find.byTooltip(label));
  Finder name(String text) => inBar(find.text(text));
  final island = find.byKey(navIslandKey);
  Color inkOf(WidgetTester tester, String text) =>
      DefaultTextStyle.of(tester.element(name(text))).style.color!;
  bool filled(WidgetTester tester, String label) => tester
      .widget<NavGlyphIcon>(
        find.descendant(of: tab(label), matching: find.byType(NavGlyphIcon)),
      )
      .selected;

  Future<void> render(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    ThemeData? theme,
    Color? account,
    List<NavItem> items = _items,
    double textScale = 1,
    double gestures = 0,
    bool reduceMotion = false,
    bool canCreate = true,
    bool compact = false,
    bool waiting = false,
    String? note,
    int? pending,
    bool pendingCreate = false,
    bool canPlay = false,
    bool canDrop = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(bottom: gestures);
    addTearDown(tester.view.reset);
    var index = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? pistoTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: Scaffold(
          extendBody: true,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => behind++,
            child: const SizedBox.expand(),
          ),
          bottomNavigationBar: StatefulBuilder(
            builder: (context, setState) => PistoNavBar(
              items: items,
              index: index,
              account: account,
              compact: compact,
              waiting: waiting,
              note: note,
              pending: pending,
              pendingCreate: pendingCreate,
              onPlay: canPlay ? () => plays++ : null,
              onDrop: canDrop ? () => drops++ : null,
              onCreate: canCreate ? () => creates++ : null,
              onSelected: (i) {
                selected.add(i);
                setState(() => index = i);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
  }

  group('five options', () {
    for (final (width, air) in [
      (320.0, 3.0),
      (360.0, 5.0),
      (390.0, 6.5),
      (430.0, 6.5),
    ]) {
      testWidgets('at $width every name breathes and the + is dead centre', (
        tester,
      ) async {
        await render(tester, size: Size(width, 844));
        final bar = tester.getRect(island);
        expect(bar.left, 12);
        expect(bar.right, width - 12);
        final names = [for (final text in _names) tester.getRect(name(text))];
        final plus = tester.getRect(find.byType(NewMovementButton));
        expect(plus.center.dx, closeTo(width / 2, .1));
        expect(names[2].center.dx, closeTo(width / 2, .5));
        for (var i = 0; i < 5; i++) {
          final option = i == 2 ? plus : tester.getRect(tab(_names[i]));
          final room = math.min(
            names[i].left - option.left,
            option.right - names[i].right,
          );
          expect(room, greaterThanOrEqualTo(air), reason: _names[i]);
          // Todos los nombres en la misma línea y a un tamaño que se lee.
          expect(names[i].center.dy, closeTo(names[0].center.dy, .1));
          expect(names[i].height, closeTo(names[0].height, .1));
          expect(names[i].height, greaterThanOrEqualTo(13));
          expect(option.width, greaterThanOrEqualTo(48));
          expect(option.height, navIslandHeight);
        }
      });
    }

    testWidgets('it floats above the edge, and above the gesture bar', (
      tester,
    ) async {
      await render(tester);
      expect(tester.getRect(island).height, navIslandHeight);
      expect(tester.getRect(island).bottom, 844 - 18);
      await render(tester, gestures: 24);
      expect(tester.getRect(island).bottom, 844 - 30);
    });

    testWidgets('on a wide screen it stays compact and centred', (
      tester,
    ) async {
      await render(tester, size: const Size(900, 700));
      final bar = tester.getRect(island);
      expect(bar.width, 460);
      expect(bar.center.dx, 450);
    });

    testWidgets('who can only read gets the four sections, no +', (
      tester,
    ) async {
      await render(tester, canCreate: false);
      expect(find.byType(NewMovementButton), findsNothing);
      expect(tester.getRect(tab('Billetera')).left, 12 + 6);
      expect(tester.getRect(tab('Más')).right, 390 - 12 - 6);
      expect(
        tester.getRect(tab('Movimientos')).right,
        closeTo(tester.getRect(tab('Estadísticas')).left, .1),
      );
    });

    testWidgets('with three sections the + does not leave the centre', (
      tester,
    ) async {
      await render(tester, items: [_items[0], _items[1], _items[3]]);
      expect(
        tester.getCenter(find.byType(NewMovementButton)).dx,
        closeTo(195, .1),
      );
    });

    for (final scale in [1.5, 3.0]) {
      testWidgets('with text at $scale nothing overflows', (tester) async {
        await render(tester, size: const Size(320, 640), textScale: scale);
        for (final text in _names) {
          final option = text == 'Registrar'
              ? find.byType(NewMovementButton)
              : tab(text);
          expect(
            tester.getRect(option).contains(tester.getCenter(name(text))),
            isTrue,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the section on screen', () {
    testWidgets('is filled and wears the account colour; the rest are drawn '
        'in line', (tester) async {
      const blue = Color(0xFF1F3FA0);
      await render(tester, account: blue);
      expect(filled(tester, 'Billetera'), isTrue);
      expect(inkOf(tester, 'Billetera'), blue);
      for (final other in ['Movimientos', 'Estadísticas', 'Más']) {
        expect(filled(tester, other), isFalse, reason: other);
        expect(inkOf(tester, other), isNot(blue), reason: other);
      }
      final places = [for (final text in _names) tester.getCenter(name(text))];
      await tester.tap(tab('Estadísticas'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(filled(tester, 'Estadísticas'), isTrue);
      expect(filled(tester, 'Billetera'), isFalse);
      expect(inkOf(tester, 'Estadísticas'), blue);
      // Nada cambia de sitio al pasar de una a otra.
      for (final (i, text) in _names.indexed) {
        expect(tester.getCenter(name(text)).dx, closeTo(places[i].dx, .1));
      }
    });

    testWidgets('without accounts, or with a grey one, goes in ink', (
      tester,
    ) async {
      final ink = pistoTheme(Brightness.light).colorScheme.onSurface;
      await render(tester);
      expect(inkOf(tester, 'Billetera'), ink);
      await render(tester, account: const Color(0xFF2E3038));
      expect(inkOf(tester, 'Billetera'), ink);
    });

    testWidgets('with reduced animations it changes at once', (tester) async {
      const wine = Color(0xFF8E2F5A);
      await render(tester, reduceMotion: true, account: wine);
      await tester.tap(tab('Más'));
      await tester.pump();
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(inkOf(tester, 'Más'), wine);
    });
  });

  // El color de una cuenta lo elige la persona: cualquiera tiene que leerse, en
  // los tres temas y en los dos modos.
  test('names read on the bar with any account colour, in every theme', () {
    final accounts = {
      for (final style in accountKindStyles.values) style.color,
      for (final color in categoryPalette) categoryColor(color.hex),
      Colors.black,
      Colors.white,
      const Color(0xFFFFE94A),
    };
    for (final tokens in PistoTokens.themes) {
      for (final palette in [tokens.light, tokens.dark]) {
        final bar = Color.alphaBlend(
          palette.line.withValues(alpha: .7),
          palette.bg,
        );
        for (final account in accounts) {
          expect(
            _contrast(navTone(account, bar: bar, ink: palette.text), bar),
            greaterThanOrEqualTo(5),
            reason: '${tokens.id} $account',
          );
        }
      }
    }
  });

  for (final tokens in PistoTokens.themes) {
    for (final brightness in Brightness.values) {
      testWidgets('the quiet names read too: ${tokens.id} ${brightness.name}', (
        tester,
      ) async {
        final palette = brightness == Brightness.light
            ? tokens.light
            : tokens.dark;
        await render(tester, theme: pistoTheme(brightness, palette: palette));
        final bar = Color.alphaBlend(
          palette.line.withValues(alpha: .7),
          palette.bg,
        );
        for (final text in _names) {
          expect(
            _contrast(inkOf(tester, text), bar),
            greaterThanOrEqualTo(5.5),
            reason: text,
          );
        }
      });
    }
  }

  group('touch', () {
    testWidgets('changing section vibrates once; tapping it again does not', (
      tester,
    ) async {
      await render(tester);
      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      await tester.tap(tab('Movimientos'));
      await tester.pumpAndSettle();
      expect(haptics, hasLength(1));
      // El toque sobre la sección que ya se ve sigue llegando (la refresca).
      expect(selected, [1, 1]);
    });

    testWidgets('the whole slot of an option answers, corner included', (
      tester,
    ) async {
      await render(tester);
      await tester.tapAt(
        tester.getRect(tab('Estadísticas')).topRight + const Offset(-3, 3),
      );
      await tester.tapAt(
        tester.getRect(find.byType(NewMovementButton)).bottomLeft +
            const Offset(3, -3),
      );
      await tester.pumpAndSettle();
      expect(selected, [2]);
      expect(creates, 1);
      expect(find.byTooltip('Registrar movimiento'), findsOneWidget);
    });

    testWidgets('a near miss opens nothing behind; above the bar all is free', (
      tester,
    ) async {
      await render(tester);
      final bar = tester.getRect(island);
      await tester.tapAt(Offset(bar.center.dx, bar.bottom + 9));
      await tester.tapAt(Offset(4, bar.center.dy));
      expect(behind, 0);
      await tester.tapAt(Offset(bar.center.dx, bar.top - 3));
      expect(behind, 1);
      expect(selected, isEmpty);
      expect(creates, 0);
    });

    testWidgets('screen readers hear the section, its state and the +', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await render(tester);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Billetera')),
        matchesSemantics(
          label: 'Billetera',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Registrar movimiento')),
        matchesSemantics(
          label: 'Registrar movimiento',
          isButton: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });
  });

  testWidgets('scrolled down it shrinks towards the edge, still centred', (
    tester,
  ) async {
    await render(tester);
    final full = tester.getRect(island);
    await render(tester, compact: true);
    final small = tester.getRect(island);
    expect(small.width, closeTo(full.width * .94, .5));
    expect(small.center.dx, closeTo(full.center.dx, .1));
    expect(small.top, greaterThan(full.top + 6));
    expect(small.bottom, lessThan(844));
    // Encogida se sigue tocando sin apuntar.
    expect(tester.getRect(tab('Más')).width, greaterThanOrEqualTo(48));
  });

  for (final (what, note, width, canDrop) in [
    ('waiting', WakingText.asleep, 390.0, false),
    ('waiting on a narrow phone', WakingText.asleep, 340.0, false),
    ('something asked', 'Al despertar te llevo a Estadísticas', 390.0, true),
    ('a long name', 'Al despertar te llevo a Banco de Occidente', 340.0, true),
  ]) {
    testWidgets('the note floats over the bar: $what', (tester) async {
      await render(
        tester,
        size: Size(width, 844),
        waiting: true,
        note: note,
        canPlay: true,
        canDrop: canDrop,
      );
      final pill = tester.getRect(
        find
            .ancestor(of: find.text(note), matching: find.byType(Material))
            .first,
      );
      final bar = tester.getRect(find.byType(PistoNavBar));
      expect(pill.bottom, lessThanOrEqualTo(tester.getRect(island).top - 6));
      expect(pill.top, greaterThanOrEqualTo(bar.top));
      expect(pill.left, greaterThanOrEqualTo(12));
      expect(pill.right, lessThanOrEqualTo(width - 12));
      expect(pill.height, lessThanOrEqualTo(44));
      // La mascota duerme dentro de la píldora, no encima de lo de atrás.
      final mascot = tester.getRect(inBar(find.byType(PistoMascot)));
      expect(mascot.bottom, lessThanOrEqualTo(pill.bottom));
      expect(mascot.right, lessThan(tester.getRect(find.text(note)).left));

      if (canDrop) {
        expect(find.text('Jugar'), findsNothing);
        await tester.tap(find.byTooltip('Cancelar'));
        expect(drops, 1);
      } else {
        await tester.tap(find.text('Jugar'));
        expect(plays, 1);
      }
      // El «+» sigue recibiendo el toque: lo que se pide queda esperando.
      await tester.tap(find.byTooltip('Registrar movimiento'));
      expect(creates, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('where the card tells it there is no pill', (tester) async {
    await render(tester, waiting: true, canPlay: true);
    expect(find.text('Jugar'), findsNothing);
    expect(inBar(find.byType(PistoMascot)), findsNothing);
    expect(tester.getSize(find.byType(PistoNavBar)).height, lessThan(110));
  });

  testWidgets('what was asked for stays lit and beats until it opens', (
    tester,
  ) async {
    double shown(String label) => tester
        .widget<AnimatedOpacity>(
          find
              .descendant(
                of: tab(label),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        )
        .opacity;
    await render(tester, waiting: true, pending: 1);
    expect(shown('Movimientos'), 1);
    expect(shown('Estadísticas'), lessThan(.5));
    expect(shown('Registrar movimiento'), lessThan(.5));
    expect(tester.hasRunningAnimations, isTrue);

    await render(tester, waiting: true, pendingCreate: true);
    expect(shown('Registrar movimiento'), 1);
    expect(shown('Movimientos'), lessThan(.5));

    // Sin animaciones se queda encendida, quieta.
    await render(tester, waiting: true, pending: 1, reduceMotion: true);
    expect(shown('Movimientos'), 1);
    expect(tester.hasRunningAnimations, isFalse);

    // Al despertar, todo vuelve a su color.
    await render(tester);
    expect(shown('Movimientos'), 1);
    expect(shown('Estadísticas'), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  for (final brightness in Brightness.values) {
    testWidgets('the shadow in ${brightness.name}', (tester) async {
      await render(tester, theme: pistoTheme(brightness));
      // En oscuro no hay: sobre un fondo casi negro solo se vería una mancha.
      expect(
        inBar(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is NavShadowPainter,
          ),
        ),
        brightness == Brightness.light ? findsOneWidget : findsNothing,
      );
    });
  }
}
