import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/motion/space_deck.dart';
import 'package:money_manager/core/motion/staggered_entry.dart';
import 'package:money_manager/core/theme/pisto_theme.dart';

const green = Color(0xFF2E7D4F);
const blue = Color(0xFF1E3F95);
const orange = Color(0xFFB8532E);

void main() {
  late BuildContext context;
  late StateSetter rebuild;
  var taps = 0, rows = false, born = 0;
  Widget app({bool still = false, bool stage = true}) => MaterialApp(
    theme: pistoTheme(Brightness.light),
    builder: (context, home) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      // El testigo va justo debajo del escenario: el navegador conserva su
      // estado aunque lo cambien de sitio, y no delataría un montaje nuevo.
      child: stage
          ? SpaceDeckStage(
              child: _Probe(onBorn: () => born++, child: home!),
            )
          : home!,
    ),
    home: Scaffold(
      body: StatefulBuilder(
        builder: (inner, setState) {
          context = inner;
          rebuild = setState;
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(onPressed: () => taps++, child: const Text('Debajo')),
              if (rows)
                for (var i = 0; i < 3; i++)
                  StaggeredEntry(index: i, child: Text('fila $i')),
            ],
          );
        },
      ),
    ),
  );
  setUp(() {
    taps = 0;
    born = 0;
    rows = false;
  });

  /// Avanza cuadro a cuadro, como en un teléfono, hasta [ms] desde que empezó.
  var elapsed = 0;
  Future<void> to(WidgetTester tester, int ms) async {
    while (elapsed < ms) {
      await tester.pump(const Duration(milliseconds: 10));
      elapsed += 10;
    }
  }

  Future<bool> Function() deal(
    WidgetTester tester, {
    required Future<bool> Function() onCovered,
    Color color = green,
    String name = 'Casa',
  }) {
    elapsed = 0;
    late Future<bool> playing;
    playing = playSpaceDeck(
      context,
      color: color,
      name: name,
      icon: const Icon(Icons.home),
      deck: const [blue, orange],
      onCovered: onCovered,
    );
    return () => playing;
  }

  Size screenOf(WidgetTester tester) =>
      tester.getSize(find.byType(MaterialApp));

  /// La app, que mientras se reparte es una carta.
  Rect screenCard(WidgetTester tester) => tester.getRect(find.byType(Scaffold));
  double opacityOver(WidgetTester tester, Finder of) => tester
      .widget<Opacity>(
        find.ancestor(of: of, matching: find.byType(Opacity)).first,
      )
      .opacity;
  final hero = find
      .ancestor(of: find.text('Casa'), matching: find.byType(DecoratedBox))
      .first;
  Finder cardOf(Color color) => find.byWidgetPredicate(
    (widget) =>
        widget is DecoratedBox &&
        widget.position == DecorationPosition.background &&
        (widget.decoration as BoxDecoration).color == color,
  );

  testWidgets(
    'the screen becomes a card and drops into the deck before anything switches',
    (tester) async {
      await tester.pumpWidget(app());
      final screen = screenOf(tester);
      final log = <String>[];
      deal(
        tester,
        onCovered: () async {
          log.add('cambio');
          return true;
        },
      );
      await tester.pump();
      expect(screenCard(tester), Offset.zero & screen);
      await to(tester, 130);
      // Se encoge a la vista: ni de golpe ni tan poco que no se note.
      expect(
        screenCard(tester).width,
        inExclusiveRange(screen.width * .82, screen.width * .97),
      );
      // Mientras dura no llegan los toques a lo de debajo.
      await tester.tap(find.text('Debajo'), warnIfMissed: false);
      expect(taps, 0);
      await to(tester, 380);
      // Ya es una carta y va cayendo hacia el mazo.
      expect(
        screenCard(tester).width,
        moreOrLessEquals(screen.width * SpaceDeck.cardScale, epsilon: .5),
      );
      expect(
        screenCard(tester).top,
        inExclusiveRange(screen.height * .3, screen.height * .9),
      );
      await to(tester, SpaceDeck.landsAfter.inMilliseconds - 20);
      expect(log, isEmpty, reason: 'aún se ve la pantalla de antes');
      expect(opacityOver(tester, find.byType(Scaffold)), 1);
      // Al caer va tomando el color de su espacio: llega siendo su carta. (La
      // capa de más afuera: las pantallas tienen la suya para otra cosa.)
      final tint =
          (tester
                      .widget<DecoratedBox>(
                        find
                            .ancestor(
                              of: find.byType(Scaffold),
                              matching: find.byWidgetPredicate(
                                (widget) =>
                                    widget is DecoratedBox &&
                                    widget.position ==
                                        DecorationPosition.foreground,
                              ),
                            )
                            .last,
                      )
                      .decoration
                  as BoxDecoration)
              .color!;
      expect(tint.a, greaterThan(.9));
      expect(tint.withValues(alpha: 1), blue);
      await to(tester, SpaceDeck.landsAfter.inMilliseconds + 20);
      expect(log, ['cambio']);
      // En el mazo es la carta de delante, del color del espacio que se deja;
      // por detrás asoma la de otro. La app ya no se pinta: cambia a escondidas.
      final front = SpaceDeck.front(screen);
      expect(screenCard(tester).top, moreOrLessEquals(front.top, epsilon: .5));
      expect(opacityOver(tester, find.byType(Scaffold)), 0);
      expect(tester.getRect(cardOf(blue)), front);
      await to(tester, 700);
      expect(tester.getRect(cardOf(orange)), SpaceDeck.behind(screen, 1));
      expect(front.top, greaterThan(screen.height * .9), reason: 'solo asoma');
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'the card of the new space jumps out, grows to fill the screen and lifts',
    (tester) async {
      await tester.pumpWidget(app());
      final screen = screenOf(tester);
      final rest = SpaceDeck.hero(screen);
      bool? result;
      unawaited(
        deal(tester, onCovered: () async => true)().then((v) => result = v),
      );
      await tester.pump();
      await to(tester, 480);
      // Primero asoma del mazo, abajo…
      expect(tester.getRect(hero).top, greaterThan(screen.height * .7));
      await to(tester, 560);
      // …y salta al centro: al empezar el salto va de camino…
      expect(
        tester.getRect(hero).center.dy,
        inExclusiveRange(rest.center.dy + 20, screen.height * .8),
      );
      await to(tester, 660);
      // …y se pasa un poco antes de asentarse: llega con impulso.
      expect(tester.getRect(hero).center.dy, lessThan(rest.center.dy - 8));
      await to(tester, SpaceDeck.dealDuration.inMilliseconds + 60);
      // Quieta en el centro, con su icono y su nombre: se alcanza a leer.
      final settled = tester.getRect(hero);
      expect(settled.center.dy, moreOrLessEquals(rest.center.dy, epsilon: 1));
      expect(settled.width, moreOrLessEquals(rest.width, epsilon: 1));
      expect(find.byIcon(Icons.home), findsOneWidget);
      expect(find.bySemanticsLabel('Ahora estás en Casa'), findsNothing);
      expect(opacityOver(tester, find.byType(Scaffold)), 0);

      final opens =
          SpaceDeck.dealDuration.inMilliseconds +
          SpaceDeck.holdDuration.inMilliseconds;
      await to(tester, opens + 60);
      expect(find.bySemanticsLabel('Ahora estás en Casa'), findsOneWidget);
      await to(tester, opens + SpaceDeck.openDuration.inMilliseconds ~/ 2);
      // Crece a la vista: a medio camino ni es la carta ni llena la pantalla.
      expect(
        tester.getRect(hero).width,
        inExclusiveRange(rest.width * 1.05, screen.width * .98),
      );
      expect(opacityOver(tester, find.byType(Scaffold)), 0);
      await to(tester, opens + SpaceDeck.openDuration.inMilliseconds + 40);
      // Ya lo tapa todo: debajo vuelve la app, entera y en su sitio.
      expect(tester.getRect(hero), Offset.zero & screen);
      expect(screenCard(tester), Offset.zero & screen);
      expect(opacityOver(tester, find.byType(Scaffold)), 1);
      await to(
        tester,
        opens +
            SpaceDeck.openDuration.inMilliseconds +
            SpaceDeck.liftDuration.inMilliseconds ~/ 2,
      );
      expect(opacityOver(tester, hero), inExclusiveRange(0, 1));
      expect(result, isNull);
      await tester.pumpAndSettle();
      expect(find.text('Casa'), findsNothing);
      expect(result, isTrue);
      await tester.tap(find.text('Debajo'));
      expect(taps, 1);
      // Repartir no volvió a montar nada de la app.
      expect(born, 1);
    },
  );

  testWidgets('it takes about a second and a half, not an instant', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    var done = false;
    unawaited(
      deal(tester, onCovered: () async => true)().then((_) => done = true),
    );
    await tester.pump();
    await to(tester, 1400);
    expect(done, isFalse);
    await to(tester, 1800);
    expect(done, isTrue);
  });

  testWidgets('the card waits in the middle for as long as the switch takes', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final slow = Completer<bool>();
    deal(tester, onCovered: () => slow.future);
    await tester.pump();
    await to(tester, 5000);
    final rest = SpaceDeck.hero(screenOf(tester));
    expect(
      tester.getRect(hero).center.dy,
      moreOrLessEquals(rest.center.dy, epsilon: 1),
    );
    expect(opacityOver(tester, find.byType(Scaffold)), 0);
    expect(find.bySemanticsLabel('Ahora estás en Casa'), findsNothing);
    slow.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Casa'), findsNothing);
    expect(opacityOver(tester, find.byType(Scaffold)), 1);
  });

  testWidgets(
    'a space that could not be entered: the card goes back and the screen returns',
    (tester) async {
      await tester.pumpWidget(app());
      final screen = screenOf(tester);
      final semantics = tester.ensureSemantics();
      bool? result;
      unawaited(
        deal(
          tester,
          name: 'Negocio',
          onCovered: () async => false,
        )().then((v) => result = v),
      );
      await tester.pump();
      // Nunca se anuncia, ni en el centro ni mientras vuelve: cuadro a cuadro.
      var widest = 0.0, returning = false;
      while (result == null) {
        expect(
          tester
              .widgetList<Semantics>(find.byType(Semantics))
              .map((node) => node.properties.label)
              .where((label) => label?.contains('Negocio') ?? false),
          isEmpty,
          reason: 'a los $elapsed ms',
        );
        final width = screenCard(tester).width;
        // De vuelta, la pantalla se ve crecer otra vez desde la carta.
        if (elapsed > 1000 &&
            width > screen.width * .85 &&
            width < screen.width * .95) {
          returning = true;
        }
        if (elapsed > 1000 && width > widest) widest = width;
        await to(tester, elapsed + 10);
        expect(elapsed, lessThan(3000));
      }
      expect(returning, isTrue);
      expect(result, isTrue);
      await tester.pump();
      expect(screenCard(tester), Offset.zero & screen);
      expect(opacityOver(tester, find.byType(Scaffold)), 1);
      expect(find.text('Negocio'), findsNothing);
      await tester.tap(find.text('Debajo'));
      expect(taps, 1);
      semantics.dispose();
    },
  );

  testWidgets('what is born under the card waits and comes in when it lifts', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    deal(
      tester,
      onCovered: () async {
        rebuild(() => rows = true);
        return true;
      },
    );
    await tester.pump();
    final lifts =
        SpaceDeck.dealDuration.inMilliseconds +
        SpaceDeck.holdDuration.inMilliseconds +
        SpaceDeck.openDuration.inMilliseconds;
    // Nacieron hace mucho más de lo que tarda su entrada, y siguen esperando.
    await to(tester, lifts - 20);
    expect(EntryCurtain.drawn.value, isTrue);
    for (var i = 0; i < 3; i++) {
      expect(opacityOver(tester, find.text('fila $i')), 0);
    }
    await to(tester, lifts + 140);
    expect(EntryCurtain.drawn.value, isFalse);
    // Entran ahora, a la vista, una tras otra.
    expect(opacityOver(tester, find.text('fila 0')), inExclusiveRange(0, 1));
    expect(
      opacityOver(tester, find.text('fila 0')),
      greaterThan(opacityOver(tester, find.text('fila 2'))),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      expect(opacityOver(tester, find.text('fila $i')), 1);
    }
  });

  testWidgets(
    'a switch that fails tells whoever asked, and the screen returns',
    (tester) async {
      await tester.pumpWidget(app());
      Object? error;
      unawaited(
        deal(
          tester,
          onCovered: () async => throw StateError('sin red'),
        )().then((_) {}, onError: (Object e) => error = e),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(error, isStateError);
      expect(find.text('Casa'), findsNothing);
      expect(screenCard(tester), Offset.zero & screenOf(tester));
      expect(opacityOver(tester, find.byType(Scaffold)), 1);
      expect(EntryCurtain.drawn.value, isFalse);
      await tester.tap(find.text('Debajo'));
      expect(taps, 1);
    },
  );

  testWidgets('the name reads on light and on dark colours', (tester) async {
    await tester.pumpWidget(app());
    for (final (color, ink) in [
      (const Color(0xFF1E3F95), Colors.white),
      (const Color(0xFFF7E27A), const Color(0xFF1B1A17)),
    ]) {
      deal(tester, color: color, onCovered: () async => true);
      await tester.pump();
      expect(tester.widget<Text>(find.text('Casa')).style!.color, ink);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a long name fits in the card, also with large text', (
    tester,
  ) async {
    // Un teléfono, con la letra al doble y el icono del tamaño de la app.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(app());
    const name = 'Gastos compartidos de la familia';
    elapsed = 0;
    unawaited(
      playSpaceDeck(
        context,
        color: green,
        name: name,
        icon: const SizedBox.square(dimension: 64),
        onCovered: () async => true,
      ),
    );
    await tester.pump();
    await to(tester, 900);
    expect(tester.takeException(), isNull);
    final card = SpaceDeck.hero(screenOf(tester));
    final text = tester.getRect(find.text(name));
    expect(card.contains(text.topLeft), isTrue);
    expect(card.contains(text.bottomRight), isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('with reduced motion it switches at once, with no deck', (
    tester,
  ) async {
    await tester.pumpWidget(app(still: true));
    var switched = false;
    final played = await playSpaceDeck(
      context,
      color: green,
      name: 'Casa',
      onCovered: () async => switched = true,
    );
    expect(played, isFalse);
    expect(switched, isTrue);
    await tester.pump();
    expect(find.text('Casa'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('without a stage around it switches at once', (tester) async {
    await tester.pumpWidget(app(stage: false));
    var switched = false;
    final played = await playSpaceDeck(
      context,
      color: green,
      name: 'Casa',
      onCovered: () async => switched = true,
    );
    expect(played, isFalse);
    expect(switched, isTrue);
  });

  testWidgets('asked again while it deals, the second just switches', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final log = <String>[];
    deal(
      tester,
      onCovered: () async {
        log.add('primero');
        return true;
      },
    );
    await tester.pump();
    await to(tester, 200);
    final again = await playSpaceDeck(
      context,
      color: orange,
      name: 'Negocio',
      onCovered: () async {
        log.add('segundo');
        return true;
      },
    );
    expect(again, isFalse);
    expect(log, ['segundo']);
    expect(find.text('Negocio'), findsNothing);
    await tester.pumpAndSettle();
    expect(log, ['segundo', 'primero']);
  });

  testWidgets(
    'going away while the switch is still pending uncovers the rest',
    (tester) async {
      await tester.pumpWidget(app());
      // El teléfono sigue preguntando y ya no contestará.
      deal(tester, onCovered: () => Completer<bool>().future);
      await tester.pump();
      await to(tester, 1200);
      expect(EntryCurtain.drawn.value, isTrue);
      await tester.pumpWidget(const SizedBox());
      // Lo que nazca después, en otra pantalla, no se queda esperando.
      expect(EntryCurtain.drawn.value, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the app going away mid-deal leaves nothing behind', (
    tester,
  ) async {
    for (final at in [200, 700]) {
      await tester.pumpWidget(app());
      var switched = false;
      deal(tester, onCovered: () async => switched = true);
      await tester.pump();
      await to(tester, at);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      // Antes de caer al mazo, el cambio ya no ocurre.
      expect(switched, at > SpaceDeck.landsAfter.inMilliseconds);
      expect(EntryCurtain.drawn.value, isFalse);
      expect(tester.takeException(), isNull);
    }
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onBorn, required this.child});
  final VoidCallback onBorn;
  final Widget child;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onBorn();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
