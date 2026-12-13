import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/motion/skeleton.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/catalog_controller.dart';
import '../../core/motion/content_transition.dart';
import '../../core/privacy.dart';
import '../../core/theme/pisto_theme.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/archive_confirmation.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/hint_banner.dart';
import '../../core/widgets/info_tip.dart';
import '../../core/widgets/screen_title.dart';
import '../workspaces/finance_repository.dart';
import 'account_classifier.dart';
import '../movements/movement_repository.dart';
import 'account_activity.dart';
import 'account_form.dart';
import 'account_style.dart';
import 'account_wallet.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({
    super.key,
    required this.repository,
    required this.workspace,
    this.movements,
  });
  final FinanceRepository repository;
  final Workspace workspace;

  /// Para enseñar los últimos movimientos de la cuenta elegida; sin él, no se
  /// muestran.
  final MovementRepository? movements;
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  late final CatalogController<Account> _catalog;
  bool _archived = false, _editing = false;
  String? _selected;
  bool get _busy => _catalog.loading || _catalog.writing || _editing;
  @override
  void initState() {
    super.initState();
    _catalog = CatalogController(
      () => widget.repository.accounts(widget.workspace.id),
    );
    _catalog.load();
  }

  @override
  void dispose() {
    _catalog.dispose();
    super.dispose();
  }

  void _toast(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _edit([Account? account]) async {
    if (_busy || !widget.workspace.canWrite || account?.archived == true) {
      return;
    }
    setState(() => _editing = true);
    final saved = await showAccountEditor(
      context,
      workspace: widget.workspace,
      repository: widget.repository,
      account: account,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && saved == true) _toast('Cuenta guardada.');
  }

  Future<void> _classify() async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    final applied = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => AccountClassifierScreen(
          workspace: widget.workspace,
          repository: widget.repository,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && applied != null && applied > 0) {
      _toast(
        applied == 1
            ? 'Se actualizó 1 cuenta.'
            : 'Se actualizaron $applied cuentas.',
      );
    }
  }

  Future<void> _archive(Account account) async {
    if (_busy || !widget.workspace.canWrite) return;
    if (!account.archived &&
        !await confirmArchive(
          context,
          name: account.name,
          resource: 'cuenta',
        )) {
      return;
    }
    if (!mounted) return;
    final saved = await _catalog.mutate(() async {
      await widget.repository.archiveAccount(
        widget.workspace.id,
        account.id,
        !account.archived,
      );
    });
    if (mounted && saved) {
      _toast(account.archived ? 'Cuenta restaurada.' : 'Cuenta archivada.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _catalog,
    builder: (context, _) {
      final canWrite = widget.workspace.canWrite;
      final all = _catalog.items;
      final shown = all.where((a) => a.archived == _archived).toList();
      final selected =
          shown.where((a) => a.id == _selected).firstOrNull ??
          shown.firstOrNull;
      final unclassified = all
          .where((a) => !a.archived && a.kind == 'other')
          .length;
      return PistoRefresh(
        onRefresh: _catalog.load,
        child: ContentTransition(
          changeKey: _archived,
          offset: Offset.zero,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
            children: [
              // Título a la izquierda y «+» redondo a la derecha, en lugar de una
              // barra amarilla de ancho completo que dominaba la pantalla.
              ScreenTitle(
                'Cuentas',
                subtitle:
                    '${widget.workspace.name} · ${canWrite ? 'Cuentas y saldos' : 'Solo lectura'}',
                trailing: canWrite
                    ? IconButton.filled(
                        tooltip: 'Nueva cuenta',
                        onPressed: _busy || _catalog.error != null
                            ? null
                            : () => _edit(),
                        icon: const Icon(LucideIcons.plus),
                      )
                    : null,
              ),
              if (canWrite && unclassified > 0 && !_catalog.loading) ...[
                const SizedBox(height: 12),
                HintBanner(
                  icon: LucideIcons.shapes,
                  title: unclassified == 1
                      ? '1 cuenta sin tipo'
                      : '$unclassified cuentas sin tipo',
                  message: 'Clasifícalas como efectivo, banco, cooperativa o tarjeta para reconocerlas de un vistazo.',
                  onTap: _busy ? null : _classify,
                ),
              ],
              if (!_catalog.loading &&
                  _catalog.error == null &&
                  all.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('Archivadas'),
                      selected: _archived,
                      onSelected: (value) => setState(() => _archived = value),
                    ),
                    const Spacer(),
                    // La aclaración sobre archivar, a un toque en vez de un
                    // párrafo fijo al final de la lista.
                    const InfoTip(
                      message: 'Archivar conserva el historial y los saldos. Las cuentas archivadas no se ofrecen para nuevos movimientos.',
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              if (_catalog.loading)
                // Las tarjetas de las cuentas, mientras llegan.
                Semantics(
                  label: 'Cargando cuentas',
                  liveRegion: true,
                  child: const ExcludeSemantics(
                    child: Column(
                      children: [
                        Skeleton(height: 132, radius: 26),
                        SizedBox(height: 12),
                        Skeleton(height: 132, radius: 26),
                        SizedBox(height: 12),
                        Skeleton(height: 132, radius: 26),
                      ],
                    ),
                  ),
                )
              else if (_catalog.error != null)
                ErrorPanel(message: _catalog.error!, retry: _catalog.load)
              else if (all.isEmpty)
                EmptyState(
                  mascot: MascotPose.card,
                  title: 'Crea tu primera cuenta',
                  message: 'Una cuenta es donde está tu dinero: efectivo, una cuenta de banco o una tarjeta. Con ella ya puedes registrar movimientos.',
                  actionLabel: canWrite ? 'Crear mi primera cuenta' : null,
                  onAction: canWrite ? () => _edit() : null,
                )
              else if (shown.isEmpty)
                EmptyState(
                  compact: true,
                  mascot: MascotPose.sleep,
                  title: 'No hay cuentas archivadas',
                  message: 'Archivar conserva el historial y los saldos; la cuenta deja de ofrecerse en nuevos movimientos.',
                )
              else if (!_archived && selected != null) ...[
                const SizedBox(height: 12),
                AccountWalletStack(
                  accounts: shown,
                  selected: selected.id,
                  enabled: !_busy,
                  onSelected: (id) => setState(() => _selected = id),
                ),
                const SizedBox(height: 12),
                // Los datos de la cuenta, en pastillas: tipo, moneda y si suma
                // al saldo total. Ya no una tabla de tres filas.
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Fact(
                      icon: accountKindStyle(selected.kind).icon,
                      label: accountKindStyle(selected.kind).label,
                    ),
                    _Fact(icon: LucideIcons.globe, label: selected.currency),
                    _Fact(
                      icon: selected.included
                          ? LucideIcons.circleCheck
                          : LucideIcons.circleMinus,
                      label: selected.included
                          ? 'Suma al saldo total'
                          : 'Fuera del saldo total',
                    ),
                  ],
                ),
                if (canWrite) ...[
                  const SizedBox(height: 16),
                  // Botones del tamaño de su texto, a la izquierda: no una barra
                  // amarilla de media pantalla.
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        style: compactButtonStyle,
                        onPressed: _busy ? null : () => _edit(selected),
                        icon: const Icon(LucideIcons.pencil, size: 18),
                        label: const Text('Editar cuenta'),
                      ),
                      TextButton.icon(
                        style: compactButtonStyle,
                        onPressed: _busy ? null : () => _archive(selected),
                        icon: const Icon(LucideIcons.archive, size: 18),
                        label: const Text('Archivar cuenta'),
                      ),
                    ],
                  ),
                ],
                if (widget.movements != null) ...[
                  const SizedBox(height: 28),
                  AccountActivity(
                    repository: widget.movements!,
                    workspace: widget.workspace,
                    account: selected,
                  ),
                ],
              ] else ...[
                for (final account in shown)
                  _AccountRow(
                    account: account,
                    canWrite: canWrite,
                    busy: _busy,
                    onEdit: () => _edit(account),
                    onArchive: () => _archive(account),
                  ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Un dato de la cuenta en una pastilla tonal con su icono.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 11, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Flexible(child: Text(label, style: theme.textTheme.labelMedium)),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.canWrite,
    required this.busy,
    required this.onEdit,
    required this.onArchive,
  });
  final Account account;
  final bool canWrite, busy;
  final VoidCallback onEdit, onArchive;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Con los saldos ocultos tampoco se delata si la cuenta está en negativo.
    final negative =
        account.balance.isNegative && !PrivacyScope.of(context).hideTotals;
    // Con fuente grande el saldo baja bajo el nombre para no quitarle sitio.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final balance = Text(
      PrivacyScope.of(context).total(account.balance, account.currency),
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: negative ? PistoColors.of(context).negative : null,
      ),
    );
    return InkWell(
      onTap: canWrite && !account.archived && !busy ? onEdit : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Opacity(
              opacity: account.archived ? .5 : 1,
              child: AccountDot(
                kind: account.kind,
                icon: account.icon,
                color: account.color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    '${accountKindStyle(account.kind).label} · ${account.currency}${account.included ? '' : ' · Fuera del total'}${account.archived ? ' · Archivada' : ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (large) balance,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 8), balance],
            if (canWrite)
              PopupMenuButton<String>(
                tooltip: 'Acciones de ${account.name}',
                enabled: !busy,
                onSelected: (value) => value == 'edit' ? onEdit() : onArchive(),
                itemBuilder: (_) => [
                  if (!account.archived)
                    const PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(account.archived ? 'Restaurar' : 'Archivar'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
