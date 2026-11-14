import 'package:flutter/material.dart';

import '../../core/motion/content_transition.dart';
import '../../core/privacy.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../workspaces/finance_repository.dart';

/// Los últimos movimientos de una cuenta, bajo su tarjeta en Cuentas: lo que
/// de verdad se quiere ver al elegir una cuenta. Al cambiar de cuenta la lista
/// se cruza con la nueva. Si no se pueden cargar, no se dibuja nada: la
/// pantalla sigue sirviendo para editar o archivar.
class AccountActivity extends StatefulWidget {
  const AccountActivity({
    super.key,
    required this.repository,
    required this.workspace,
    required this.account,
  });
  final MovementRepository repository;
  final Workspace workspace;
  final Account account;

  @override
  State<AccountActivity> createState() => _AccountActivityState();
}

class _AccountActivityState extends State<AccountActivity> {
  static const _limit = 5;
  final Map<String, List<Movement>> _loaded = {};
  final Set<String> _failed = {};

  @override
  void initState() {
    super.initState();
    _fetch(widget.account.id);
  }

  @override
  void didUpdateWidget(AccountActivity old) {
    super.didUpdateWidget(old);
    if (old.account.id != widget.account.id) _fetch(widget.account.id);
  }

  Future<void> _fetch(String id) async {
    if (_loaded.containsKey(id)) return;
    try {
      final page = await widget.repository.movements(widget.workspace.id, {
        'limit': '$_limit',
        'offset': '0',
        'includeCancelled': 'false',
        'accountId': id,
      });
      if (mounted) setState(() => _loaded[id] = page.items);
    } catch (_) {
      if (mounted) setState(() => _failed.add(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = widget.account.id;
    if (_failed.contains(id)) return const SizedBox.shrink();
    final items = _loaded[id];
    final hide = PrivacyScope.of(context).hideAmounts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Últimos movimientos',
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 4),
        ContentTransition(
          changeKey: (id, items == null),
          child: items == null
              ? const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: MovementSkeleton(),
                )
              : items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Esta cuenta aún no tiene movimientos.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (final (index, movement) in items.indexed) ...[
                      if (index > 0) const Divider(indent: 52),
                      MovementRow(
                        movement: movement,
                        category: movementCategory(movement, const {}),
                        hideAmount: hide,
                        showAccount: false,
                        onTap: () {},
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
