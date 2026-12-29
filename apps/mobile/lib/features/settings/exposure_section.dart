import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/recents_cover.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/brand/pisto_logo.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/whole_words.dart';
import 'group_title.dart';
import '../../core/widgets/pressable.dart';

/// «Qué se ve sin querer»: Pisto en las apps recientes, los saldos y el importe de
/// cada movimiento. Cada opción es una pantallita que enseña lo que se ve ahora;
/// al tocarla se tapa ahí mismo.
class ExposureSection extends StatelessWidget {
  const ExposureSection({super.key, this.recents, this.protection});
  final RecentsCover? recents;

  /// Para saber cómo se llama este espacio y cuáles más hay.
  final WorkspaceProtection? protection;

  @override
  Widget build(BuildContext context) {
    final privacy = PrivacyScope.of(context);
    final recents = this.recents;
    final space = protection?.spaces[protection?.active];
    final options = [
      if (recents != null)
        _Option(
          label: 'Recientes',
          semantics: 'Tapar Pisto en las apps recientes',
          hidden: recents.covered,
          state: recents.required
              ? 'Va con el bloqueo'
              : recents.chosen
              ? 'Tapada'
              : recents.covered
              ? 'Tapada aquí'
              : 'Se ve',
          screen: _RecentApps(covered: recents.covered),
          // Con el bloqueo va incluida: no hay nada que elegir.
          onTap: recents.required
              ? null
              : () => recents.choose(!recents.chosen),
        ),
      if (privacy.enabled) ...[
        _Option(
          label: 'Saldos',
          semantics: 'Ocultar saldos y totales',
          hidden: privacy.hideTotals,
          state: privacy.hideTotals ? 'Ocultos' : 'Se ven',
          screen: _Amounts([('Saldo', 'L 12,450')], hidden: privacy.hideTotals),
          onTap: privacy.toggleTotals,
        ),
        _Option(
          label: 'Importes',
          semantics: 'Ocultar el importe de cada movimiento',
          hidden: privacy.hideAmounts,
          state: privacy.hideAmounts ? 'Ocultos' : 'Se ven',
          screen: _Amounts([
            ('Súper', '−L 450'),
            ('Luz', '−L 900'),
          ], hidden: privacy.hideAmounts),
          onTap: () => privacy.setHideAmounts(!privacy.hideAmounts),
        ),
      ],
    ];
    if (options.isEmpty) return const SizedBox.shrink();
    final notes = [
      if (recents != null &&
          recents.covered &&
          !recents.required &&
          !recents.chosen)
        '«Recientes» se tapa sola mientras estés en '
            '${space == null ? 'este espacio' : '«$space»'}, que está protegido.',
      if (recents?.blocksScreenshots ?? false)
        'En este teléfono, taparla también impide hacer capturas de pantalla.',
      if (privacy.enabled)
        '«Saldos» es el ojo de la Billetera. Saldos e importes cambian solo en '
            '${space == null ? 'este espacio' : '«$space»'}.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Qué se ve sin querer'),
        if (largeText(context))
          for (final (index, option) in options.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            option,
          ]
        else
          Row(
            children: [
              for (final (index, option) in options.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(child: option),
              ],
            ],
          ),
        const SizedBox(height: 10),
        for (final (index, note) in notes.indexed) ...[
          if (index > 0) const SizedBox(height: 6),
          Semantics(container: true, child: GroupNote(note)),
        ],
        if (privacy.enabled && protection?.user != null)
          _SameEverywhere(
            user: protection!.user!,
            spaces: protection!.spaces.keys.toList(),
          ),
      ],
    );
  }
}

/// Una opción: su pantallita, su nombre y cómo está. Tapada lleva el borde de
/// tinta, como lo elegido en Apariencia. Con letra grande va a lo ancho.
class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.semantics,
    required this.state,
    required this.hidden,
    required this.screen,
    required this.onTap,
  });
  final String label, semantics, state;
  final bool hidden;
  final Widget screen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final large = largeText(context);
    final tap = onTap == null
        ? null
        : () {
            Haptics.selection();
            onTap!();
          };
    final name = theme.textTheme.labelLarge?.copyWith(
      fontWeight: hidden ? FontWeight.w800 : FontWeight.w600,
    );
    final detail = theme.textTheme.bodySmall?.copyWith(
      color: hidden ? PistoColors.of(context).income : scheme.onSurfaceVariant,
      fontWeight: hidden ? FontWeight.w700 : FontWeight.w500,
    );
    // Es un dibujo: no crece con la letra.
    final drawing = MediaQuery.withNoTextScaling(
      child: Container(
        height: 92,
        width: large ? 92 : null,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: screen,
      ),
    );
    return Semantics(
      button: true,
      toggled: hidden,
      enabled: tap != null,
      label: semantics,
      value: state,
      excludeSemantics: true,
      onTap: tap,
      child: Sinks(
        child: Material(
          color: cardColor(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: hidden ? scheme.onSurface : scheme.outlineVariant,
              width: hidden ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: large
                  ? Row(
                      children: [
                        drawing,
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              WholeWords(label, style: name),
                              Text(state, style: detail),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        drawing,
                        const SizedBox(height: 8),
                        _OneLine(label, style: name),
                        _OneLine(state, style: detail),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una línea centrada que se encoge antes que cortarse. Siempre igual de alta.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text, {this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.textScalerOf(context).scale(19),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, style: style),
    ),
  );
}

/// Las apps recientes: otra app detrás y, delante, Pisto con su saldo o tapada con
/// su icono.
class _RecentApps extends StatelessWidget {
  const _RecentApps({required this.covered});
  final bool covered;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget app({required Color color, Widget? child}) => Container(
      width: 54,
      height: 74,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: const Offset(-22, 0),
          child: Transform.scale(
            scale: .86,
            child: app(color: scheme.surfaceContainerHighest),
          ),
        ),
        Transform.translate(
          offset: const Offset(10, 0),
          child: app(
            color: cardColor(context),
            child: AnimatedSwitcher(
              duration: motionDuration(context, PistoMotion.standard),
              child: covered
                  ? Container(
                      key: const ValueKey(true),
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.onSurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: PistoLogo(
                        height: 15,
                        isotype: true,
                        color: cardColor(context),
                      ),
                    )
                  : const Padding(
                      key: ValueKey(false),
                      padding: EdgeInsets.symmetric(horizontal: 5),
                      child: _Lines([('Saldo', 'L 12,450')], hidden: false),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Amounts extends StatelessWidget {
  const _Amounts(this.rows, {required this.hidden});
  final List<(String, String)> rows;
  final bool hidden;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: _Lines(rows, hidden: hidden),
    ),
  );
}

/// Un nombre y su importe debajo, que se cruza con «••••» al ocultarlo.
class _Lines extends StatelessWidget {
  const _Lines(this.rows, {required this.hidden});
  final List<(String, String)> rows;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, (label, amount)) in rows.indexed) ...[
            if (index > 0) const SizedBox(height: 5),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.2,
              ),
            ),
            AnimatedSwitcher(
              duration: motionDuration(context, PistoMotion.standard),
              child: Text(
                hidden ? maskedAmount : amount,
                key: ValueKey(hidden),
                maxLines: 1,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// «Usar igual en todos mis espacios»: solo sale si en alguno se ve otra cosa.
class _SameEverywhere extends StatefulWidget {
  const _SameEverywhere({required this.user, required this.spaces});
  final String user;
  final List<String> spaces;

  @override
  State<_SameEverywhere> createState() => _SameEverywhereState();
}

class _SameEverywhereState extends State<_SameEverywhere> {
  bool _differs = false;
  int _asked = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Cambia con cada interruptor: se vuelve a comparar.
    _compare(PrivacyScope.of(context));
  }

  Future<void> _compare(PrivacyController privacy) async {
    final asked = ++_asked;
    final same = await privacy.sameIn(widget.user, widget.spaces);
    if (mounted && asked == _asked) setState(() => _differs = !same);
  }

  Future<void> _apply() async {
    final privacy = PrivacyScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    Haptics.selection();
    await privacy.useIn(widget.user, widget.spaces);
    if (!mounted) return;
    setState(() => _differs = false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Listo: igual en tus ${widget.spaces.length} espacios.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => !_differs
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _apply,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: const Size(0, 48),
            ),
            icon: const Icon(LucideIcons.layers, size: 18),
            label: const Text('Usar igual en todos mis espacios'),
          ),
        );
}
