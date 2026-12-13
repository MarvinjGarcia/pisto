import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/brand/season_decor.dart';
import 'package:money_manager/features/home/home_mascot.dart';
import 'package:money_manager/core/mascot/achievements.dart';
import 'package:money_manager/core/mascot/mascot.dart';
import 'package:money_manager/core/motion/celebration.dart';
import 'package:money_manager/core/widgets/empty_state.dart';
import 'package:money_manager/core/widgets/error_panel.dart';
import 'package:money_manager/features/settings/mascot_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MascotStore.instance.reset();
    resetCelebrations();
  });

  group('MascotStore', () {
    test('starts with Bony and remembers the choice, including none', () async {
      final store = MascotStore();
      expect(store.kind, MascotKind.bony);
      await store.choose(MascotKind.guara);
      final again = MascotStore();
      await again.load();
      expect(again.kind, MascotKind.guara);
      await again.choose(null);
      final third = MascotStore();
      await third.load();
      expect(third.kind, isNull);
    });

    test('an unknown saved value falls back to Bony', () async {
      SharedPreferences.setMockInitialValues({'pisto.mascot': 'dragon'});
      final store = MascotStore();
      await store.load();
      expect(store.kind, MascotKind.bony);
    });
  });

  testWidgets('the picker in Apariencia changes the mascot', (tester) async {
    final store = MascotStore();
    await tester.pumpWidget(_app(MascotPicker(store: store)));
    await tester.tap(find.byKey(mascotOptionKey(MascotKind.barrito)));
    await tester.pumpAndSettle();
    expect(store.kind, MascotKind.barrito);
    expect(find.textContaining('Barrito: Alcancía de barro lenca'), findsOne);
    await tester.tap(find.byKey(mascotOptionKey(null)));
    await tester.pumpAndSettle();
    expect(store.kind, isNull);
    expect(find.textContaining('Sin mascota'), findsOne);
    expect(find.bySemanticsLabel('Mascota Guara'), findsOne);
  });

  testWidgets('empty states and errors show the mascot, or the old art', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(title: 'Nada', message: 'Aún', mascot: MascotPose.think),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PistoMascot), findsOne);
    expect(find.byType(CoinIllustration), findsNothing);

    await MascotStore.instance.choose(null);
    await tester.pumpAndSettle();
    expect(find.byType(PistoMascot), findsNothing);
    expect(find.byType(CoinIllustration), findsOne);

    await tester.pumpWidget(
      _app(ErrorPanel(message: 'Sin conexión', retry: () {})),
    );
    expect(find.byType(PistoMascot), findsNothing);
    expect(find.byType(Icon), findsOne);
    await MascotStore.instance.choose(MascotKind.guara);
    await tester.pumpAndSettle();
    expect(find.byType(PistoMascot), findsOne);
  });

  testWidgets('with reduced motion the mascot appears already still', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const PistoMascot(pose: MascotPose.celebrate), still: true),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the mascot plays its gesture once and stops', (tester) async {
    await tester.pumpWidget(_app(const PistoMascot(pose: MascotPose.hello)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('every mascot has an image for every pose and its seasons', () {
    for (final kind in MascotKind.values) {
      for (final pose in MascotPose.values) {
        for (final season in [null, 'navidad', 'patrio', 'verano']) {
          final path = mascotAsset(kind, pose, season: season);
          expect(File(path).existsSync(), isTrue, reason: path);
        }
      }
    }
    // Solo el saludo se viste de temporada; Guara no tiene la de verano.
    expect(
      mascotAsset(MascotKind.bony, MascotPose.hello, season: 'navidad'),
      'assets/mascots/bony/hello-navidad.png',
    );
    expect(
      mascotAsset(MascotKind.bony, MascotPose.think, season: 'navidad'),
      'assets/mascots/bony/think.png',
    );
    expect(
      mascotAsset(MascotKind.guara, MascotPose.hello, season: 'verano'),
      'assets/mascots/guara/hello.png',
    );
  });

  test('the floating extras paint at every instant', () {
    for (final pose in MascotPose.values) {
      for (final t in [0.0, .3, .7, 1.0]) {
        final recorder = ui.PictureRecorder();
        MascotExtrasPainter(
          pose: pose,
          t: t,
        ).paint(Canvas(recorder), const Size.square(120));
        recorder.endRecording().dispose();
        final motion = MascotMotion(pose, t);
        expect(motion.scale, inInclusiveRange(.8, 1.1));
      }
      // Al final del gesto queda quieta y en su sitio.
      final end = MascotMotion(pose, 1);
      expect(end.scale, closeTo(1, .001));
      expect(end.dx.abs() + end.dy.abs() + end.turn.abs(), lessThan(.001));
    }
  });

  test('the season decor paints each season and nothing otherwise', () {
    expect(SeasonDecor.decorates('papel'), isFalse);
    for (final season in ['navidad', 'patrio', 'verano']) {
      expect(SeasonDecor.decorates(season), isTrue);
      for (final t in [0.0, .5, 1.0]) {
        final recorder = ui.PictureRecorder();
        SeasonDecor(
          season: season,
          ink: Colors.white,
          progress: t,
        ).paint(Canvas(recorder), const Size(320, 190));
        recorder.endRecording().dispose();
      }
    }
  });

  group('Achievements', () {
    test('a key is claimed only once', () async {
      final achievements = Achievements();
      expect(await achievements.claim('green-2026-11-01'), isTrue);
      expect(await achievements.claim('green-2026-11-01'), isFalse);
    });

    test('counts the days in a row that end today', () async {
      final achievements = Achievements();
      for (var day = 1; day <= 6; day++) {
        expect(await achievements.recordDay(DateTime(2026, 12, day, 9)), day);
      }
      // Dos veces el mismo día no suma.
      expect(await achievements.recordDay(DateTime(2026, 12, 6, 20)), 6);
      expect(await achievements.recordDay(DateTime(2026, 12, 7)), 7);
      // Un día sin registrar corta la racha.
      expect(await achievements.recordDay(DateTime(2026, 12, 9)), 1);
    });

    test('the streak crosses months', () {
      final days = {'2026-11-29', '2026-11-30', '2026-12-01'};
      expect(Achievements.streakEnding(DateTime(2026, 12, 1), days), 3);
    });
  });

  testWidgets('celebrations wait their turn instead of overlapping', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    showCelebration(context, title: 'Primero');
    showCelebration(context, title: 'Segundo', pose: MascotPose.wink);
    await tester.pump();
    expect(find.text('Primero'), findsOne);
    expect(find.text('Segundo'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump();
    expect(find.text('Primero'), findsNothing);
    expect(find.text('Segundo'), findsOne);
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump();
    expect(find.text('Segundo'), findsNothing);
  });

  testWidgets('on Inicio the mascot speaks when tapped and goes quiet', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const HomeMascot(pose: MascotPose.hello, line: 'Hola, soy Bony.')),
    );
    await tester.pump(const Duration(milliseconds: 1600));
    final bubble = find.text('Hola, soy Bony.');
    double opacity() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: bubble, matching: find.byType(AnimatedOpacity)),
        )
        .opacity;
    expect(opacity(), 0);
    await tester.tap(find.bySemanticsLabel(RegExp('^Bony\\. Hola')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(opacity(), 1);
    await tester.pump(const Duration(seconds: 5));
    expect(opacity(), 0);
    // Sin mascota (y sin temporada) no queda nada.
    await MascotStore.instance.choose(null);
    await tester.pump();
    expect(find.byType(GestureDetector), findsNothing);
    expect(HomeMascot.seasonGreeting('navidad'), isNotNull);
    expect(HomeMascot.seasonGreeting(null), isNull);
  });
}
