import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'motion.dart';
import 'staggered_entry.dart';

/// La baraja del cambio de espacio. Lo que hay en pantalla se encoge hasta ser
/// una carta y cae al mazo de abajo, donde asoman las de los demás espacios
/// ([deck]: primero la del que se deja). Del mazo salta la carta del espacio al
/// que se va, con su [color], su [icon] y su [name]; con la pantalla ya en el
/// mazo corre [onCovered], que es donde de verdad se cambia de espacio. Si se
/// entró, la carta crece hasta llenar la pantalla y se retira sobre el espacio
/// nuevo, cuyo contenido entra entonces; si no, vuelve al mazo y la pantalla
/// de antes sube a su sitio.
///
/// Mientras dura no llegan toques a la app. Con «reducir animaciones», o sin un
/// [SpaceDeckStage] alrededor, no hay baraja: solo se llama a [onCovered] y
/// devuelve `false` (quien llama avisa del cambio de otra forma).
Future<bool> playSpaceDeck(
  BuildContext context, {
  required Color color,
  required String name,
  required Future<bool> Function() onCovered,
  Widget? icon,
  List<Color> deck = const [],
}) async {
  final stage = SpaceDeckStage.maybeOf(context);
  if (stage == null || stage.dealing || reduceMotion(context)) {
    await onCovered();
    return false;
  }
  return stage._play(
    _Dealt(color: color, name: name, icon: icon, deck: deck),
    onCovered,
  );
}

/// Los tiempos y los sitios de la baraja ([playSpaceDeck]).
abstract final class SpaceDeck {
  /// La pantalla cae al mazo y la carta nueva salta al centro.
  static const dealDuration = Duration(milliseconds: 820);

  /// Lo mínimo que la carta se queda quieta en el centro: el nombre se lee.
  static const holdDuration = Duration(milliseconds: 100);

  /// La carta crece hasta llenar la pantalla.
  static const openDuration = Duration(milliseconds: 380);

  /// La carta se retira sobre el espacio nuevo.
  static const liftDuration = Duration(milliseconds: 320);

  /// Si no se pudo entrar: todo vuelve por donde vino.
  static const backDuration = Duration(milliseconds: 560);

  /// Lo que tarda la pantalla en estar en el mazo; hasta entonces no se cambia
  /// de espacio.
  static const landsAfter = Duration(milliseconds: 520);

  /// La pantalla, hecha carta.
  static const cardScale = .8;
  static const cardRadius = 32.0;

  /// Cuánto asoma del mazo la carta de delante, en altos de pantalla, y
  /// cuánto más cada una de las de detrás.
  static const peek = .07, peekStep = .035;

  /// Dónde queda la pantalla cuando ya es la carta de delante del mazo.
  static Rect front(Size screen) => Rect.fromLTWH(
    screen.width * (1 - cardScale) / 2,
    screen.height * (1 - peek),
    screen.width * cardScale,
    screen.height * cardScale,
  );

  /// Dónde asoma la carta número [place] por detrás de la de delante.
  static Rect behind(Size screen, int place) {
    final width = screen.width * (cardScale - .1 * place);
    return Rect.fromLTWH(
      (screen.width - width) / 2,
      screen.height * (1 - peek - peekStep * place),
      width,
      screen.height * .4,
    );
  }

  /// Dónde se queda la carta del espacio nuevo antes de crecer.
  static Rect hero(Size screen) {
    final width = math.min(screen.width * .78, 340.0);
    return Rect.fromCenter(
      center: Offset(screen.width / 2, screen.height * .44),
      width: width,
      height: width / 1.6,
    );
  }

  static double _at(int from, int to, Curve curve, double deal) => Interval(
    from / dealDuration.inMilliseconds,
    to / dealDuration.inMilliseconds,
    curve: curve,
  ).transform(deal);
}

class _Dealt {
  const _Dealt({
    required this.color,
    required this.name,
    required this.icon,
    required this.deck,
  });
  final Color color;
  final String name;
  final Widget? icon;
  final List<Color> deck;
}

/// El escenario de la baraja: va alrededor de la app entera (del navegador),
/// porque lo que se hace carta es todo lo que hay en pantalla, también una hoja
/// que se esté cerrando. Sin baraja en marcha no pinta nada ni cambia nada.
class SpaceDeckStage extends StatefulWidget {
  const SpaceDeckStage({super.key, required this.child});
  final Widget child;

  static SpaceDeckStageState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<SpaceDeckStageState>();

  @override
  State<SpaceDeckStage> createState() => SpaceDeckStageState();
}

class SpaceDeckStageState extends State<SpaceDeckStage>
    with TickerProviderStateMixin {
  late final _deal = AnimationController(
    vsync: this,
    duration: SpaceDeck.dealDuration,
    reverseDuration: SpaceDeck.backDuration,
  );
  late final _hold = AnimationController(
    vsync: this,
    duration: SpaceDeck.holdDuration,
  );
  late final _open = AnimationController(
    vsync: this,
    duration: SpaceDeck.openDuration,
  );
  late final _lift = AnimationController(
    vsync: this,
    duration: SpaceDeck.liftDuration,
  );
  final _arrived = ValueNotifier(false);

  /// Lo que se está repartiendo; nulo si no hay baraja en marcha.
  _Dealt? _dealt;

  /// ¿Hay una baraja en marcha?
  bool get dealing => _dealt != null;

  /// La carta ya tapa toda la pantalla: debajo vuelve a estar la app.
  bool _revealed = false;

  static final _landed =
      SpaceDeck.landsAfter.inMilliseconds /
      SpaceDeck.dealDuration.inMilliseconds;

  Future<bool> _play(_Dealt dealt, Future<bool> Function() onCovered) async {
    setState(() {
      _dealt = dealt;
      _revealed = false;
    });
    _arrived.value = false;
    try {
      await _deal.animateTo(_landed, duration: SpaceDeck.landsAfter).orCancel;
      // La pantalla ya es una carta del mazo: debajo se cambia de espacio, y
      // lo que nazca espera a que se destape para entrar.
      EntryCurtain.drawn.value = true;
      // El cambio y la carta van a la vez: se espera al que tarde más.
      final (arrived, _) = await (onCovered(), _settle()).wait;
      if (!mounted) return true;
      if (arrived) {
        _arrived.value = true;
        await _open.forward().orCancel;
        if (!mounted) return true;
        setState(() => _revealed = true);
        EntryCurtain.drawn.value = false;
        await _lift.forward().orCancel;
      } else {
        // No se entró: la carta vuelve al mazo y la pantalla, a su sitio.
        EntryCurtain.drawn.value = false;
        await _deal.reverse().orCancel;
      }
      return true;
    } on TickerCanceled {
      // La app se fue a mitad: no queda nada que mostrar.
      return true;
    } on ParallelWaitError<dynamic, dynamic> catch (error) {
      final (AsyncError? change, _) =
          error.errors as (AsyncError?, AsyncError?);
      // Si solo se pararon los relojes, la app se fue a mitad; si falló el
      // cambio, que lo sepa quien lo pidió.
      if (change == null) return true;
      Error.throwWithStackTrace(change.error, change.stackTrace);
    } finally {
      EntryCurtain.drawn.value = false;
      if (mounted) {
        setState(() {
          _dealt = null;
          _revealed = false;
        });
        _deal.value = 0;
        _hold.value = 0;
        _open.value = 0;
        _lift.value = 0;
      }
    }
  }

  Future<void> _settle() async {
    await _deal.forward().orCancel;
    await _hold.forward().orCancel;
  }

  @override
  void dispose() {
    if (_dealt != null) EntryCurtain.drawn.value = false;
    _deal.dispose();
    _hold.dispose();
    _open.dispose();
    _lift.dispose();
    _arrived.dispose();
    super.dispose();
  }

  /// La app, que mientras se reparte es una carta. Siempre con la misma forma:
  /// empezar o acabar una baraja no vuelve a montar nada de lo de dentro.
  Widget _screen(Color paper) {
    final dealt = _dealt;
    final leaving = dealt == null || dealt.deck.isEmpty
        ? Theme.of(context).colorScheme.surfaceContainerHighest
        : dealt.deck.first;
    return AnimatedBuilder(
      animation: _deal,
      child: ColoredBox(color: paper, child: widget.child),
      builder: (context, child) {
        final deal = dealt == null || _revealed ? 0.0 : _deal.value;
        final shrink = SpaceDeck._at(0, 260, Curves.easeInOutCubic, deal);
        final drop = SpaceDeck._at(
          180,
          SpaceDeck.landsAfter.inMilliseconds,
          Curves.easeInOutCubic,
          deal,
        );
        // Al caer toma el color de su espacio: llega al mazo siendo su carta.
        final tint = SpaceDeck._at(340, 500, Curves.easeIn, deal);
        return FractionalTranslation(
          // Baja hasta que solo asoma su borde de arriba.
          translation: Offset(
            0,
            (.5 + SpaceDeck.cardScale / 2 - SpaceDeck.peek) * drop,
          ),
          child: Transform.scale(
            scale: 1 - (1 - SpaceDeck.cardScale) * shrink,
            child: Opacity(
              // En el mazo ya la pinta la carta de delante.
              opacity: deal >= _landed ? 0 : 1,
              child: ClipRRect(
                clipBehavior: shrink == 0 ? Clip.none : Clip.antiAlias,
                borderRadius: BorderRadius.circular(
                  SpaceDeck.cardRadius * shrink / SpaceDeck.cardScale,
                ),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: tint == 0
                      ? const BoxDecoration()
                      : BoxDecoration(color: leaving.withValues(alpha: tint)),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dealt = _dealt;
    final paper = Theme.of(context).scaffoldBackgroundColor;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget cards({required bool front}) => _DeckCards(
      dealt: dealt!,
      front: front,
      landed: _landed,
      deal: _deal,
      open: _open,
      lift: _lift,
      arrived: _arrived,
    );
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.topLeft,
      children: [
        if (dealt != null) ...[
          // La mesa: un tono más hondo que el papel de la app.
          ColoredBox(
            color: Color.alphaBlend(
              Colors.black.withValues(alpha: dark ? .45 : .12),
              paper,
            ),
          ),
          // Hasta que la pantalla cae, las cartas quedan por detrás de ella.
          cards(front: false),
        ],
        KeyedSubtree(key: const ValueKey('app'), child: _screen(paper)),
        if (dealt != null) ...[cards(front: true), const AbsorbPointer()],
      ],
    );
  }
}

/// Las cartas de la baraja: las del mazo y la del espacio nuevo. Van en dos
/// capas, una por detrás de la pantalla y otra por delante; cada una pinta solo
/// mientras le toca ([front]).
class _DeckCards extends StatelessWidget {
  const _DeckCards({
    required this.dealt,
    required this.front,
    required this.landed,
    required this.deal,
    required this.open,
    required this.lift,
    required this.arrived,
  });
  final _Dealt dealt;
  final bool front;
  final double landed;
  final Animation<double> deal, open, lift;
  final ValueListenable<bool> arrived;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final screen = constraints.biggest;
      return AnimatedBuilder(
        animation: Listenable.merge([deal, open, lift]),
        builder: (context, _) {
          final down = deal.value >= landed;
          if (down != front) return const SizedBox.shrink();
          final opening = PistoMotion.travel.transform(open.value);
          // Al crecer la carta, el mazo se hunde por donde salió.
          final sink = Curves.easeIn.transform(
            const Interval(0, .7).transform(open.value),
          );
          final behind = [
            for (var place = dealt.deck.length - 1; place >= 1; place--)
              _card(
                SpaceDeck.behind(screen, place),
                dealt.deck[place],
                screen,
                hidden: math.max(
                  sink,
                  1 -
                      SpaceDeck._at(
                        80 + 40 * place,
                        420 + 40 * place,
                        Curves.easeOutBack,
                        deal.value,
                      ),
                ),
              ),
            if (down && dealt.deck.isNotEmpty)
              _card(
                SpaceDeck.front(screen),
                dealt.deck.first,
                screen,
                hidden: sink,
              ),
          ];
          final hero = _hero(context, screen, opening);
          return Stack(
            clipBehavior: Clip.hardEdge,
            // La carta nueva sale de detrás del mazo; al crecer, lo tapa.
            children: open.value == 0 ? [hero, ...behind] : [...behind, hero],
          );
        },
      );
    },
  );

  /// Una carta del mazo; [hidden] la baja hasta sacarla por el borde.
  Widget _card(Rect rest, Color color, Size screen, {required double hidden}) =>
      Positioned.fromRect(
        rect: rest.translate(0, (screen.height - rest.top + 24) * hidden),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(SpaceDeck.cardRadius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2E000000),
                blurRadius: 14,
                offset: Offset(0, -3),
              ),
            ],
          ),
        ),
      );

  Widget _hero(BuildContext context, Size screen, double opening) {
    final rest = SpaceDeck.hero(screen);
    // Primero asoma por detrás del mazo; luego salta al centro.
    final rise = SpaceDeck._at(140, 480, Curves.easeOutBack, deal.value);
    final jump = SpaceDeck._at(
      500,
      SpaceDeck.dealDuration.inMilliseconds,
      Curves.easeOutBack,
      deal.value,
    );
    const small = .86;
    final inDeck =
        screen.height *
            (1 -
                SpaceDeck.peek -
                SpaceDeck.peekStep * dealt.deck.length -
                .05) +
        rest.height * small / 2;
    final below = screen.height + rest.height / 2 + 24;
    final y = lerpDouble(
      lerpDouble(below, inDeck, rise),
      rest.center.dy,
      jump,
    )!;
    final rect = Rect.lerp(
      rest.shift(Offset(0, y - rest.center.dy)),
      Offset.zero & screen,
      opening,
    )!;
    final dark =
        ThemeData.estimateBrightnessForColor(dealt.color) == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xFF1B1A17);
    return Positioned.fromRect(
      rect: rect,
      child: Opacity(
        opacity: 1 - Curves.easeOut.transform(lift.value),
        child: Transform.scale(
          scale: lerpDouble(small, 1, jump)!,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dealt.color,
              borderRadius: BorderRadius.circular(24 * (1 - opening)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .22 * (1 - opening)),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: arrived,
              // Hasta estar dentro no se anuncia: entrar puede fallar, si el
              // espacio está protegido.
              builder: (context, arrived, child) => Semantics(
                liveRegion: true,
                label: arrived ? 'Ahora estás en ${dealt.name}' : '',
                child: child,
              ),
              child: ExcludeSemantics(
                // El nombre se va antes que el color: no se queda flotando
                // sobre lo que llega.
                child: Opacity(
                  opacity:
                      1 -
                      const Interval(
                        0,
                        .45,
                        curve: Curves.easeOut,
                      ).transform(lift.value),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: rest.width - 40,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (dealt.icon != null) ...[
                                dealt.icon!,
                                const SizedBox(height: 10),
                              ],
                              Text(
                                dealt.name,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      color: ink,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
