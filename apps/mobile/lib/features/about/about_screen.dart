import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/brand/pisto_logo.dart';
import '../../core/brand/tagline.dart';
import '../../core/widgets/screen_title.dart';

/// «Acerca de Pisto»: el logotipo, el lema y la versión instalada (útil para saber
/// qué compilación hay en el teléfono). No muestra ni guarda datos financieros.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.version});

  /// Cómo se lee la versión; por omisión, del paquete instalado.
  final Future<String> Function()? version;

  static Future<String> _installed() async {
    final info = await PackageInfo.fromPlatform();
    return 'Versión ${info.version} (${info.buildNumber})';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        const ScreenTitle('Acerca de Pisto'),
        const SizedBox(height: 32),
        const Center(child: PistoLogo(height: 44)),
        const SizedBox(height: 12),
        Text(
          pistoTagline,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 8),
        FutureBuilder<String>(
          future: (version ?? _installed)(),
          builder: (context, snapshot) => Text(
            snapshot.data ?? '',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
        const SizedBox(height: 32),
        Text('Tus datos', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          'Tus cuentas y movimientos viven en tu espacio de la nube. La app no guarda importes ni movimientos en el teléfono; solo recuerda tu sesión y algunas preferencias, como el tema o la última cuenta usada.',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 24),
        Text('Tipografía', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          'Figtree, con licencia SIL Open Font License.',
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: 32),
        Text(
          'Hecho por Marvin García',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: muted,
            fontWeight: FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
