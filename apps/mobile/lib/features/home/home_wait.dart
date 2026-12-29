import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/server_warmup.dart';
import '../../core/mascot/mascot.dart';
import '../../core/motion/motion.dart';
import '../../core/widgets/pisto_loader.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/waking.dart';

/// En qué va la espera que cuenta la tarjeta de Inicio.
enum WaitStage {
  /// Nada que contar.
  none,

  /// El servidor duerme.
  asleep,

  /// Duerme bastante más de lo que suele.
  late,

  /// Contestó: bosteza mientras llegan los datos.
  waking,

  /// Se buscan datos sin que haya dormido: un reintento o una red lenta.
  looking,

  /// Llegó todo; lo dice y se va.
  ready,

  /// No se pudo: no hubo conexión o el servidor falló ([HomeWait.answered]). Se
  /// ve lo último que llegó.
  offline,
}

/// Junta lo que sabe del servidor ([ServerWarmup]) con lo que está haciendo
/// Inicio y decide qué contar y cuándo.
///
/// Vive fuera de la tarjeta porque la barra de abajo también la mira: mientras la
/// tarjeta se ve, no repite el aviso ([onScreen]).
class HomeWait extends ChangeNotifier {
  HomeWait(this.warmup) {
    warmup.addListener(_sync);
    _sync();
  }
  final ServerWarmup warmup;

  static const _yawn = Duration(milliseconds: 1300);
  static const _cheer = Duration(milliseconds: 1700);

  /// Un reintento dura al menos esto: si falla al instante, que se vea que se
  /// intentó.
  static const _search = Duration(milliseconds: 900);

  /// Con el servidor despierto pero la red lenta, cuánto se espera antes de
  /// decir que se ve lo guardado.
  static const _patience = Duration(milliseconds: 2500);

  WaitStage _stage = WaitStage.none;
  WaitStage get stage => _stage;

  /// La tarjeta ocupa su sitio. Entra y sale solo con ella a la vista: así lo que
  /// se está leyendo más abajo no se mueve.
  bool get shown => _shown;
  bool _shown = false;

  /// La tarjeta se está viendo (en Inicio).
  bool get onScreen => _shown && _inSight;

  bool _atTop = true, _inSight = true;
  bool _loading = false, _failed = false, _blocked = false, _covered = false;

  /// Lo último falló, pero el servidor sí contestó: no es la conexión.
  bool get answered => _answered && !warmup.sleeping;
  bool _answered = false;
  bool _retrying = false;

  /// Ya pasó el tiempo que le toca a la etapa actual.
  bool _due = false, _impatient = false, _disposed = false;
  Timer? _stageTimer, _patienceTimer, _tick;

  /// Cuánto va y cuánto falta, para la barra y el texto.
  double? get progress => switch (_stage) {
    WaitStage.asleep || WaitStage.late => warmup.progress,
    WaitStage.waking => .96,
    WaitStage.ready => 1,
    WaitStage.offline => 0,
    WaitStage.looking || WaitStage.none => null,
  };

  /// Lo que está haciendo Inicio: si carga, si lo último falló ([answered]: con
  /// un error del servidor) y si lo que se ve es la copia guardada. [blocked]:
  /// muestra su propio error, sin sitio para la tarjeta.
  void home({
    required bool loading,
    required bool failed,
    required bool saved,
    bool answered = false,
    bool blocked = false,
  }) {
    _loading = loading;
    _failed = failed;
    _answered = answered;
    _blocked = blocked;
    if (loading && saved) {
      _patienceTimer ??= Timer(_patience, () {
        _impatient = true;
        _sync();
      });
    } else {
      _patienceTimer?.cancel();
      _patienceTimer = null;
      _impatient = false;
    }
    _sync();
  }

  /// La espera se está contando a pantalla completa, encima de Inicio: la
  /// tarjeta no la repite. Al descubrirse con el servidor aún dormido (se pidió
  /// ver lo guardado) la cuenta ella; si ya contestó, no hay nada que contar.
  void covered(bool on) {
    if (_covered == on) return;
    _covered = on;
    if (!on) {
      _patienceTimer?.cancel();
      _patienceTimer = null;
      _impatient = false;
    }
    _sync();
  }

  /// Cuánto se bajó por la lista de Inicio.
  void scrolled(double offset) {
    final top = offset < 24, seen = offset < 120;
    if (top == _atTop && seen == _inSight) return;
    _atTop = top;
    _inSight = seen;
    _sync();
  }

  /// La persona pidió reintentar.
  void retry() {
    _retrying = true;
    warmup.knock();
    _sync();
  }

  WaitStage _next() {
    if (_blocked || _covered) return WaitStage.none;
    if (_retrying && !(_stage == WaitStage.looking && _due)) {
      return WaitStage.looking;
    }
    if (warmup.sleeping) {
      return warmup.offline
          ? WaitStage.offline
          : warmup.late
          ? WaitStage.late
          : WaitStage.asleep;
    }
    if (_failed) return WaitStage.offline;
    return switch (_stage) {
      WaitStage.asleep || WaitStage.late => WaitStage.waking,
      WaitStage.offline => _loading ? WaitStage.looking : WaitStage.waking,
      WaitStage.waking ||
      WaitStage.looking => _loading || !_due ? _stage : WaitStage.ready,
      // Se despide a la vista; si nunca llegó a verse, no hace falta.
      WaitStage.ready =>
        _due && (_inSight || !_shown) ? WaitStage.none : WaitStage.ready,
      WaitStage.none => _impatient ? WaitStage.looking : WaitStage.none,
    };
  }

  void _sync() {
    if (_disposed) return;
    final next = _next();
    if (next != _stage) {
      _stage = next;
      _due = false;
      _stageTimer?.cancel();
      final time = switch (next) {
        WaitStage.waking => _yawn,
        WaitStage.looking => _search,
        WaitStage.ready => _cheer,
        _ => null,
      };
      _stageTimer = time == null
          ? null
          : Timer(time, () {
              _due = true;
              _sync();
            });
    }
    if (_stage != WaitStage.looking || _due) _retrying = false;
    if (_stage == WaitStage.none) {
      _shown = false;
    } else if (_atTop) {
      _shown = true;
    }
    // Cada segundo cambia cuánto falta.
    final counting = _stage == WaitStage.asleep || _stage == WaitStage.late;
    if (counting) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        _sync();
        notifyListeners();
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
    final now = (_stage, _shown, onScreen);
    if (now == _told) return;
    _told = now;
    _notify();
  }

  /// Lo último que se avisó.
  (WaitStage, bool, bool) _told = (WaitStage.none, false, false);

  /// Inicio puede avisar mientras se construye: entonces se espera al cuadro.
  void _notify() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    scheduler.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    warmup.removeListener(_sync);
    _stageTimer?.cancel();
    _patienceTimer?.cancel();
    _tick?.cancel();
    super.dispose();
  }
}

/// La espera, arriba de todo en Inicio: la mascota duerme echada sobre la barra
/// de avance mientras el servidor despierta; cuando contesta bosteza, brinca y la
/// tarjeta se pliega. Dice cuánto falta, deja jugar y recuerda lo que se pidió
/// abrir. Sin conexión, lo dice y ofrece reintentar.
class HomeWaitCard extends StatelessWidget {
  const HomeWaitCard({
    super.key,
    required this.wait,
    required this.onRetry,
    this.onPlay,
    this.queued,
    this.onDropQueued,
    this.account,
  });
  final HomeWait wait;
  final VoidCallback onRetry;
  final VoidCallback? onPlay;

  /// Lo que se abrirá al despertar: «te llevo a Movimientos».
  final String? queued;
  final VoidCallback? onDropQueued;

  /// El color de la cuenta de delante: lo toma la barra de avance.
  final Color? account;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([wait, MascotStore.instance]),
    builder: (context, _) => _Fold(
      open: wait.shown,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: _card(context),
      ),
    ),
  );

  Widget _card(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stage = wait.stage;
    final fill = theme.brightness == Brightness.dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;
    final tone = account == null
        ? scheme.onSurface
        : navTone(account!, bar: fill, ink: scheme.onSurface);
    final (title, detail, pose) = switch (stage) {
      WaitStage.asleep || WaitStage.none => (
        WakingText.asleep,
        WakingText.left(wait.warmup.remaining),
        MascotPose.sleep,
      ),
      WaitStage.late => (
        WakingText.late,
        WakingText.lateDetail,
        MascotPose.sleep,
      ),
      WaitStage.waking => (
        WakingText.awake,
        WakingText.fetching,
        MascotPose.yawn,
      ),
      WaitStage.looking => (
        WakingText.fetching,
        'Ves lo último que guardamos',
        MascotPose.search,
      ),
      WaitStage.ready => ('¡Listo!', 'Todo está al día', MascotPose.celebrate),
      WaitStage.offline => (
        wait.answered ? WakingText.failed : WakingText.offline,
        'Ves lo último que guardamos',
        MascotPose.offline,
      ),
    };
    final waiting =
        stage == WaitStage.asleep ||
        stage == WaitStage.late ||
        stage == WaitStage.offline;
    final asked = waiting ? queued : null;
    final heading = Semantics(
      liveRegion: true,
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 19,
          height: 1.16,
          fontWeight: FontWeight.w800,
          letterSpacing: -.2,
        ),
      ),
    );
    final note = asked == null
        ? Text(
            detail,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13.5,
              height: 1.26,
              fontWeight: FontWeight.w500,
              color: scheme.onSurfaceVariant,
            ),
          )
        : _Asked(
            text: WakingText.queued(asked, offline: stage == WaitStage.offline),
            onDrop: onDropQueued,
          );
    final button = _button(context, stage);
    final bar = AnimatedOpacity(
      opacity: stage == WaitStage.offline ? 0 : 1,
      duration: motionDuration(context, PistoMotion.standard),
      child: WaitBar(value: wait.progress, color: tone),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        child: LayoutBuilder(
          builder: (context, box) {
            // Con la letra muy grande el texto baja y ocupa todo el ancho.
            final stacked = MediaQuery.textScalerOf(context).scale(16) > 21;
            final kind = MascotStore.instance.kind;
            // Echada es ancha y baja; de pie, más angosta y más alta.
            final lying =
                pose == MascotPose.sleep &&
                (kind == null || kind == MascotKind.bony);
            final room = stacked
                ? 96.0
                : (box.maxWidth * .42).clamp(104.0, 136.0);
            final art = _Art(
              stage: stage,
              pose: pose,
              width: kind == null ? 48 : room,
              size: lying ? room : room * .86,
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      art,
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: heading,
                        ),
                      ),
                    ],
                  ),
                  bar,
                  const SizedBox(height: 10),
                  note,
                  if (button != null)
                    Align(alignment: Alignment.centerRight, child: button),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    art,
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Smooth(
                        // El alto no cambia de una etapa a otra: la lista de
                        // abajo solo se mueve cuando la tarjeta entra, cuando se
                        // va y cuando se le pide algo.
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 114),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            // Sin botón, las dos líneas quedan a media altura.
                            mainAxisAlignment: button == null
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              heading,
                              const SizedBox(height: 4),
                              note,
                              if (button != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: button,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                bar,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget? _button(BuildContext context, WaitStage stage) {
    if (stage == WaitStage.offline) {
      return FilledButton(
        onPressed: onRetry,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          textStyle: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontSize: 14.5),
        ),
        child: const Text('Reintentar'),
      );
    }
    final play = onPlay;
    if (play == null) return null;
    if (stage != WaitStage.asleep && stage != WaitStage.late) return null;
    return PlayWhileWaiting(onPressed: play);
  }
}

/// La mascota echada sobre la barra (o el indicador de siempre, sin mascota).
class _Art extends StatelessWidget {
  const _Art({
    required this.stage,
    required this.pose,
    required this.width,
    required this.size,
  });
  final WaitStage stage;
  final MascotPose pose;
  final double width, size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (MascotStore.instance.kind == null) {
      return SizedBox(
        width: width,
        height: 72,
        child: Center(
          child: switch (stage) {
            WaitStage.offline => Icon(
              LucideIcons.cloudOff,
              size: 32,
              color: scheme.onSurfaceVariant,
            ),
            WaitStage.ready => Icon(
              LucideIcons.circleCheckBig,
              size: 32,
              color: scheme.onSurface,
            ),
            _ => PistoLoader(size: 40, color: scheme.onSurface),
          },
        ),
      );
    }
    return SizedBox(
      width: width,
      // El dibujo es más alto que su hueco: lo de arriba es aire.
      height: 84,
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minWidth: 0,
        minHeight: 0,
        maxWidth: size,
        maxHeight: size,
        child: Transform.translate(
          // Las patas quedan justo sobre la barra.
          offset: Offset(0, size * .03),
          child: PistoMascot(pose: pose, size: size, loop: true),
        ),
      ),
    );
  }
}

/// Lo que se pidió abrir, con una × para dejarlo.
class _Asked extends StatelessWidget {
  const _Asked({required this.text, this.onDrop});
  final String text;
  final VoidCallback? onDrop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drop = onDrop;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13.5,
                height: 1.26,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (drop != null) DropQueued(onPressed: drop),
      ],
    );
  }
}

/// Crece sin saltos cuando el texto ocupa otra línea.
class _Smooth extends StatelessWidget {
  const _Smooth({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => reduceMotion(context)
      ? child
      : AnimatedSize(
          duration: PistoMotion.standard,
          curve: PistoMotion.curve,
          alignment: Alignment.topLeft,
          child: child,
        );
}

/// Se pliega y se despliega empujando lo de abajo. Al cerrarse conserva lo último
/// que mostró.
class _Fold extends StatefulWidget {
  const _Fold({required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: widget.open ? 1 : 0,
  );
  late Widget _last = widget.child;

  @override
  void didUpdateWidget(_Fold old) {
    super.didUpdateWidget(old);
    if (widget.open) _last = widget.child;
    if (widget.open == old.open) return;
    if (reduceMotion(context)) {
      _controller.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: _last,
    builder: (context, child) {
      final value = _controller.value;
      if (value == 0) return const SizedBox(width: double.infinity);
      final opening = _controller.status != AnimationStatus.reverse;
      final size = opening
          ? PistoMotion.curve.transform(value)
          : Curves.easeInOutCubic.transform(value);
      return ClipRect(
        clipBehavior: value == 1 ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: size,
          child: Opacity(
            opacity: Interval(
              opening ? .2 : .35,
              1,
              curve: Curves.easeOut,
            ).transform(value),
            child: IgnorePointer(ignoring: !widget.open, child: child),
          ),
        ),
      );
    },
  );
}
