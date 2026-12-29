import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/money_format.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/motion/staggered_entry.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';
import 'package:money_manager/core/theme/semantic_colors.dart';
import 'package:money_manager/core/charts/pace_chart.dart';
import 'package:money_manager/features/statistics/period_bars.dart';
import 'package:money_manager/features/statistics/ranked_row.dart';
import 'package:money_manager/features/statistics/stat_trio.dart';
import 'package:money_manager/features/statistics/statistics_period.dart';
import 'package:money_manager/features/statistics/statistics_screen.dart';
import 'package:money_manager/features/workspaces/finance_repository.dart';

import 'home_test.dart' show account;
import 'statistics_ledger.dart';
import 'statistics_test.dart' show space;
import 'widget_test.dart' show FakeFinance;

class _Finance extends FakeFinance {
  _Finance(this.list);
  final List<Account> list;
  @override
  Future<List<Account>> accounts(String id) async => list;
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// El mismo tema en cada reconstrucción: uno nuevo se animaría hacia sí mismo.
final _theme = pistoTheme(Brightness.light);

/// Un widget suelto sobre el tema de la app; [still] es «reducir animaciones».
Widget host(Widget child, {bool still = false}) => MaterialApp(
  theme: _theme,
  builder: (context, page) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: page!,
  ),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(20), child: child),
  ),
);

LineChartData _chart(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

/// La línea continua (el periodo que se mira) y la discontinua (el anterior).
LineChartBarData? _solid(WidgetTester tester) =>
    _chart(tester).lineBarsData
        .where((bar) => bar.dashArray == null)
        .firstOrNull;
LineChartBarData? _dashed(WidgetTester tester) =>
    _chart(tester).lineBarsData
        .where((bar) => bar.dashArray != null)
        .firstOrNull;

/// Hasta qué día llega el trazo.
double _traced(WidgetTester tester) => _solid(tester)?.spots.last.x ?? 0;

/// El radio del punto del final; 0 si aún no se ve.
double _dot(WidgetTester tester) {
  final bar = _solid(tester);
  if (bar == null || !bar.dotData.show) return 0;
  final painter = bar.dotData.getDotPainter(bar.spots.last, 0, bar, 0);
  return (painter as FlDotCirclePainter).radius;
}

/// El movimiento de los datos de Estadísticas: la línea que se traza, las barras
/// que suben por turno, las cifras que cuentan y los renglones que llegan uno
/// tras otro. Y que con «reducir animaciones» nada de eso se mueve.
void main() {
  List<BigInt> of(List<int> values) => [for (final v in values) BigInt.from(v)];

  group('the pace line', () {
    final december = of([
      0,
      500,
      500,
      1200,
      1200,
      3000,
      3000,
      3000,
      4500,
      6000,
    ]);
    final november = [
      for (var day = 1; day <= 30; day++) BigInt.from(day * 400),
    ];
    final soft = PistoColors.light.lineStrong;

    Widget line({List<BigInt>? current, List<BigInt>? previous}) => PaceChart(
      current: current ?? december,
      previous: previous,
      length: 31,
      semanticLabel: 'Gasto acumulado día a día',
    );

    testWidgets('draws itself from left to right and the dot arrives last', (
      tester,
    ) async {
      await tester.pumpWidget(host(line()));
      expect(_traced(tester), 0, reason: 'empieza sin trazo');
      expect(
        find.bySemanticsLabel('Gasto acumulado día a día'),
        findsOneWidget,
      );
      // El reloj del trazo arranca en este cuadro.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final first = _traced(tester);
      expect(first, inExclusiveRange(0, 10));
      // La punta va sobre la recta que une los dos días entre los que cae.
      final tip = _solid(tester)!.spots.last;
      final values = [0.0, for (final v in december) v.toDouble() / 100];
      final day = tip.x.floor();
      expect(
        tip.y,
        closeTo(
          values[day] + (values[day + 1] - values[day]) * (tip.x - day),
          1e-9,
        ),
      );
      expect(_dot(tester), 0);

      await tester.pump(const Duration(milliseconds: 150));
      final second = _traced(tester);
      expect(second, greaterThan(first));
      expect(second, lessThan(10));

      await tester.pump(const Duration(milliseconds: 300));
      expect(_traced(tester), greaterThan(second));
      expect(_dot(tester), 0, reason: 'el punto espera al final del trazo');

      // Poco después de acabar el trazo, ya está entero y el punto va llegando.
      await tester.pump(
        PaceChart.traceDuration - const Duration(milliseconds: 500 - 80),
      );
      expect(_traced(tester), 10);
      expect(_dot(tester), inExclusiveRange(0, 4));

      await tester.pumpAndSettle();
      expect(_dot(tester), 4);
      expect(_solid(tester)!.spots, [
        const FlSpot(0, 0),
        for (final (i, v) in december.indexed)
          FlSpot(i + 1.0, v.toDouble() / 100),
      ]);
    });

    testWidgets('born under a covered screen it waits blank, then draws', (
      tester,
    ) async {
      // La carta del cambio de espacio tapa la pantalla: nadie la vería.
      EntryCurtain.drawn.value = true;
      addTearDown(() => EntryCurtain.drawn.value = false);
      await tester.pumpWidget(host(line()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(_traced(tester), 0, reason: 'espera en blanco');
      EntryCurtain.drawn.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_traced(tester), inExclusiveRange(0, 10));
      await tester.pumpAndSettle();
      expect(_traced(tester), 10);
      expect(_dot(tester), 4);
    });

    testWidgets('the comparison fades in and leaves the line as it was', (
      tester,
    ) async {
      await tester.pumpWidget(host(line()));
      await tester.pumpAndSettle();
      expect(_dashed(tester), isNull);
      final alone = _chart(tester).maxY;

      await tester.pumpWidget(host(line(previous: november)));
      expect(_dashed(tester)!.color!.a, 0, reason: 'entra desde transparente');
      expect(_chart(tester).maxY, alone, reason: 'la escala no salta');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_dashed(tester)!.color!.a, inExclusiveRange(0, soft.a));
      expect(_chart(tester).maxY, greaterThan(alone));
      expect(_traced(tester), 10, reason: 'la continua no se vuelve a trazar');
      expect(_dot(tester), 4);

      await tester.pumpAndSettle();
      expect(_dashed(tester)!.color, soft);
      expect(_dashed(tester)!.spots.last, const FlSpot(30, 120));
      expect(_chart(tester).maxY, closeTo(120 * 1.12, 1e-9));
    });

    testWidgets('the same figures in new lists do not draw it again', (
      tester,
    ) async {
      await tester.pumpWidget(host(line(previous: november)));
      await tester.pumpAndSettle();
      // Como al desplazarse o al recargar lo mismo: otras listas, mismos datos.
      await tester.pumpWidget(
        host(line(current: [...december], previous: [...november])),
      );
      expect(_traced(tester), 10);
      expect(_dot(tester), 4);
      expect(_dashed(tester)!.color, soft);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('reloading the same figures mid-fade does not cut the fade', (
      tester,
    ) async {
      await tester.pumpWidget(host(line()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(line(previous: november)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final mid = _dashed(tester)!.color!.a;
      final top = _chart(tester).maxY;
      expect(mid, inExclusiveRange(0, soft.a));
      await tester.pumpWidget(
        host(line(current: [...december], previous: [...november])),
      );
      expect(_dashed(tester)!.color!.a, closeTo(mid, 1e-9));
      expect(_chart(tester).maxY, closeTo(top, 1e-9));
      await tester.pump(const Duration(milliseconds: 60));
      expect(_dashed(tester)!.color!.a, greaterThan(mid));
      await tester.pumpAndSettle();
      expect(_dashed(tester)!.color, soft);
    });

    testWidgets('other figures draw it again from the start', (tester) async {
      await tester.pumpWidget(host(line(previous: november)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        host(
          line(
            current: [for (final v in december) v * BigInt.two],
            previous: november,
          ),
        ),
      );
      expect(_traced(tester), 0);
      // La comparación es la misma: sigue ahí, entera.
      expect(_dashed(tester)!.color, soft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_traced(tester), inExclusiveRange(0, 10));
      expect(_dot(tester), 0);
      await tester.pumpAndSettle();
      expect(_traced(tester), 10);
      expect(_dot(tester), 4);
    });

    testWidgets('with reduced motion it is whole from the first frame', (
      tester,
    ) async {
      await tester.pumpWidget(host(line(previous: november), still: true));
      expect(_traced(tester), 10);
      expect(_dot(tester), 4);
      expect(_dashed(tester)!.color, soft);
      expect(tester.hasRunningAnimations, isFalse);

      await tester.pumpWidget(
        host(line(current: of([100, 200, 900])), still: true),
      );
      expect(_traced(tester), 3);
      expect(_dot(tester), 4);
      expect(_dashed(tester), isNull);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the period bars', () {
    final starts = [
      for (var month = 7; month <= 12; month++) DateTime(2026, month),
    ];
    const figures = [100, 400, 250, 800, 600, 300];
    final amounts = of(figures);
    // La más alta mide 62; ninguna baja de su asomo de 6.
    final settled = [
      for (final v in figures) (62 * v / 800).clamp(6.0, 62.0).toDouble(),
    ];

    Widget bars({List<BigInt>? amounts, DateTime? selected}) => PeriodBars(
      span: StatsSpan.month,
      starts: starts,
      amounts: amounts,
      selected: selected ?? starts.last,
      current: starts.last,
      currency: 'HNL',
      now: DateTime(2026, 12, 28),
      onSelected: (_) {},
    );

    List<double> heights(WidgetTester tester) => [
      for (final start in starts)
        tester
            .getSize(
              find.descendant(
                of: find.byKey(periodBarKey(start)),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .height,
    ];

    void expectSettled(WidgetTester tester) {
      final now = heights(tester);
      for (final (i, height) in settled.indexed) {
        expect(now[i], closeTo(height, .01), reason: 'barra $i');
      }
    }

    testWidgets('rise one after another when their amounts arrive', (
      tester,
    ) async {
      await tester.pumpWidget(host(bars()));
      expect(heights(tester), everyElement(6));
      await tester.pumpWidget(host(bars(amounts: amounts)));
      expect(heights(tester), everyElement(6), reason: 'salen de su asomo');

      // El reloj arranca aquí; 5 ms de más para no caer justo en un turno.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 5));
      // El primer cuadro (de 10 ms) en que cada barra ya subió algo.
      final rose = List<int?>.filled(starts.length, null);
      for (var frame = 0; frame < 50; frame++) {
        await tester.pump(const Duration(milliseconds: 10));
        for (final (i, height) in heights(tester).indexed) {
          if (height > 6 && rose[i] == null) rose[i] = frame;
        }
        if (frame == 4) {
          expect(heights(tester).first, greaterThan(6));
          expect(heights(tester).last, 6, reason: 'la última aún espera');
        }
      }
      expect(rose, everyElement(isNotNull));
      for (var i = 1; i < rose.length; i++) {
        expect(
          rose[i]! - rose[i - 1]!,
          PeriodBars.riseStep.inMilliseconds ~/ 10,
          reason: 'la barra $i espera su turno tras la anterior',
        );
      }
      await tester.pumpAndSettle();
      expectSettled(tester);
    });

    testWidgets('bars that are born with their amounts rise the same way', (
      tester,
    ) async {
      await tester.pumpWidget(host(bars(amounts: amounts)));
      expect(heights(tester), everyElement(6));
      await tester.pumpAndSettle();
      expectSettled(tester);
    });

    testWidgets('born under a covered screen they wait down, then rise', (
      tester,
    ) async {
      EntryCurtain.drawn.value = true;
      addTearDown(() => EntryCurtain.drawn.value = false);
      await tester.pumpWidget(host(bars(amounts: amounts)));
      await tester.pump(const Duration(seconds: 2));
      expect(heights(tester), everyElement(6), reason: 'esperan abajo');
      EntryCurtain.drawn.value = false;
      await tester.pump();
      // A la primera le toca enseguida; su subida se ve un cuadro después.
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 40));
      expect(heights(tester).first, greaterThan(6));
      expect(heights(tester).last, 6, reason: 'la última aún espera');
      await tester.pumpAndSettle();
      expectSettled(tester);
    });

    testWidgets('once up, another choice or other amounts take no turns', (
      tester,
    ) async {
      await tester.pumpWidget(host(bars(amounts: amounts)));
      await tester.pumpAndSettle();
      // Elegir otra barra cambia el color, no la altura.
      await tester.pumpWidget(
        host(bars(amounts: amounts, selected: starts[2])),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expectSettled(tester);
      await tester.pumpAndSettle();

      // Otras cifras (ingresos por gastos): se mueven todas a la vez.
      await tester.pumpWidget(
        host(
          bars(
            amounts: of([800, 100, 600, 250, 300, 400]),
            selected: starts[2],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      final moving = heights(tester);
      for (final (i, height) in settled.indexed) {
        expect(moving[i], isNot(closeTo(height, .01)), reason: 'barra $i');
      }
      await tester.pumpAndSettle();
    });

    testWidgets('with reduced motion they are up at once', (tester) async {
      await tester.pumpWidget(host(bars(), still: true));
      await tester.pumpWidget(host(bars(amounts: amounts), still: true));
      expectSettled(tester);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('the three figures', () {
    Widget trio({
      required BigInt income,
      required BigInt expense,
      bool hidden = false,
      String currency = 'HNL',
    }) => StatTrio(
      income: income,
      expense: expense,
      net: income - expense,
      currency: currency,
      hidden: hidden,
      selected: StatMetric.expense,
      onSelected: (_) {},
    );

    /// La cifra que se ve bajo [label].
    String figure(WidgetTester tester, String label) => tester
        .widget<Text>(
          find
              .descendant(
                of: find
                    .ancestor(
                      of: find.text(label),
                      matching: find.byType(Column),
                    )
                    .first,
                matching: find.byType(Text),
              )
              .last,
        )
        .data!;

    /// Lo que vale un importe escrito, con su signo.
    double amount(String text) =>
        double.parse(text.replaceAll(RegExp(r'[^0-9.]'), '')) *
        (text.startsWith('−') ? -1 : 1);

    testWidgets('count up from zero the first time, exact to the cent', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      // Por encima de 2^53: con `double` se perderían los centavos.
      final income = BigInt.parse('900719925474099101');
      final expense = BigInt.from(1250500);
      // Lo único que la cuenta puede enseñar: milésimas exactas del importe.
      final steps = {
        for (var k = 0; k <= 1000; k++)
          formatAmount(income * BigInt.from(k) ~/ BigInt.from(1000), 'HNL'),
      };
      await tester.pumpWidget(host(trio(income: income, expense: expense)));
      expect(figure(tester, 'Entró'), 'L 0.00');
      expect(figure(tester, 'Salió'), 'L 0.00');
      await tester.pump();
      final seen = <String>{};
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 30));
        final shown = figure(tester, 'Entró');
        expect(steps, contains(shown));
        seen.add(shown);
        // El lector de pantalla oye la cifra final desde el primer cuadro.
        expect(
          tester.getSemantics(find.text('Entró')),
          isSemantics(label: 'Entró\nL 9,007,199,254,740,991.01'),
        );
      }
      expect(
        seen.length,
        greaterThan(5),
        reason: 'pasa por cifras intermedias',
      );
      await tester.pumpAndSettle();
      expect(figure(tester, 'Entró'), 'L 9,007,199,254,740,991.01');
      expect(figure(tester, 'Salió'), 'L 12,505.00');
      expect(figure(tester, 'Quedó'), formatAmount(income - expense, 'HNL'));
      handle.dispose();
    });

    testWidgets('roll from the old figure to the new when the period changes', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(trio(income: BigInt.from(1000000), expense: BigInt.from(500000))),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        host(trio(income: BigInt.from(400000), expense: BigInt.from(800000))),
      );
      // Salen de lo que se veía, no de cero.
      expect(figure(tester, 'Entró'), 'L 10,000.00');
      expect(figure(tester, 'Salió'), 'L 5,000.00');
      expect(figure(tester, 'Quedó'), 'L 5,000.00');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(amount(figure(tester, 'Entró')), inExclusiveRange(4000, 10000));
      expect(amount(figure(tester, 'Salió')), inExclusiveRange(5000, 8000));
      expect(amount(figure(tester, 'Quedó')), inExclusiveRange(-4000, 5000));

      // Si cambia a media cuenta, sigue desde donde iba.
      final midway = amount(figure(tester, 'Salió'));
      await tester.pumpWidget(
        host(trio(income: BigInt.from(400000), expense: BigInt.from(200000))),
      );
      expect(amount(figure(tester, 'Salió')), midway);

      await tester.pumpAndSettle();
      expect(figure(tester, 'Entró'), 'L 4,000.00');
      expect(figure(tester, 'Salió'), 'L 2,000.00');
      expect(figure(tester, 'Quedó'), 'L 2,000.00');
    });

    testWidgets('another currency jumps: it is not the same number changing', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(trio(income: BigInt.from(1000000), expense: BigInt.from(500000))),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        host(
          trio(
            income: BigInt.from(20000),
            expense: BigInt.from(7000),
            currency: 'USD',
          ),
        ),
      );
      expect(figure(tester, 'Entró'), r'$200.00');
      expect(figure(tester, 'Salió'), r'$70.00');
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('with reduced motion the figures are final at once', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          trio(income: BigInt.from(2800000), expense: BigInt.from(1250500)),
          still: true,
        ),
      );
      expect(figure(tester, 'Entró'), 'L 28,000.00');
      expect(figure(tester, 'Salió'), 'L 12,505.00');
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(
        host(
          trio(income: BigInt.from(100), expense: BigInt.from(900)),
          still: true,
        ),
      );
      expect(figure(tester, 'Entró'), 'L 1.00');
      expect(figure(tester, 'Quedó'), '−L 8.00');
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('hidden figures have nothing to count', (tester) async {
      await tester.pumpWidget(
        host(
          trio(
            income: BigInt.from(2800000),
            expense: BigInt.from(1250500),
            hidden: true,
          ),
        ),
      );
      for (var frame = 0; frame < 5; frame++) {
        expect(find.text('••••'), findsNWidgets(3));
        expect(find.textContaining(RegExp(r'\d')), findsNothing);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('on the screen', () {
    final now = DateTime(2026, 12, 28, 15);
    final november = DateTime(2026, 11);
    DateTime dec(int day) => DateTime(2026, 12, day);
    DateTime nov(int day) => DateTime(2026, 11, day);
    const names = ['food', 'car', 'home', 'fun', 'gym', 'pets', 'gifts'];
    // Siete categorías en diciembre (L 280.00) y dos en noviembre (L 230.00).
    final entries = [
      for (final (i, name) in names.indexed)
        spent(dec(3 + i), (7 - i) * 1000, category: name),
      spent(nov(4), 20000, category: 'trip'),
      spent(nov(5), 3000, category: 'food'),
    ];

    late _Signal refresh;

    Future<void> open(
      WidgetTester tester, {
      bool still = false,
      List<Account>? accounts,
      List<LedgerEntry>? ledger,
    }) async {
      tester.view.physicalSize = const Size(430, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      refresh = _Signal();
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: page!,
          ),
          home: Scaffold(
            body: StatisticsScreen(
              workspace: space,
              finance: _Finance(
                accounts ?? [account('bank', 'Promerica', 'HNL', 0)],
              ),
              repository: LedgerStatistics(ledger ?? entries),
              clock: () => now,
              refresh: refresh,
            ),
          ),
        ),
      );
    }

    /// Cuadro a cuadro hasta que llega lo que se espera (las respuestas del
    /// servidor de mentira son inmediatas, pero pasan por varios `await`). Lo
    /// que nace en ese cuadro aún no ha empezado a moverse.
    Future<void> until(WidgetTester tester, bool Function() arrived) async {
      for (var i = 0; i < 12 && !arrived(); i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(arrived(), isTrue);
    }

    bool rowsAreIn() => find.byType(RankedRow).evaluate().isNotEmpty;

    Finder fadeOf(Finder row) =>
        find.descendant(of: row, matching: find.byType(Opacity));
    Finder category(String id) => find.byKey(ValueKey('expense-$id'));
    double opacity(WidgetTester tester, Finder row) =>
        tester.widget<Opacity>(fadeOf(row).first).opacity;

    testWidgets(
      'another period draws the line again; the same figures do not',
      (tester) async {
        await open(tester);
        await tester.pumpAndSettle();
        expect(_traced(tester), 28);
        expect(_dot(tester), 4);

        // Recargar lo mismo no repite nada.
        refresh.fire();
        for (var frame = 0; frame < 20; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(_traced(tester), 28, reason: 'cuadro $frame');
          expect(_dot(tester), 4);
        }
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(periodBarKey(november)));
        final seen = <double>[];
        for (var frame = 0; frame < 20; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          seen.add(_traced(tester));
        }
        // Diciembre estaba entero (28 días): menos que eso es el trazo nuevo.
        expect(
          seen.where((day) => day > 0 && day < 27),
          isNotEmpty,
          reason: 'noviembre se traza de nuevo: $seen',
        );
        await tester.pumpAndSettle();
        expect(_traced(tester), 30);
        expect(_dot(tester), 4);
      },
    );

    testWidgets('the figures count to the new period', (tester) async {
      await open(tester);
      await until(tester, rowsAreIn);
      expect(find.text('L 280.00'), findsNothing, reason: 'aún está contando');
      await tester.pumpAndSettle();
      expect(find.text('L 280.00'), findsOneWidget);

      await tester.tap(find.byKey(periodBarKey(november)));
      await until(tester, () => find.text('L 280.00').evaluate().isEmpty);
      expect(find.text('L 230.00'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('L 230.00'), findsOneWidget);
    });

    testWidgets('the rows arrive one after another, only the first time', (
      tester,
    ) async {
      await open(tester);
      await until(tester, rowsAreIn);
      expect(find.byType(RankedRow), findsNWidgets(5));
      expect(opacity(tester, category('food')), 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity(tester, category('food')), greaterThan(0));
      expect(
        opacity(tester, category('gym')),
        0,
        reason: 'la quinta aún espera su turno',
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        opacity(tester, category('car')),
        greaterThan(opacity(tester, category('home'))),
      );
      await tester.pumpAndSettle();
      for (final name in names.take(5)) {
        expect(opacity(tester, category(name)), 1, reason: name);
      }

      // «Ver todo»: las que nacen después están sin más.
      await tester.tap(find.text('Ver todo'));
      await tester.pump();
      expect(find.byType(RankedRow), findsNWidgets(7));
      expect(fadeOf(category('pets')), findsNothing);
      expect(fadeOf(category('gifts')), findsNothing);
      await tester.pumpAndSettle();

      // Otro periodo: la categoría nueva tampoco parpadea.
      await tester.tap(find.byKey(periodBarKey(november)));
      await until(tester, () => category('trip').evaluate().isNotEmpty);
      expect(fadeOf(category('trip')), findsNothing);
      expect(opacity(tester, category('food')), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('the accounts arrive in turn after their wait', (tester) async {
      await open(
        tester,
        accounts: [
          account('bank', 'Promerica', 'HNL', 0),
          account('cash', 'Efectivo', 'HNL', 0),
        ],
        ledger: [
          spent(dec(3), 3000),
          spent(dec(4), 7000, account: 'cash'),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Por cuenta'));
      await tester.pump();
      await until(tester, () => find.byType(Skeleton).evaluate().isEmpty);
      final cash = find.ancestor(
        of: find.text('Efectivo'),
        matching: find.byType(StaggeredEntry),
      );
      final bank = find.ancestor(
        of: find.text('Promerica'),
        matching: find.byType(StaggeredEntry),
      );
      expect(opacity(tester, cash), 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(opacity(tester, cash), greaterThan(0));
      expect(opacity(tester, bank), 0, reason: 'la segunda espera su turno');
      await tester.pumpAndSettle();
      expect(opacity(tester, cash), 1);
      expect(opacity(tester, bank), 1);

      // Recargar lo mismo no las hace llegar otra vez.
      refresh.fire();
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(opacity(tester, cash), 1);
        expect(opacity(tester, bank), 1);
      }
      await tester.pumpAndSettle();
    });

    testWidgets('with reduced motion it is all there at once, still', (
      tester,
    ) async {
      await open(tester, still: true);
      // La comparación con noviembre llega justo después del informe.
      await until(tester, () => rowsAreIn() && _dashed(tester) != null);
      expect(find.text('L 280.00'), findsOneWidget);
      expect(_traced(tester), 28);
      expect(_dot(tester), 4);
      expect(_dashed(tester)!.color, PistoColors.light.lineStrong);
      expect(fadeOf(find.byType(StaggeredEntry)), findsNothing);
      // Diciembre es el mes más alto de las barras: ya mide lo suyo.
      expect(
        tester
            .getSize(
              find.descendant(
                of: find.byKey(periodBarKey(DateTime(2026, 12))),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .height,
        62,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
