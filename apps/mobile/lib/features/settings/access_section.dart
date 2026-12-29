import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/session_controller.dart';
import '../../core/widgets/row_card.dart';
import '../profile/form_sheet.dart';
import '../profile/password_sheet.dart';
import 'group_title.dart';

/// «Tu acceso»: la contraseña y las sesiones abiertas en otros teléfonos.
class AccessSection extends StatefulWidget {
  const AccessSection({super.key, required this.auth});
  final AuthGateway auth;

  @override
  State<AccessSection> createState() => _AccessSectionState();
}

class _AccessSectionState extends State<AccessSection> {
  bool _closing = false;

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _changePassword() async {
    final changed = await showFormSheet<bool>(
      context,
      PasswordSheet(auth: widget.auth),
    );
    if (mounted && changed == true) _toast('Contraseña cambiada.');
  }

  Future<void> _closeOthers() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cerrar la sesión en los demás?'),
        content: const Text(
          'Se cierra en todos los otros teléfonos y navegadores donde entraste '
          'con tu cuenta. Aquí sigues dentro. Allí puede tardar un rato en '
          'notarse.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar en los demás'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _closing = true);
    String result;
    try {
      await widget.auth.signOutOthers();
      result = 'Tu cuenta ya solo está abierta en este teléfono.';
    } catch (_) {
      result =
          'No pudimos cerrar las otras sesiones. Revisa tu conexión e '
          'inténtalo de nuevo.';
    }
    if (!mounted) return;
    setState(() => _closing = false);
    _toast(result);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 26),
      const GroupTitle('Tu acceso'),
      RowCard(
        children: [
          if (widget.auth.email != null)
            CardRow(
              icon: LucideIcons.keyRound,
              title: 'Cambiar contraseña',
              chevron: true,
              onTap: _changePassword,
            ),
          CardRow(
            icon: LucideIcons.monitorSmartphone,
            title: _closing ? 'Cerrando…' : 'Cerrar sesión en otros teléfonos',
            onTap: _closing ? null : _closeOthers,
          ),
        ],
      ),
    ],
  );
}
