import 'package:flutter/material.dart';

import '../brand/pisto_logo.dart';
import '../mascot/mascot.dart';
import '../theme/semantic_colors.dart';
import 'motion.dart';

/// Celebración breve y discreta de un hito (el primer movimiento): una tarjeta
/// con el isotipo que aparece con un pequeño rebote y un aro que se expande, y
/// se va sola a los dos segundos. No bloquea toques ni exige cerrarla.
///
/// Con «reducir animaciones» la tarjeta aparece y desaparece sin movimiento. Es
/// un aviso accesible (región viva) con el mismo texto.
///
/// Si ya hay una en pantalla, la nueva espera su turno: nunca se enciman. La
/// mascota elegida hace [pose]; sin mascota se ve el isotipo.
void showCelebration(
  BuildContext context, {
  required String title,
  String? message,
  MascotPose pose = MascotPose.celebrate,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Celebration(
      title: title,
      message: message,
      pose: pose,
      onDone: () {
        entry.remove();
        _release(entry);
      },
      onGone: () => _release(entry),
    ),
  );
  void show() {
    if (!overlay.mounted) {
      if (_waiting.isNotEmpty) _waiting.removeAt(0)();
      return;
    }
    _current = entry;
    overlay.insert(entry);
  }

  if (_current != null) {
    _waiting.add(show);
  } else {
    show();
  }
}

OverlayEntry? _current;
final _waiting = <VoidCallback>[];

/// La que estaba en pantalla terminó (o se desmontó): pasa la siguiente.
void _release(OverlayEntry entry) {
  if (_current != entry) return;
  _current = null;
  if (_waiting.isNotEmpty) _waiting.removeAt(0)();
}

/// Solo para pruebas: olvida las celebraciones en curso y en espera.
@visibleForTesting
void resetCelebrations() {
  _current = null;
  _waiting.clear();
}

class _Celebration extends StatefulWidget {
  const _Celebration({
    required this.title,
    required this.message,
    required this.pose,
    required this.onDone,
    required this.onGone,
  });

  /// Se desmontó sin terminar (se cerró la app, cambió la pantalla raíz).
  final VoidCallback onGone;
  final String title;
  final String? message;
  final MascotPose pose;
  final VoidCallback onDone;
  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _controller.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    // Si se desmonta antes de terminar, que no trabe a las que esperan.
    if (!_controller.isCompleted) widget.onGone();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final still = reduceMotion(context);
    final colors = PistoColors.of(context);
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: const Alignment(0, -.25),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final t = _controller.value;
              // Entrada rápida (0–18 %), pausa y salida (85–100 %).
              final enter = still
                  ? 1.0
                  : Curves.easeOutBack.transform((t / .18).clamp(0, 1));
              final fade = t > .85
                  ? (1 - (t - .85) / .15).clamp(0.0, 1.0)
                  : 1.0;
              final ring = still ? 0.0 : ((t - .05) / .5).clamp(0.0, 1.0);
              return Opacity(
                opacity: still ? (t < 1 ? 1 : 0) : fade,
                child: Transform.scale(
                  scale: .86 + .14 * enter,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      if (ring > 0 && ring < 1)
                        Positioned.fill(
                          child: Transform.scale(
                            scale: 1 + .5 * ring,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: .6 * (1 - ring),
                                  ),
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      child!,
                    ],
                  ),
                ),
              );
            },
            child: Semantics(
              liveRegion: true,
              container: true,
              label: [widget.title, ?widget.message].join('. '),
              child: Material(
                color: theme.colorScheme.surfaceContainerLowest,
                elevation: 6,
                shadowColor: Colors.black45,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 280),
                  padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.line),
                  ),
                  child: ExcludeSemantics(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // La mascota salta; sin mascota, el isotipo.
                        if (MascotStore.instance.kind == null)
                          const PistoLogo(
                            height: 54,
                            isotype: true,
                            seasonal: true,
                          )
                        else
                          PistoMascot(pose: widget.pose, size: 96),
                        const SizedBox(height: 14),
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (widget.message != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.message!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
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
