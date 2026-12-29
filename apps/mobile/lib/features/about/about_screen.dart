import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/brand/pisto_logo.dart';
import '../../core/brand/tagline.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/widgets/screen_title.dart';
import '../settings/settings_section.dart';

/// «Acerca de Pisto»: el icono de la app, el logotipo, el lema y la versión
/// instalada (útil para saber qué compilación hay en el teléfono); qué guarda
/// la app y con qué está hecha. No muestra ni guarda datos financieros.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.version});

  /// Cómo se lee la versión; por omisión, del paquete instalado.
  final Future<String> Function()? version;

  /// Solo el número («1.0.0»), para la lista de Más; nulo si no se puede leer.
  static Future<String?> installedVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      return null;
    }
  }

  static Future<String> _installed() async {
    final info = await PackageInfo.fromPlatform();
    return 'Versión ${info.version} (${info.buildNumber})';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: [
        const ScreenTitle('Acerca de Pisto'),
        const SizedBox(height: 28),
        // La marca, como se ve en el teléfono: el icono de la app y debajo el
        // logotipo, el lema y la versión.
        const Center(child: _AppIcon()),
        const SizedBox(height: 20),
        const Center(child: PistoLogo(height: 38)),
        const SizedBox(height: 8),
        Text(
          pistoTagline,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(
            color: muted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: FutureBuilder<String>(
            future: (version ?? _installed)(),
            builder: (context, snapshot) {
              final text = snapshot.data;
              if (text == null || text.isEmpty) {
                return const SizedBox(height: 26);
              }
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
                ),
                child: Text(text, style: theme.textTheme.labelMedium),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        SettingsSection(
          icon: LucideIcons.shield,
          title: 'Tus datos',
          subtitle: 'Qué guarda Pisto y dónde.',
          child: const Column(
            children: [
              _Fact(
                icon: LucideIcons.cloud,
                text:
                    'Tus cuentas y movimientos viven en tu espacio de la nube.',
              ),
              _Fact(
                icon: LucideIcons.smartphone,
                text: 'Para abrir al instante, el teléfono guarda una copia cifrada de lo último que viste: saldos, categorías, el resumen del mes y los últimos movimientos.',
              ),
              _Fact(
                icon: LucideIcons.logOut,
                text: 'Esa copia se borra al cerrar sesión. En el teléfono quedan solo tus preferencias, como el tema o la última cuenta usada, y tus juegos.',
              ),
            ],
          ),
        ),
        SettingsSection(
          icon: LucideIcons.sparkles,
          title: 'Hecho con',
          child: const Column(
            children: [
              _Fact(
                icon: LucideIcons.type,
                text:
                    'Tipografía Gabarito, con licencia SIL Open Font License.',
              ),
              _Fact(
                icon: LucideIcons.shapes,
                text: 'Iconos Lucide, con licencia ISC.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 36),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Hecho por Marvin García',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// El icono de la app: la «p» en papel sobre un cuadro de tinta con las
/// esquinas de los iconos del teléfono. Al abrir la pantalla llega con un
/// pequeño giro y se asienta con el resorte de la app.
class _AppIcon extends StatelessWidget {
  const _AppIcon();

  @override
  Widget build(BuildContext context) {
    final reduce = reduceMotion(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? 1 : 0, end: 1),
        duration: motionDuration(context, const Duration(milliseconds: 700)),
        curve: PistoMotion.spring,
        builder: (context, t, child) => Transform.rotate(
          angle: (1 - t) * -.35,
          child: Transform.scale(scale: .7 + .3 * t, child: child),
        ),
        child: Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: PistoTokens.brandInk,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: PistoTokens.brandInk.withValues(alpha: .25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: const PistoLogo(
            height: 50,
            isotype: true,
            seasonal: true,
            color: PistoTokens.brandLight,
          ),
        ),
      ),
    );
  }
}

/// Un dato con su icono.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
