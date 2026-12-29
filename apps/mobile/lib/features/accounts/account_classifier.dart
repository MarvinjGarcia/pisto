import 'package:flutter/material.dart';

import '../../core/privacy.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/apply_bar.dart';
import '../../core/widgets/error_panel.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';
import '../../core/widgets/pisto_loader.dart';

class _Row {
  _Row(this.account, this.suggestion) : kind = suggestion ?? 'other';
  final Account account;
  final String? suggestion;
  String kind;
  bool failed = false;
}

/// Asistente para decir de qué tipo es cada cuenta que sigue como «Otra»
/// (las importadas, por ejemplo). Propone según el nombre; el usuario revisa y
/// aplica. Nada se guarda hasta «Aplicar», y el saldo no cambia. Las que se dejan
/// como «Otra» al aplicar ya no se vuelven a ofrecer.
class AccountClassifierScreen extends StatefulWidget {
  const AccountClassifierScreen({
    super.key,
    required this.workspace,
    required this.repository,
    this.usage,
    this.onAttempt,
  });
  final Workspace workspace;
  final FinanceRepository repository;
  final UsageStore? usage;

  /// Se va a guardar: desde aquí el servidor pudo cambiar aunque no conteste.
  final VoidCallback? onAttempt;
  @override
  State<AccountClassifierScreen> createState() =>
      _AccountClassifierScreenState();
}

class _AccountClassifierScreenState extends State<AccountClassifierScreen> {
  List<_Row> _rows = [];
  bool _loading = true, _applying = false;
  String? _error;
  int _done = 0, _total = 0, _applied = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await widget.repository.accounts(widget.workspace.id);
      final settled = await widget.usage?.otherAccounts(widget.workspace.id);
      if (!mounted) return;
      setState(() {
        _rows = [
          for (final account in all)
            if (!account.archived &&
                account.kind == 'other' &&
                settled?.contains(account.id) != true)
              _Row(account, suggestAccountKind(account.name)),
        ];
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No pudimos cargar tus cuentas. Revisa tu conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _pending => _rows.where((r) => r.kind != 'other').length;

  Future<void> _apply() async {
    if (_applying) return;
    final chosen = _rows.where((r) => r.kind != 'other').toList();
    if (chosen.isNotEmpty) widget.onAttempt?.call();
    setState(() {
      _applying = true;
      _done = 0;
      _total = chosen.length;
      _error = null;
    });
    var failures = 0;
    for (final row in chosen) {
      try {
        // Solo cambia el tipo: nombre e inclusión en el total se conservan.
        await widget.repository.saveAccount(widget.workspace.id, {
          'name': row.account.name,
          'kind': row.kind,
          'includeInTotal': row.account.included,
        }, id: row.account.id);
        _applied++;
        if (mounted) {
          setState(() {
            _rows.remove(row);
            _done++;
          });
        }
      } catch (_) {
        failures++;
        if (mounted) {
          setState(() {
            row.failed = true;
            _done++;
          });
        }
      }
      if (!mounted) return;
    }
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (failures > 0) {
        _error =
            '$failures ${failures == 1 ? 'cuenta no se pudo actualizar' : 'cuentas no se pudieron actualizar'}. Revisa tu conexión y vuelve a aplicar.';
      }
    });
    if (failures > 0) return;
    // Lo que queda se revisó y se dejó como «Otra» a propósito.
    await widget.usage?.addOtherAccounts(
      widget.workspace.id,
      _rows.map((row) => row.account.id),
    );
    if (mounted) Navigator.pop(context, _applied);
  }

  /// «Atrás» cuenta lo que ya se aplicó, como «Ahora no».
  void _leave() {
    if (!_applying) Navigator.pop(context, _applied);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope<int>(
      canPop: !_applying && _applied == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Clasificar cuentas')),
        body: SafeArea(
          child: _loading
              ? const Center(child: PistoLoader())
              : _error != null && _rows.isEmpty
              ? Center(
                  child: ErrorPanel(message: _error!, retry: _load),
                )
              : _rows.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Todas tus cuentas ya tienen tipo. Puedes cambiarlo al editar cada una.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        children: [
                          Text(
                            'Estas cuentas figuran como «Otra». Les proponemos un tipo según su nombre. Cambia el que no sea y aplica. Los saldos no cambian.',
                            style: theme.textTheme.bodyMedium,
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ),
                          for (final row in _rows) ...[
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                AccountDot(
                                  kind: row.kind,
                                  icon: row.account.icon,
                                  color: row.account.color,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        row.account.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyLarge,
                                      ),
                                      Text(
                                        row.failed
                                            ? 'No pudimos guardarlo. Inténtalo de nuevo.'
                                            : '${row.account.currency} · ${PrivacyScope.of(context).total(row.account.balance, row.account.currency)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: row.failed
                                                  ? theme.colorScheme.error
                                                  : theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final entry in accountKindStyles.entries)
                                  ChoiceChip(
                                    label: Text(entry.value.short),
                                    selected: row.kind == entry.key,
                                    onSelected: _applying
                                        ? null
                                        : (_) => setState(() {
                                            row.kind = entry.key;
                                            row.failed = false;
                                          }),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_applying)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LinearProgressIndicator(
                              value: _total == 0 ? null : _done / _total,
                            ),
                            const SizedBox(height: 4),
                            Semantics(
                              liveRegion: true,
                              child: Text('Guardando $_done de $_total…'),
                            ),
                          ],
                        ),
                      ),
                    ApplyBar(
                      onDismiss: _applying ? null : _leave,
                      onApply: _applying ? null : _apply,
                      applyLabel: _pending == 0
                          ? _rows.length == 1
                                ? 'Dejarla como «Otra»'
                                : 'Dejarlas como «Otra»'
                          : 'Aplicar $_pending ${_pending == 1 ? 'cambio' : 'cambios'}',
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
