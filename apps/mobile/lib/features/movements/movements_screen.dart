import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../categories/category.dart';
import '../workspaces/finance_repository.dart';
import 'movement_form.dart';
import 'movement_repository.dart';

class MovementsScreen extends StatefulWidget {
  const MovementsScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final MovementRepository repository;
  @override
  State<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends State<MovementsScreen> {
  MovementPage? _page;
  List<Account> _accounts = [];
  List<Category> _categories = [];
  String? _kind, _account, _category, _error;
  DateTime? _from, _to;
  bool _cancelled = false, _loading = true, _writing = false;
  int _offset = 0, _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  String _message(Object error) => error is ApiException
      ? error.message
      : 'No pudimos cargar o actualizar los movimientos.';
  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_from != null && _to != null && _from!.isAfter(_to!)) {
        throw const ApiException(
          'La fecha inicial no puede ser posterior a la final.',
        );
      }
      final filters = {
        'offset': '$_offset',
        'includeCancelled': '$_cancelled',
        'kind': ?_kind,
        'accountId': ?_account,
        'categoryId': ?_category,
        if (_from != null) 'from': _from!.toUtc().toIso8601String(),
        if (_to != null)
          'to': DateTime(
            _to!.year,
            _to!.month,
            _to!.day + 1,
          ).toUtc().toIso8601String(),
      };
      final accounts = await widget.finance.accounts(widget.workspace.id);
      final categories = await widget.finance.categories(widget.workspace.id);
      final page = await widget.repository.movements(
        widget.workspace.id,
        filters,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _page = page;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = _message(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _form([Movement? movement]) async {
    if (!widget.workspace.canWrite || _loading || _writing) return;
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MovementForm(
        workspace: widget.workspace,
        repository: widget.repository,
        accounts: _accounts,
        categories: _categories,
        movement: movement,
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _cancel(Movement movement) async {
    if (!widget.workspace.canWrite || _loading || _writing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Anular movimiento'),
        content: const Text(
          'Se revertirá su efecto en los saldos. El registro permanecerá en el historial. ¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _writing = true);
    try {
      await widget.repository.cancelMovement(widget.workspace.id, movement.id);
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _writing = false);
    }
    // Refresh even after an uncertain response, but keep its warning visible.
    if (mounted) {
      final warning = _error;
      await _load();
      if (mounted && warning != null) setState(() => _error = warning);
    }
  }

  Future<void> _revisions(Movement movement) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Historial de cambios'),
        content: SizedBox(
          width: 440,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: widget.repository.revisions(
              widget.workspace.id,
              movement.id,
            ),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Text(_message(snapshot.error!));
              if (!snapshot.hasData) {
                return const SizedBox(
                  height: 60,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final revisions = snapshot.data!;
              if (revisions.isEmpty) {
                return const Text('Sin correcciones ni anulaciones.');
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: revisions.map((revision) {
                    final data = revision['snapshot'] as Map<String, dynamic>;
                    return ListTile(
                      title: Text(
                        revision['action'] == 'cancel'
                            ? 'Anulación'
                            : 'Corrección',
                      ),
                      subtitle: Text(
                        '${DateTime.parse(revision['created_at'] as String).toLocal()}\nFecha anterior: ${DateTime.parse(data['occurred_at'] as String).toLocal()}\n${data['note'] ?? ''}\n${(data['entries'] as List).map((entry) => formatMoney(BigInt.parse(entry['amount_minor'].toString()), entry['currency'] as String)).join(' · ')}',
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Widget _filter(
    String label,
    String? value,
    List<(String, String)> values,
    ValueChanged<String?> change,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label:$value'),
    initialValue: values.any((item) => item.$1 == value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      const DropdownMenuItem<String>(value: null, child: Text('Todos')),
      ...values.map(
        (item) => DropdownMenuItem(
          value: item.$1,
          child: Text(item.$2, overflow: TextOverflow.ellipsis),
        ),
      ),
    ],
    onChanged: _loading || _writing
        ? null
        : (value) {
            setState(() {
              change(value);
              _offset = 0;
            });
            _load();
          },
  );
  Future<void> _pickDate(bool from) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (value != null && mounted) {
      setState(() {
        if (from) {
          _from = value;
        } else {
          _to = value;
        }
        _offset = 0;
      });
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _loading || _writing;
    return RefreshIndicator(
      onRefresh: () async {
        if (!_writing) await _load();
      },
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Movimientos',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (widget.workspace.canWrite)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: busy || _page == null ? null : () => _form(),
                icon: const Icon(Icons.add),
                label: const Text('Nuevo movimiento'),
              ),
            ),
          ExpansionTile(
            title: const Text('Filtros'),
            children: [
              _filter(
                'Tipo',
                _kind,
                movementNames.entries.map((e) => (e.key, e.value)).toList(),
                (value) => _kind = value,
              ),
              _filter(
                'Cuenta',
                _account,
                _accounts
                    .map(
                      (a) => (
                        a.id,
                        '${a.name}${a.archived ? ' (archivada)' : ''}',
                      ),
                    )
                    .toList(),
                (value) => _account = value,
              ),
              _filter(
                'Categoría',
                _category,
                _categories
                    .map(
                      (c) => (
                        c.id,
                        '${c.name}${c.archived ? ' (archivada)' : ''}',
                      ),
                    )
                    .toList(),
                (value) => _category = value,
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: busy ? null : () => _pickDate(true),
                    child: Text(
                      'Desde: ${_from?.toString().substring(0, 10) ?? 'Todas'}',
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => _pickDate(false),
                    child: Text(
                      'Hasta: ${_to?.toString().substring(0, 10) ?? 'Todas'}',
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                title: const Text('Mostrar anulados'),
                value: _cancelled,
                onChanged: busy
                    ? null
                    : (value) {
                        setState(() {
                          _cancelled = value!;
                          _offset = 0;
                        });
                        _load();
                      },
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          _kind = _account = _category = null;
                          _from = _to = null;
                          _cancelled = false;
                          _offset = 0;
                        });
                        _load();
                      },
                child: const Text('Limpiar filtros'),
              ),
            ],
          ),
          if (_error != null)
            Column(
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                TextButton(
                  onPressed: busy ? null : _load,
                  child: const Text('Actualizar'),
                ),
              ],
            ),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_page != null) ...[
            for (final total in _page!.summary)
              Card(
                child: ListTile(
                  title: Text(total['currency'] as String),
                  subtitle: Text(
                    'Ingresos: ${formatMoney(BigInt.parse(total['income_minor'].toString()), total['currency'] as String)}\nGastos: ${formatMoney(BigInt.parse(total['expense_minor'].toString()), total['currency'] as String)}',
                  ),
                ),
              ),
            const Text(
              'Totales de movimientos activos filtrados; excluyen apertura y transferencias.',
            ),
            if (_page!.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No hay movimientos para estos filtros.'),
              ),
            for (final movement in _page!.items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${movementNames[movement.kind] ?? movement.kind}${movement.cancelled ? ' · Anulado' : ''}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(movement.occurred.toString().substring(0, 16)),
                      if (movement.data['category_name'] != null)
                        Text(movement.data['category_name'] as String),
                      for (final entry in movement.entries)
                        Text(
                          '${entry['account_name']} · ${formatMoney(BigInt.parse(entry['amount_minor'].toString()), entry['currency'] as String)}',
                        ),
                      if (movement.note.isNotEmpty) Text(movement.note),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: _writing
                                ? null
                                : () => _revisions(movement),
                            child: const Text('Cambios'),
                          ),
                          if (widget.workspace.canWrite &&
                              !movement.cancelled &&
                              movement.kind != 'opening_balance') ...[
                            TextButton(
                              onPressed: busy ? null : () => _form(movement),
                              child: const Text('Corregir'),
                            ),
                            TextButton(
                              onPressed: busy ? null : () => _cancel(movement),
                              child: const Text('Anular'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Página anterior',
                  onPressed: busy || _offset == 0
                      ? null
                      : () {
                          setState(
                            () =>
                                _offset = (_offset - 25).clamp(0, _page!.total),
                          );
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${_page!.total} registros · Página ${_offset ~/ 25 + 1}'),
                IconButton(
                  tooltip: 'Página siguiente',
                  onPressed: busy || _offset + 25 >= _page!.total
                      ? null
                      : () {
                          setState(() => _offset += 25);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
