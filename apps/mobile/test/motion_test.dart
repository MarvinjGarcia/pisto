import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/motion/celebration.dart';
import 'package:money_manager/core/motion/count_up.dart';
import 'package:money_manager/core/motion/haptics.dart';
import 'package:money_manager/core/motion/motion.dart';
import 'package:money_manager/core/motion/page_transitions.dart';
import 'package:money_manager/core/motion/skeleton.dart';
import 'package:money_manager/core/motion/staggered_entry.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';

/// Aplicación mínima; con [still] la persona pidió «reducir animaciones».
Widget host(Widget child, {bool still = false}) => MaterialApp(
  theme: pistoTheme(Brightness.light),
  builder: (context, home) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: home!,
  ),
  home: Scaffold(body: child),
);

void main() {
  group('CountUp', () {
    test('the fraction is exact at both ends and never exceeds the value', () {
      final big = BigInt.parse('9007199254740993123'); // no cabe en un double
      expect(CountUp.fraction(big, 0), BigInt.zero);
      expect(CountUp.fraction(big, 1), big);
      expect(CountUp.fraction(big, 1.2), big);
      expect(CountUp.fraction(big, -1), BigInt.zero);
      var last = BigInt.zero;
      for (var step = 0; step <= 100; step++) {
        final shown = CountUp.fraction(big, step / 100);
        expect(shown >= last, isTrue, reason: 'crece sin retroceder');
        expect(shown <= big, isTrue);
        last = shown;
      }
      expect(CountUp.fraction(BigInt.from(-250000), 1), BigInt.from(-250000));
      expect(CountUp.fraction(BigInt.from(-250000), .5), BigInt.from(-125000));
    });

    testWidgets('counts up from zero and lands exactly on the value', (
      tester,
    ) async {
      final seen = <BigInt>[];
      await tester.pumpWidget(
        host(
          CountUp(
            value: BigInt.from(1234567),
            builder: (context, shown) {
              seen.add(shown);
              return Text('$shown');
            },
          ),
        ),
      );
      expect(seen.first, BigInt.zero);
      await tester.pump(const Duration(milliseconds: 300));
      expect(seen.last, greaterThan(BigInt.zero));
      expect(seen.last, lessThan(BigInt.from(1234567)));
      await tester.pumpAndSettle();
      expect(find.text('1234567'), findsOneWidget);
      expect(seen.last, BigInt.from(1234567));
    });

    testWidgets('shows the final value at once with reduced motion', (
      tester,
    ) async {
      final seen = <BigInt>[];
      await tester.pumpWidget(
        host(
          CountUp(
            value: BigInt.from(500),
            builder: (context, shown) {
              seen.add(shown);
              return Text('$shown');
            },
          ),
          still: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(seen.toSet(), {BigInt.from(500)});
    });

    testWidgets('does not animate when disabled or when the value is zero', (
      tester,
    ) async {
      final seen = <BigInt>[];
      Widget count(BigInt value, {bool enabled = true}) => host(
        CountUp(
          value: value,
          enabled: enabled,
          builder: (context, shown) {
            seen.add(shown);
            return Text('$shown');
          },
        ),
      );
      await tester.pumpWidget(count(BigInt.from(900), enabled: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(seen.toSet(), {BigInt.from(900)});
      seen.clear();
      await tester.pumpWidget(count(BigInt.zero));
      await tester.pump(const Duration(milliseconds: 300));
      expect(seen.toSet(), {BigInt.zero});
    });
  });

  group('StaggeredEntry', () {
    Widget list({bool enabled = true}) => Column(
      children: [
        for (var i = 0; i < 3; i++)
          StaggeredEntry(index: i, enabled: enabled, child: Text('fila $i')),
      ],
    );

    double opacityOf(WidgetTester tester, String text) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Opacity))
              .first,
        )
        .opacity;

    testWidgets('enters in order and leaves everything visible', (
      tester,
    ) async {
      await tester.pumpWidget(host(list()));
      expect(opacityOf(tester, 'fila 0'), 0);
      await tester.pump(PistoMotion.standard ~/ 2);
      // Más tarde empieza la fila siguiente: va por detrás de la primera.
      expect(
        opacityOf(tester, 'fila 0'),
        greaterThan(opacityOf(tester, 'fila 2')),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(opacityOf(tester, 'fila $i'), 1);
      }
    });

    testWidgets('leaves no timer pending when disposed in the middle', (
      tester,
    ) async {
      await tester.pumpWidget(host(list()));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpWidget(host(const SizedBox()));
      // `testWidgets` falla solo si queda algún temporizador sin cancelar.
    });

    testWidgets('adds nothing when disabled or with reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(host(list(enabled: false)));
      expect(
        find.descendant(
          of: find.byType(StaggeredEntry),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      await tester.pumpWidget(host(list(), still: true));
      expect(
        find.descendant(
          of: find.byType(StaggeredEntry),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(find.text('fila 2'), findsOneWidget);
    });

    testWidgets('does not replay when the parent rebuilds', (tester) async {
      await tester.pumpWidget(host(list()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(list(enabled: false)));
      expect(opacityOf(tester, 'fila 0'), 1);
      await tester.pump(const Duration(milliseconds: 50));
      expect(opacityOf(tester, 'fila 0'), 1);
    });
  });

  group('Skeleton', () {
    testWidgets('pulses, and stays still with reduced motion', (tester) async {
      await tester.pumpWidget(host(const Skeleton(width: 80)));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(host(const Skeleton(width: 80), still: true));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      // Y si lo cambia con el bloque a la vista, vuelve a latir.
      await tester.pumpWidget(host(const Skeleton(width: 80)));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('a page announces one loading message, not every block', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          const SkeletonPage(
            label: 'Cargando tu resumen…',
            children: [Skeleton(width: 80), Skeleton(width: 120)],
          ),
          still: true,
        ),
      );
      expect(find.bySemanticsLabel('Cargando tu resumen…'), findsOneWidget);
      handle.dispose();
    });
  });

  group('Haptics', () {
    final calls = <String>[];
    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              calls.add(call.arguments as String);
            }
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    test('each moment has its own strength', () async {
      await Haptics.saved();
      await Haptics.cancelled();
      await Haptics.selection();
      expect(calls, [
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
        'HapticFeedbackType.selectionClick',
      ]);
    });

    test('a device that cannot vibrate never breaks the flow', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            throw PlatformException(code: 'unavailable');
          });
      await Haptics.saved();
      await Haptics.cancelled();
    });
  });

  group('Celebration', () {
    Widget trigger({bool still = false, VoidCallback? onUnderTap}) => host(
      Builder(
        builder: (context) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => showCelebration(
                  context,
                  title: '¡Tu primer movimiento!',
                  message: 'Ya empezaste.',
                ),
                child: const Text('Celebrar'),
              ),
              TextButton(onPressed: onUnderTap, child: const Text('Debajo')),
            ],
          ),
        ),
      ),
      still: still,
    );

    testWidgets('appears, lets touches through and removes itself', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(trigger(onUnderTap: () => taps++));
      await tester.tap(find.text('Celebrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('¡Tu primer movimiento!'), findsOneWidget);
      expect(find.text('Ya empezaste.'), findsOneWidget);
      await tester.tap(find.text('Debajo'), warnIfMissed: false);
      expect(taps, 1, reason: 'no bloquea los toques');
      await tester.pump(const Duration(milliseconds: 2200));
      await tester.pump();
      expect(find.text('¡Tu primer movimiento!'), findsNothing);
    });

    testWidgets('is announced once as a live region', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(trigger());
      await tester.tap(find.text('Celebrar'));
      await tester.pump();
      expect(
        find.bySemanticsLabel('¡Tu primer movimiento!. Ya empezaste.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 3));
      handle.dispose();
    });

    testWidgets('with reduced motion it shows still and still goes away', (
      tester,
    ) async {
      await tester.pumpWidget(trigger(still: true));
      await tester.tap(find.text('Celebrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final card = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.text('¡Tu primer movimiento!'),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(card.opacity, 1);
      expect(
        find.ancestor(
          of: find.text('¡Tu primer movimiento!'),
          matching: find.byType(Transform),
        ),
        findsWidgets,
      ); // La escala fija (1) no se anima.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('¡Tu primer movimiento!'), findsNothing);
    });

    testWidgets('fits at 200 % text without overflowing', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: pistoTheme(Brightness.light),
          builder: (context, home) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: home!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showCelebration(
                  context,
                  title: '¡Tu primer movimiento!',
                  message: 'Ya empezaste a llevar tu pisto.',
                ),
                child: const Text('Celebrar'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Celebrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.text('¡Tu primer movimiento!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('TabFade', () {
    Widget fade(Object key, {bool still = false}) => host(
      TabFade(tabKey: key, child: Text('contenido $key')),
      still: still,
    );
    double opacity(WidgetTester tester) => tester
        .widget<FadeTransition>(find.byType(FadeTransition).last)
        .opacity
        .value;

    testWidgets('fades in again every time the tab changes', (tester) async {
      await tester.pumpWidget(fade('a'));
      expect(opacity(tester), 1, reason: 'la primera vez no se anima');
      await tester.pumpWidget(fade('b'));
      expect(opacity(tester), 0);
      await tester.pump(PistoMotion.standard);
      await tester.pump();
      expect(opacity(tester), 1);
      expect(find.text('contenido b'), findsOneWidget);
    });

    testWidgets('does not fade with reduced motion', (tester) async {
      await tester.pumpWidget(fade('a', still: true));
      await tester.pumpWidget(fade('b', still: true));
      expect(opacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 50));
      expect(opacity(tester), 1);
    });
  });

  group('page transitions', () {
    Widget app({required bool still}) => MaterialApp(
      theme: pistoTheme(Brightness.light),
      builder: (context, home) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: home!,
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Detalle')),
            ),
          ),
          child: const Text('Abrir'),
        ),
      ),
    );

    testWidgets('open with a shared axis when motion is allowed', (
      tester,
    ) async {
      await tester.pumpWidget(app(still: false));
      await tester.tap(find.text('Abrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SharedAxisTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsOneWidget);
    });

    testWidgets('open without movement when reduced', (tester) async {
      await tester.pumpWidget(app(still: true));
      await tester.tap(find.text('Abrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SharedAxisTransition), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsOneWidget);
    });

    test('the theme uses it on every platform', () {
      final builders = pistoTheme(Brightness.dark)
          .pageTransitionsTheme
          .builders;
      for (final platform in TargetPlatform.values) {
        expect(builders[platform], isA<PistoPageTransitionsBuilder>());
      }
    });
  });

  group('durations', () {
    testWidgets('are zero with reduced motion and untouched otherwise', (
      tester,
    ) async {
      late Duration normal, reduced;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              normal = motionDuration(context, PistoMotion.slow);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) {
              reduced = motionDuration(context, PistoMotion.slow);
              return const SizedBox();
            },
          ),
          still: true,
        ),
      );
      expect(normal, PistoMotion.slow);
      expect(reduced, Duration.zero);
    });
  });
}
