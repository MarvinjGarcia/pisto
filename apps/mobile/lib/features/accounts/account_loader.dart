import 'package:flutter/material.dart';

import '../../core/widgets/pisto_refresh.dart';
import '../../core/api/api_client.dart';
import '../../core/widgets/error_panel.dart';
import '../workspaces/finance_repository.dart';
import '../../core/widgets/pisto_loader.dart';

/// Shared fetch lifecycle; each module owns its presentation, not a combined view.
class AccountLoader extends StatefulWidget {
  const AccountLoader({
    super.key,
    required this.repository,
    required this.workspace,
    required this.builder,
  });
  final FinanceRepository repository;
  final Workspace workspace;
  final List<Widget> Function(BuildContext, List<Account>) builder;
  @override
  State<AccountLoader> createState() => _AccountLoaderState();
}

class _AccountLoaderState extends State<AccountLoader> {
  late Future<List<Account>> _future;
  @override
  void initState() {
    super.initState();
    _future = widget.repository.accounts(widget.workspace.id);
  }

  @override
  void didUpdateWidget(covariant AccountLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace.id != widget.workspace.id) {
      _future = widget.repository.accounts(widget.workspace.id);
    }
  }

  Future<void> _refresh() async {
    final future = widget.repository.accounts(widget.workspace.id);
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {
      /* Error state is rendered below. */
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Account>>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: PistoLoader());
      }
      if (snapshot.hasError) {
        return Center(
          child: ErrorPanel(
            message: snapshot.error is ApiException
                ? (snapshot.error as ApiException).message
                : 'No pudimos cargar los saldos. Revisa tu conexión e inténtalo de nuevo.',
            retry: _refresh,
          ),
        );
      }
      return PistoRefresh(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
          children: widget.builder(context, snapshot.data ?? []),
        ),
      );
    },
  );
}
