import 'package:flutter/material.dart';

import '../../core/catalog_controller.dart';
import '../../core/widgets/archive_confirmation.dart';
import '../../core/widgets/error_panel.dart';
import '../workspaces/finance_repository.dart';
import 'account_form.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({
    super.key,
    required this.repository,
    required this.workspace,
  });
  final FinanceRepository repository;
  final Workspace workspace;
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  late final CatalogController<Account> _catalog;
  String _status = 'active';
  bool _editing = false;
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

  Future<void> _edit([Account? account]) async {
    if (_busy || !widget.workspace.canWrite || account?.archived == true) {
      return;
    }
    setState(() => _editing = true);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccountForm(
        workspace: widget.workspace,
        repository: widget.repository,
        account: account,
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _catalog.load();
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Cuenta guardada.')));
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            account.archived ? 'Cuenta restaurada.' : 'Cuenta archivada.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _catalog,
    builder: (context, _) {
      final accounts = _catalog.items
          .where(
            (a) => _status == 'all' || (_status == 'archived') == a.archived,
          )
          .toList();
      return RefreshIndicator(
        onRefresh: _catalog.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text('Cuentas', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              '${widget.workspace.name} · ${widget.workspace.canWrite ? 'Cuentas y saldos' : 'Solo lectura'}',
            ),
            const SizedBox(height: 16),
            if (widget.workspace.canWrite)
              FilledButton.icon(
                onPressed: _busy || _catalog.error != null
                    ? null
                    : () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Nueva cuenta'),
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(value: 'active', child: Text('Activas')),
                DropdownMenuItem(value: 'archived', child: Text('Archivadas')),
                DropdownMenuItem(value: 'all', child: Text('Todas')),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _status = value!),
            ),
            const SizedBox(height: 16),
            const Text(
              'Archivar conserva el historial y los saldos. Las cuentas archivadas no se ofrecen para nuevos movimientos.',
            ),
            if (_catalog.loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_catalog.error != null)
              ErrorPanel(message: _catalog.error!, retry: _catalog.load)
            else ...[
              if (accounts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No hay cuentas en este filtro.'),
                ),
              for (final account in accounts)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                account.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          formatMoney(account.balance, account.currency),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${accountKinds[account.kind] ?? 'Otra'} · ${account.archived ? 'Archivada' : 'Activa'} · ${account.included ? 'Incluida en total' : 'Fuera del total'}',
                        ),
                        if (widget.workspace.canWrite)
                          Wrap(
                            spacing: 8,
                            children: [
                              if (!account.archived)
                                TextButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _edit(account),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Editar'),
                                ),
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _archive(account),
                                icon: Icon(
                                  account.archived
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined,
                                ),
                                label: Text(
                                  account.archived ? 'Restaurar' : 'Archivar',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );
}
