import 'package:flutter/material.dart';

import '../../core/auth/biometric_lock.dart';
import '../../core/auth/recents_cover.dart';
import '../../core/auth/session_controller.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/privacy.dart';
import '../../core/widgets/screen_title.dart';
import '../workspaces/space_style.dart';
import 'access_section.dart';
import 'exposure_section.dart';
import 'protected_spaces.dart';
import 'shield_card.dart';

/// Cómo está protegida la app ahora mismo, en dos palabras. Donde no se puede
/// bloquear, si se ocultan los importes.
String securitySummary(
  BuildContext context, {
  WorkspaceProtection? protection,
}) {
  final lock = BiometricScope.of(context);
  if (lock != null) {
    if (lock.enabled) return 'Bloqueo activado';
    return switch (protectedSpaces(protection)) {
      0 => 'Sin bloqueo',
      1 => '1 espacio protegido',
      final count => '$count espacios protegidos',
    };
  }
  final privacy = PrivacyScope.of(context);
  return privacy.hideTotals || privacy.hideAmounts
      ? 'Importes ocultos'
      : 'Importes a la vista';
}

/// «Seguridad»: arriba, un escudo que dice si Pisto está protegida, con el botón
/// para bloquearla; luego, qué se ve sin querer, en pantallitas; los espacios con
/// su propio bloqueo; y al final, la contraseña y las otras sesiones.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, this.protection, this.styles, this.auth});

  /// Los espacios con su propio bloqueo; sin él no se mencionan.
  final WorkspaceProtection? protection;

  /// El color y el icono de cada espacio.
  final SpaceStyles? styles;

  /// La cuenta; sin ella no se ofrece «Tu acceso».
  final AuthGateway? auth;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    // Lo que falló la última vez que se entró aquí ya no viene a cuento.
    BiometricScope.of(context)?.forgetIssue();
    widget.protection?.forgetMessage();
  }

  @override
  Widget build(BuildContext context) {
    final lock = BiometricScope.of(context);
    final recents = RecentsScope.of(context);
    final protection = widget.protection;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        const ScreenTitle('Seguridad'),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge([protection]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (lock != null) ...[
                ShieldCard(lock: lock, protection: protection),
                const SizedBox(height: 26),
              ],
              ExposureSection(recents: recents, protection: protection),
            ],
          ),
        ),
        if (protection != null)
          ProtectedSpaces(protection: protection, styles: widget.styles),
        if (widget.auth case final auth?) AccessSection(auth: auth),
      ],
    );
  }
}
