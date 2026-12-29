import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/biometric_lock.dart';
import '../../core/auth/phone_unlock.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/pill_segments.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/whole_words.dart';
import 'group_title.dart';

/// Cuántos espacios piden confirmar quién eres al entrar. Cero si aún no se sabe.
int protectedSpaces(WorkspaceProtection? protection) =>
    protection == null || !protection.ready
    ? 0
    : protection.spaces.keys.where(protection.isProtected).length;

/// Arriba de Seguridad: un escudo que dice si Pisto está protegida y, ahí mismo,
/// el botón para bloquearla. Ya bloqueada, cuánto se puede estar fuera.
class ShieldCard extends StatelessWidget {
  const ShieldCard({super.key, required this.lock, this.protection});
  final BiometricLock lock;
  final WorkspaceProtection? protection;

  /// Aquí ya se está dentro: no se ofrece volver a iniciar sesión.
  static String _explain(LockIssue issue) => switch (issue) {
    LockIssue.unavailable =>
      'Este teléfono no tiene ${PhoneUnlock.neither}. Actívalo en sus ajustes '
          'y vuelve aquí.',
    LockIssue.rejected =>
      'No se confirmó tu identidad. El bloqueo sigue como estaba.',
    LockIssue.tooMany =>
      'Demasiados intentos. Espera un momento e inténtalo de nuevo.',
    LockIssue.failed || LockIssue.unreadable =>
      'No pudimos cambiar el bloqueo. Inténtalo de nuevo.',
  };

  static (String, String) _away(int minutes) => switch (minutes) {
    0 => ('Al salir', 'Al salir'),
    1 => ('1 min', 'Después de 1 minuto fuera'),
    _ => ('$minutes min', 'Después de $minutes minutos fuera'),
  };

  (String, String) get _status {
    if (lock.enabled) {
      return ('Pisto está protegida', 'Se abre con ${PhoneUnlock.either}.');
    }
    final count = protectedSpaces(protection);
    if (count == 0) {
      return (
        'Pisto está abierta',
        'Quien tenga tu teléfono desbloqueado puede verla.',
      );
    }
    final all = protection!.spaces.length;
    final asks = '${count == 1 ? 'pide' : 'piden'} ${PhoneUnlock.biometric}';
    return (
      'Protegida en parte',
      count == all
          ? '${all == 1 ? 'Tu espacio' : 'Tus $all espacios'} $asks al entrar, '
                'pero la app se abre sin bloqueo.'
          : '$count de $all espacios $asks. Lo demás se ve al abrirla.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locked = lock.enabled;
    final partial = !locked && protectedSpaces(protection) > 0;
    final green = PistoColors.of(context).income;
    final (title, detail) = _status;
    final issue = lock.issue;
    final ready = lock.ready && !lock.busy;
    final large = largeText(context);
    final shield = AnimatedContainer(
      duration: motionDuration(context, PistoMotion.standard),
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: locked ? green : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
      ),
      child: AnimatedSwitcher(
        duration: motionDuration(context, PistoMotion.standard),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          locked
              ? LucideIcons.shieldCheck
              : partial
              ? LucideIcons.shieldHalf
              : LucideIcons.shieldOff,
          key: ValueKey((locked, partial)),
          size: 34,
          color: locked
              ? cardColor(context)
              : partial
              ? green
              : scheme.onSurfaceVariant,
        ),
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WholeWords(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        GroupNote(detail),
      ],
    );
    return Material(
      color: cardColor(context),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              child: large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [shield, const SizedBox(height: 12), words],
                    )
                  : Row(
                      children: [
                        shield,
                        const SizedBox(width: 14),
                        Expanded(child: words),
                      ],
                    ),
            ),
            if (issue != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _explain(issue),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            if (locked) ...[
              // Lo dice ya el grupo de abajo.
              const ExcludeSemantics(child: GroupNote('Se vuelve a bloquear')),
              const SizedBox(height: 8),
              PillSegments<int>(
                label: 'Se vuelve a bloquear',
                selected: lock.grace.inMinutes,
                segments: [
                  for (final minutes in unlockGraceMinutes)
                    PillSegment(
                      minutes,
                      _away(minutes).$1,
                      semanticLabel: _away(minutes).$2,
                    ),
                ],
                onSelected: (minutes) {
                  if (minutes == lock.grace.inMinutes) return;
                  Haptics.selection();
                  lock.setGrace(Duration(minutes: minutes));
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: ready ? () => lock.setEnabled(false) : null,
                child: Text(lock.busy ? 'Verificando…' : 'Quitar el bloqueo'),
              ),
            ] else
              FilledButton.icon(
                onPressed: ready ? () => lock.setEnabled(true) : null,
                icon: Icon(PhoneUnlock.icon),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    lock.busy ? 'Verificando…' : PhoneUnlock.lockAction,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
