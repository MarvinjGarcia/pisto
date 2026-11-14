import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../motion/motion.dart';
import 'pisto_logo.dart';

/// Brand entry, not a timer that delays navigation. Disposing this widget as
/// soon as data arrives immediately ends the animation. No network work here.
class PistoBrandIntro extends StatefulWidget {
  const PistoBrandIntro({super.key, this.loading = true});
  final bool loading;
  @override
  State<PistoBrandIntro> createState() => _PistoBrandIntroState();
}

class _PistoBrandIntroState extends State<PistoBrandIntro>
    with TickerProviderStateMixin {
  late final _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  bool _started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _entry.stop();
      _entry.value = 1;
      _pulse.stop();
      _pulse.value = 0;
    } else {
      if (!_started) _entry.forward();
      if (widget.loading && !_pulse.isAnimating) _pulse.repeat();
    }
    _started = true;
  }

  @override
  void didUpdateWidget(covariant PistoBrandIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.loading) _pulse.stop();
    if (widget.loading && !reduceMotion(context) && !_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _entry.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dressed = theme.extension<PistoBrandSeason>()?.id != null;
    return AnimatedBuilder(
      animation: Listenable.merge([_entry, _pulse]),
      builder: (context, _) {
        final entrance = Curves.easeOutCubic.transform(_entry.value);
        final reveal = const Interval(
          .18,
          .8,
          curve: Curves.easeOut,
        ).transform(_entry.value);
        final pulse = widget.loading && !reduceMotion(context)
            ? (1 - math.cos(_pulse.value * math.pi * 2)) / 2
            : 0.0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: entrance,
              child: Transform.scale(
                scale: (.90 + .10 * entrance) * (1 + .025 * pulse),
                child: ExcludeSemantics(
                  child: Container(
                    width: 124,
                    height: 124,
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(36),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: .5),
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const PistoLogo(
                          isotype: true,
                          height: 72,
                          seasonal: true,
                        ),
                        // El punto de acción sobra si la p ya va vestida.
                        if (!dressed)
                          Positioned(
                            right: 15,
                            top: 15,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: colors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Opacity(
              opacity: reveal,
              child: Transform.translate(
                offset: Offset(0, 8 * (1 - reveal)),
                child: Column(
                  children: [
                    const PistoLogo(height: 36),
                    const SizedBox(height: 12),
                    Text(
                      'Tu dinero, más claro',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.loading) ...[
              const SizedBox(height: 32),
              ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (index) {
                    final opacity = reduceMotion(context)
                        ? .5
                        : .3 +
                              .7 *
                                  (1 +
                                      math.sin(
                                        _pulse.value * math.pi * 2 - index * .8,
                                      )) /
                                  2;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: colors.onSurface.withValues(alpha: opacity),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class PistoLoadingView extends StatefulWidget {
  const PistoLoadingView({super.key, this.slow = false});
  final bool slow;
  @override
  State<PistoLoadingView> createState() => _PistoLoadingViewState();
}

class _PistoLoadingViewState extends State<PistoLoadingView> {
  bool _slow = false;
  Timer? _notice;
  @override
  void initState() {
    super.initState();
    _notice = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _notice?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PistoBrandIntro(),
                const SizedBox(height: 24),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: Semantics(
                    key: ValueKey(widget.slow || _slow),
                    liveRegion: true,
                    child: Column(
                      children: [
                        Text(
                          (widget.slow || _slow)
                              ? 'Despertando el servidor…'
                              : 'Preparando tu espacio…',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (widget.slow || _slow) ...[
                          const SizedBox(height: 8),
                          Text(
                            'La primera conexión puede tardar hasta un minuto y medio. Puedes dejar Pisto abierto.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: SizedBox(
                    width: 180,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      value: reduceMotion(context) ? .45 : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
