import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../workspaces/finance_repository.dart';
import 'statistics_repository.dart';
import 'statistics_report.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final StatisticsRepository repository;
  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late DateTime _from, _to;
  String? _account, _currency, _error;
  List<Account> _accounts = [];
  Statistics? _report;
  bool _loading = false;
  int _generation = 0;
  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = DateTime(now.year, now.month - 5, 1);
    _load();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    if (_from.isAfter(_to)) {
      setState(() {
        _report = null;
        _error = 'Revisa el intervalo de fechas.';
      });
      return;
    }
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _report = null;
    });
    try {
      final filters = {
        'from': _date(_from),
        'to': _date(_to),
        'accountId': ?_account,
        'currency': ?_currency,
      };
      final results = await Future.wait<Object>([
        widget.repository.statistics(widget.workspace.id, filters),
        widget.finance.accounts(widget.workspace.id),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _report = results[0] as Statistics;
        _accounts = results[1] as List<Account>;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = error is ApiException
              ? error.message
              : 'No pudimos cargar las estadísticas.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _report = null;
    _error = null;
  });
  Future<void> _pick(bool from) async {
    final date = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date != null && mounted) {
      _change(() {
        if (from) {
          _from = date;
        } else {
          _to = date;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencies = _accounts.map((a) => a.currency).toSet().toList()
      ..sort();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
        children: [
          Text(
            'Estadísticas',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const Text(
            'Ingresos y gastos reales, sin transferencias, saldos iniciales ni movimientos anulados. Cada moneda se analiza por separado.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _loading ? null : () => _pick(true),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text('Desde: ${formatDay(_from)}'),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : () => _pick(false),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text('Hasta: ${formatDay(_to)}'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('account:$_account'),
            initialValue: _account,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cuenta'),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('Todas')),
              ..._accounts.map(
                (a) => DropdownMenuItem(
                  value: a.id,
                  child: Text(
                    '${a.name} · ${a.currency}${a.archived ? ' (archivada)' : ''}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: _loading
                ? null
                : (value) => _change(() => _account = value),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey('currency:$_currency'),
            initialValue: _currency,
            decoration: const InputDecoration(labelText: 'Moneda'),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Todas, por separado'),
              ),
              ...currencies.map(
                (code) => DropdownMenuItem(value: code, child: Text(code)),
              ),
            ],
            onChanged: _loading
                ? null
                : (value) => _change(() => _currency = value),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: _loading ? null : _load,
                child: Text(_loading ? 'Cargando…' : 'Consultar'),
              ),
              TextButton(
                onPressed: _loading
                    ? null
                    : () {
                        _change(() {
                          _account = null;
                          _currency = null;
                        });
                        _load();
                      },
                child: const Text('Todas las cuentas y monedas'),
              ),
            ],
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_report != null) StatisticsReport(report: _report!),
        ],
      ),
    );
  }
}
