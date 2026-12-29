import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/avatar/avatar.dart';
import '../../core/motion/motion.dart';
import '../../core/widgets/pisto_nav_bar.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../categories/category.dart';
import 'finance_repository.dart';
import 'more_tiles.dart';

/// Quién eres, arriba del todo de «Más»: tocarlo abre tu perfil.
class MoreProfile {
  const MoreProfile({
    required this.name,
    required this.initial,
    required this.onTap,
    this.detail,
  });
  final String name, initial;

  /// El correo, si no es ya el nombre.
  final String? detail;
  final VoidCallback onTap;
}

/// Una opción de la lista de «Más».
class MoreOption {
  const MoreOption({
    required this.icon,
    required this.title,
    required this.onTap,
    this.status,
    this.changes,
    this.overdue,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  /// Cómo está ahora, a la derecha («Hace 12 días»); se vuelve a preguntar
  /// cuando avisa [changes].
  final String? Function(BuildContext context)? status;
  final Listenable? changes;

  /// Lo de la derecha ya pide hacer algo (un respaldo viejo): va en ámbar.
  final bool Function()? overdue;
}

/// Los avisos del banco sin confirmar, y dónde se confirman y se configuran.
class MoreNotices {
  const MoreNotices({required this.count, required this.onTap});
  final Future<int> Function() count;
  final VoidCallback onTap;
}

/// Pestaña «Más»: lo que no se usa a diario.
///
/// - Arriba, quién eres.
/// - Si hay avisos del banco por confirmar, una franja ámbar con su número. Sin
///   ninguno, se llega a ellos desde la lista: ahí se conectan.
/// - Dos fichas vivas, Cuentas y Categorías, con lo que tienen dentro.
/// - El resto, en una sola lista corta que dice cómo está cada cosa.
///
/// El espacio se cambia en la barra de arriba, y la sesión se cierra en el
/// perfil.
class MoreScreen extends StatefulWidget {
  const MoreScreen({
    super.key,
    required this.profile,
    required this.accounts,
    required this.categories,
    required this.onAccounts,
    required this.onCategories,
    required this.options,
    this.notices,
    this.refresh,
  });
  final MoreProfile profile;
  final Future<List<Account>> Function() accounts;
  final Future<List<Category>> Function() categories;
  final VoidCallback onAccounts, onCategories;
  final List<MoreOption> options;
  final MoreNotices? notices;

  /// Avisa de que lo de las fichas pudo cambiar.
  final Listenable? refresh;

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  List<Account>? _accounts;
  List<Category>? _categories;
  bool _accountsFailed = false, _categoriesFailed = false;
  int _notices = 0, _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_fetch);
    _fetch();
  }

  @override
  void didUpdateWidget(MoreScreen old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) {
      old.refresh?.removeListener(_fetch);
      widget.refresh?.addListener(_fetch);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_fetch);
    super.dispose();
  }

  void _fetch() {
    final generation = ++_generation;
    // Cada una por su lado: la que llega primero se enseña primero. Si una
    // falla se queda lo que había, y la ficha sigue abriendo su módulo.
    Future<void> read<T>(
      Future<T> Function() load,
      void Function(T value) keep, [
      VoidCallback? failed,
    ]) async {
      try {
        final value = await load();
        if (mounted && generation == _generation) setState(() => keep(value));
      } catch (_) {
        if (failed != null && mounted && generation == _generation) {
          setState(failed);
        }
      }
    }

    read(
      widget.accounts,
      (value) => _accounts = value,
      () => _accountsFailed = true,
    );
    read(
      widget.categories,
      (value) => _categories = value,
      () => _categoriesFailed = true,
    );
    if (widget.notices case final notices?) {
      read(notices.count, (value) => _notices = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notices = widget.notices;
    final accounts = AccountsTile(
      accounts: _accounts,
      failed: _accountsFailed,
      onTap: widget.onAccounts,
    );
    final categories = CategoriesTile(
      categories: _categories,
      failed: _categoriesFailed,
      onTap: widget.onCategories,
    );
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, navBarClearance(context)),
      children: [
        const ScreenTitle('Más'),
        _ProfileRow(profile: widget.profile),
        const SizedBox(height: 12),
        AnimatedSize(
          duration: motionDuration(context, PistoMotion.standard),
          curve: PistoMotion.curve,
          alignment: Alignment.topCenter,
          child: notices == null || _notices == 0
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _NoticesStrip(count: _notices, onTap: notices.onTap),
                ),
        ),
        if (largeText(context)) ...[
          accounts,
          const SizedBox(height: 10),
          categories,
        ] else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: accounts),
                const SizedBox(width: 10),
                Expanded(child: categories),
              ],
            ),
          ),
        const SizedBox(height: 12),
        RowCard(
          children: [
            // Con avisos ya está la franja: la misma puerta no va dos veces.
            if (notices != null && _notices == 0)
              CardRow(
                icon: LucideIcons.mailCheck,
                title: 'Avisos del banco',
                value: 'Al día',
                onTap: notices.onTap,
              ),
            for (final option in widget.options)
              ListenableBuilder(
                listenable: option.changes ?? const AlwaysStoppedAnimation(0),
                builder: (context, _) => CardRow(
                  icon: option.icon,
                  title: option.title,
                  value: option.status?.call(context),
                  overdue: option.overdue?.call() ?? false,
                  onTap: option.onTap,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.profile});
  final MoreProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = profile.detail;
    final lines = largeText(context) ? 2 : 1;
    return Semantics(
      button: true,
      label: ['Mi perfil: ${profile.name}', ?detail].join(', '),
      excludeSemantics: true,
      child: Pressable(
        onTap: profile.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Row(
            children: [
              PistoAvatar(initial: profile.initial, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      maxLines: lines,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        maxLines: lines,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                LucideIcons.chevronRight,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «3 avisos del banco por confirmar», en ámbar: lo único de «Más» que espera
/// algo de la persona.
class _NoticesStrip extends StatelessWidget {
  const _NoticesStrip({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  static const _amber = Color(0xFFEF9F27);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = attentionColor(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Sinks(
          child: Material(
            // Opaco: la escena de la temporada asoma por detrás.
            color: Color.alphaBlend(
              _amber.withValues(alpha: dark ? .2 : .22),
              theme.scaffoldBackgroundColor,
            ),
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                child: Row(
                  children: [
                    Icon(LucideIcons.mailCheck, size: 20, color: ink),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        count == 1
                            ? '1 aviso del banco por confirmar'
                            : '$count avisos del banco por confirmar',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(LucideIcons.chevronRight, size: 18, color: ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
