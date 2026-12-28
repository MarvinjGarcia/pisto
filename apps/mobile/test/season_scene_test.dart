import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/boot_curtain.dart';
import 'package:money_manager/core/brand/pisto_loading.dart';
import 'package:money_manager/core/brand/pisto_logo.dart';
import 'package:money_manager/core/brand/season_scene.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/privacy.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/usage_store.dart';
import 'package:money_manager/core/widgets/money_text.dart';
import 'package:money_manager/features/home/home_balance.dart';
import 'package:money_manager/features/home/home_screen.dart';
import 'package:money_manager/features/home/home_season.dart';
import 'package:money_manager/features/home/home_wallet.dart';
import 'package:money_manager/features/inbox/inbox_repository.dart';
import 'package:money_manager/features/inbox/pending_screen.dart';
import 'package:money_manager/features/statistics/statistics_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test.dart' show HomeFinance, account, owner;
import 'movements_test.dart' show record;
import 'pending_inbox_test.dart' show notice;
import 'quick_add_test.dart' show ScriptedMovements;
import 'statistics_test.dart' show FakeStatistics, reportJson;

const _seasons = ['navidad', 'patrio', 'verano'];

/// Un mes con lo que entró y lo que salió a la medida.
class _Month extends FakeStatistics {
  _Month(this.income, this.expense);
  final int income, expense;
  bool down = false;

  @override
  Future<Statistics> statistics(
    String workspace,
    Map<String, String> filters,
  ) async {
    if (down) throw Exception('Unavailable');
    final data = reportJson(filters);
    data['totals'] = [
      {
        'currency': 'HNL',
        'income': '$income',
        'expense': '$expense',
        'net': '${income - expense}',
        'count': 4,
      },
    ];
    return Statistics(data);
  }
}

/// La escena ya pintada, a un píxel por punto.
Future<ByteData> _pixels(SeasonScene scene, Size size) async {
  final recorder = ui.PictureRecorder();
  scene.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  final bytes = await image.toByteData();
  image.dispose();
  picture.dispose();
  return bytes!;
}

void main() {
  const canvas = ValueKey('season-preview');
  late PrivacyController privacy;

  setUpAll(() async {
    // La letra y los iconos de verdad: las medidas de aquí dependen de ellos.
    final manifest = json.decode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    for (final family in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(family['family'] as String);
      for (final font in (family['fonts'] as List).cast<Map>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MascotStore.instance.reset();
    privacy = PrivacyController(MemoryUsageStore());
  });

  final scene = find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is SeasonScene,
  );
  SeasonScene painter(WidgetTester tester) =>
      tester.widget<CustomPaint>(scene).painter! as SeasonScene;

  Future<void> home(
    WidgetTester tester, {
    String? season = 'navidad',
    Brightness brightness = Brightness.light,
    double width = 390,
    double scale = 1,
    int balance = 12393400,
    _Month? month,
    int notices = 0,
    bool dollars = true,
    DateTime? now,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: pistoTheme(brightness, season: season),
          builder: (context, child) => PrivacyScope(
            controller: privacy,
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ),
          home: Scaffold(
            body: HomeScreen(
              workspace: owner,
              finance: HomeFinance([
                account('bank', 'Banco', 'HNL', balance, kind: 'bank'),
                if (dollars) account('usd', 'Dólares', 'USD', 120000),
              ]),
              statistics: month ?? _Month(4000000, 2381300),
              movements: ScriptedMovements([record()]),
              banner: PendingBanner(
                load: () async => [
                  for (var i = 0; i < notices; i++)
                    PendingMovement(notice('$i')),
                ],
                onTap: () {},
              ),
              clock: () => now ?? DateTime(2026, 12, 26),
              onOpenAccounts: () {},
              onOpenMovements: () {},
              onOpenStatistics: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  /// Con `--dart-define=SEASON_CAPTURES=carpeta` guarda lo que se ve.
  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('SEASON_CAPTURES');
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(canvas))
          .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$directory/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  group('the drawing', () {
    test('only the three seasons have one', () {
      for (final season in _seasons) {
        expect(SeasonScene.draws(season), isTrue);
      }
      expect(SeasonScene.draws(null), isFalse);
      expect(SeasonScene.draws('papel'), isFalse);
    });

    test(
      'starts empty and ends drawn, and its lower edge never shows',
      () async {
        const size = SeasonScene.box;
        final width = size.width.toInt(), height = size.height.toInt();
        for (final season in _seasons) {
          for (final dark in [false, true]) {
            Future<bool Function(int, int)> inked(double progress) async {
              final data = await _pixels(
                SeasonScene(season: season, dark: dark, progress: progress),
                size,
              );
              return (x, y) => data.getUint8((y * width + x) * 4 + 3) > 0;
            }

            final reason = '$season, ${dark ? 'oscuro' : 'claro'}';
            final before = await inked(0), after = await inked(1);
            var drawn = 0;
            for (var y = 0; y < height; y++) {
              for (var x = 0; x < width; x++) {
                expect(before(x, y), isFalse, reason: reason);
                if (after(x, y)) drawn++;
              }
            }
            expect(drawn, greaterThan(2500), reason: reason);

            // La tarjeta de delante tapa la última fila entera, también en su
            // esquina redonda: el aviso (a 16, radio 20) y la billetera (a 20,
            // radio 24). El dibujo sobresale 8 a la derecha de ella.
            for (final (gap, radius) in [(16.0, 20.0), (20.0, 24.0)]) {
              final card = RRect.fromLTRBR(
                -180,
                height - 34 + gap,
                width - 8,
                height + 60,
                Radius.circular(radius),
              );
              for (var x = 0; x < width; x++) {
                if (!after(x, height - 1)) continue;
                expect(
                  card.contains(Offset(x + .5, height - .5)),
                  isTrue,
                  reason: '$reason: asoma en x=$x con radio $radius',
                );
              }
            }
            // A la altura de la cifra no pasa de lo que se le reservó.
            for (var y = 0; y < 50; y++) {
              for (var x = 0; x < width - 8 - 116; x++) {
                expect(after(x, y), isFalse, reason: '$reason: ($x, $y)');
              }
            }
          }
        }
      },
    );

    test('with less room it shrinks instead of being cut', () async {
      const size = Size(170, 78);
      final data = await _pixels(
        SeasonScene(season: 'navidad', dark: false),
        size,
      );
      var top = -1;
      for (var y = 0; y < 78 && top < 0; y++) {
        for (var x = 0; x < 170; x++) {
          if (data.getUint8((y * 170 + x) * 4 + 3) > 0) top = y;
        }
      }
      expect(top, inInclusiveRange(1, 8), reason: 'la estrella entra entera');
    });
  });

  // Al encogerse, el pino de la derecha se corría y asomaba bajo la esquina de
  // la tarjeta que tiene debajo.
  test(
    'when it shrinks it still hides behind the corner of the card',
    () async {
      for (final season in _seasons) {
        for (final height in [96, 88, 78, 68]) {
          const width = 170;
          final data = await _pixels(
            SeasonScene(season: season, dark: false),
            Size(width.toDouble(), height.toDouble()),
          );
          for (final (gap, radius) in [(16.0, 20.0), (20.0, 24.0)]) {
            final card = RRect.fromLTRBR(
              -180,
              height - 34 + gap,
              width - 8,
              height + 60,
              Radius.circular(radius),
            );
            for (var x = 0; x < width; x++) {
              final inked =
                  data.getUint8(((height - 1) * width + x) * 4 + 3) > 0;
              if (!inked) continue;
              expect(
                card.contains(Offset(x + .5, height - .5)),
                isTrue,
                reason: '$season a $height: asoma en x=$x con radio $radius',
              );
            }
          }
        }
      }
    },
  );

  group('in Inicio', () {
    testWidgets('it is an ornament: it enters once and stays still', (
      tester,
    ) async {
      for (final season in _seasons) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(season),
            theme: pistoTheme(Brightness.light, season: season),
            home: const Scaffold(body: HomeSeason()),
          ),
        );
        expect(painter(tester).progress, 0);
        await tester.pump(const Duration(milliseconds: 600));
        expect(painter(tester).progress, inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(painter(tester).progress, 1);
        expect(painter(tester).season, season);
        // No se toca ni se lee, y la mascota no vive aquí.
        expect(find.byType(GestureDetector), findsNothing);
        expect(find.byType(PistoMascot), findsNothing);
      }
    });

    testWidgets('it waits for the boot curtain to open', (tester) async {
      BootCurtain.holding.value = true;
      addTearDown(() => BootCurtain.holding.value = false);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light, season: 'navidad'),
          home: const Scaffold(body: HomeSeason()),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(painter(tester).progress, 0);
      BootCurtain.holding.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(painter(tester).progress, greaterThan(0));
      await tester.pumpAndSettle();
      expect(painter(tester).progress, 1);
    });

    testWidgets('with reduced motion it is already there', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light, season: 'patrio'),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: HomeSeason()),
          ),
        ),
      );
      expect(painter(tester).progress, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    for (final brightness in Brightness.values) {
      testWidgets('it rises from behind the next card in ${brightness.name}', (
        tester,
      ) async {
        for (final season in _seasons) {
          for (final notices in [0, 2]) {
            await home(
              tester,
              season: season,
              brightness: brightness,
              notices: notices,
            );
            final next = notices == 0
                ? tester.getRect(find.byType(HomeWallet))
                : tester.getRect(
                    find
                        .ancestor(
                          of: find.text('2 movimientos por confirmar'),
                          matching: find.byType(Material),
                        )
                        .first,
                  );
            final drawn = tester.getRect(scene);
            expect(drawn.bottom, greaterThan(next.top + 10));
            expect(drawn.top, lessThan(next.top - 80));
            await capture(tester, '${brightness.name}-$season-$notices');
          }
        }
      });
    }

    testWidgets('the notice in front of it is opaque', (tester) async {
      await home(tester, notices: 2);
      final card = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('2 movimientos por confirmar'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(card.color!.a, 1);
    });

    testWidgets('out of season there is nothing', (tester) async {
      await home(tester, season: null);
      expect(scene, findsNothing);
      await capture(tester, 'sin-temporada');
    });

    testWidgets('a very long total keeps the place for itself', (tester) async {
      await home(tester, balance: 135793400);
      expect(scene, findsOneWidget);
      // La medida es la de la cifra que se pinta.
      final balance = find.byType(HomeBalance);
      expect(
        tester.widget<HomeBalance>(balance).reach(tester.element(balance)),
        closeTo(
          tester
              .getSize(
                find.descendant(
                  of: find.descendant(
                    of: balance,
                    matching: find.byType(MoneyText),
                  ),
                  matching: find.byType(RichText),
                ),
              )
              .width,
          1,
        ),
      );
      await capture(tester, 'millon');
      await home(tester, balance: 98765432100);
      expect(scene, findsNothing);
      await capture(tester, 'total-largo');
      // Oculto ya no estorba.
      privacy.setHideTotals(true);
      await tester.pumpAndSettle();
      expect(scene, findsOneWidget);
      await capture(tester, 'oculto');
    });

    testWidgets('narrow phones and large text', (tester) async {
      await home(tester, width: 360);
      expect(scene, findsOneWidget);
      await capture(tester, 'angosto-360');
      await home(tester, width: 412, season: 'verano');
      expect(scene, findsOneWidget);
      await capture(tester, 'pixel-412');
      await home(tester, width: 320);
      expect(scene, findsNothing);
      await home(tester, scale: 1.3);
      await capture(tester, 'letra-1.3');
      await home(tester, scale: 2);
      expect(scene, findsNothing);
    });

    testWidgets('without the wallet or with a warning it has no floor', (
      tester,
    ) async {
      final month = _Month(4000000, 2381300)..down = true;
      await home(tester, month: month);
      expect(find.text('No pudimos cargar todas las gráficas.'), findsOne);
      expect(scene, findsNothing);
      month.down = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(scene, findsOneWidget);
    });

    testWidgets('it dims while the mascot peeks on refresh', (tester) async {
      await home(tester);
      double shown() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: scene, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity;
      expect(shown(), 1);
      final drag = await tester.startGesture(const Offset(195, 400));
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(0, 18));
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(shown(), lessThan(1));
      await tester.pump(const Duration(milliseconds: 300));
      await capture(tester, 'recargar');
      await drag.up();
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(shown(), 1);
    });
  });

  group('the month in red', () {
    testWidgets('says by how much, in one line next to the scene', (
      tester,
    ) async {
      await home(
        tester,
        balance: 2819506,
        dollars: false,
        notices: 2,
        month: _Month(1000000, 6696639),
      );
      final pill = find.text('Te pasaste L 56,966.39 en diciembre');
      expect(pill, findsOneWidget);
      expect(find.textContaining('Gastaste'), findsNothing);
      // Un renglón, y sin llegar al pino de delante.
      expect(tester.getSize(pill).height, lessThan(24));
      expect(
        tester.getRect(pill).right,
        lessThan(tester.getRect(scene).left + 102),
      );
      await capture(tester, 'en-rojo');
      await home(
        tester,
        season: 'patrio',
        now: DateTime(2026, 9, 20),
        month: _Month(1000000, 126696639),
      );
      expect(
        find.text('Te pasaste L 1,256,966.39 en septiembre'),
        findsOneWidget,
      );
      await capture(tester, 'en-rojo-largo');
    });

    testWidgets('spending exactly what came in is not going over', (
      tester,
    ) async {
      await home(tester, month: _Month(50000, 50000));
      expect(find.text('Te quedan L 0.00 de diciembre'), findsOneWidget);
    });
  });

  group('the dressed logo of the header', () {
    Future<Rect> logo(WidgetTester tester, String? season) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light, season: season),
          home: const Align(
            alignment: Alignment.topLeft,
            child: PistoLogo(height: 32, seasonal: true, overhang: true),
          ),
        ),
      );
      return tester.getRect(find.byType(PistoLogo));
    }

    testWidgets('keeps the letters at the same size and margin', (
      tester,
    ) async {
      final plain = await logo(tester, null);
      expect(plain.height, 32);
      for (final season in _seasons) {
        expect(await logo(tester, season), plain, reason: season);
      }
    });

    testWidgets('the boot logo lands exactly on it', (tester) async {
      addTearDown(PistoBrandIntro.resetEntry);
      for (final season in [null, ..._seasons]) {
        PistoBrandIntro.resetEntry();
        final target = GlobalKey();
        final exit = AnimationController(
          vsync: tester,
          duration: const Duration(milliseconds: 760),
        );
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(season),
            theme: pistoTheme(Brightness.light, season: season),
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned(
                    left: 20,
                    top: 24,
                    child: PistoLogo(
                      key: target,
                      height: 32,
                      seasonal: true,
                      overhang: true,
                    ),
                  ),
                  Center(
                    child: PistoBrandIntro(
                      loading: false,
                      exit: exit,
                      exitTarget: target,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        exit.value = .01;
        await tester.pump();
        exit.value = 1;
        await tester.pump();
        // Dónde cae el dibujo entero (con accesorio) y, dentro, las letras.
        final paint = tester.renderObject<RenderBox>(
          find
              .descendant(
                of: find.byType(PistoBrandIntro),
                matching: find.byType(CustomPaint),
              )
              .first,
        );
        final parts = brandWordmarkParts;
        final word = parts.p
            .getBounds()
            .expandToInclude(parts.rest.getBounds())
            .expandToInclude(parts.dot.getBounds());
        var frame = word;
        for (final (path, _) in brandSeasonLayersFor(season)) {
          frame = frame.expandToInclude(path.getBounds());
        }
        final k = paint.size.height / frame.height;
        Offset at(Offset unit) =>
            paint.localToGlobal((unit - frame.topLeft) * k);
        final landed = Rect.fromPoints(at(word.topLeft), at(word.bottomRight));
        final header = tester.getRect(find.byKey(target));
        expect(landed.left, closeTo(header.left, .6), reason: '$season');
        expect(landed.top, closeTo(header.top, .6), reason: '$season');
        expect(landed.right, closeTo(header.right, .6), reason: '$season');
        expect(landed.bottom, closeTo(header.bottom, .6), reason: '$season');
        await tester.pumpWidget(const SizedBox());
        exit.dispose();
      }
    });
  });
}
