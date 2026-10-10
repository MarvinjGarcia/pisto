import 'package:flutter/material.dart';

import '../accounts/account_loader.dart';
import '../workspaces/finance_repository.dart';

class SummaryScreen extends StatelessWidget {
  const SummaryScreen({
    super.key,
    required this.repository,
    required this.workspace,
  });
  final FinanceRepository repository;
  final Workspace workspace;
  @override
  Widget build(BuildContext context) => AccountLoader(
    repository: repository,
    workspace: workspace,
    builder: (context, accounts) {
      final totals = accountTotals(accounts);
      return [
        Text('Resumen', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(
          '${workspace.name} · ${workspace.role == 'viewer' ? 'Solo lectura' : 'Espacio financiero'}',
        ),
        const SizedBox(height: 16),
        const Text(
          'Saldos incluidos, sin mezclar monedas. Las cuentas archivadas conservan su saldo.',
        ),
        const SizedBox(height: 16),
        for (final total in totals.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Saldo incluido · ${total.key}'),
                  const SizedBox(height: 8),
                  Text(
                    formatMoney(total.value, total.key),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Cuentas financieras'),
            trailing: Text('${accounts.length}'),
          ),
        ),
        if (accounts.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Aún no tienes cuentas en este espacio. Puedes crearlas en el módulo Cuentas.',
            ),
          ),
      ];
    },
  );
}
