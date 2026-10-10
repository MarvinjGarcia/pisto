import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/operation_id.dart';
import '../categories/category.dart';
import '../workspaces/finance_repository.dart';
import 'movement_repository.dart';

class MovementForm extends StatefulWidget {
  const MovementForm({
    super.key,
    required this.workspace,
    required this.repository,
    required this.accounts,
    required this.categories,
    this.movement,
  });
  final Workspace workspace;
  final MovementRepository repository;
  final List<Account> accounts;
  final List<Category> categories;
  final Movement? movement;
  @override
  State<MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends State<MovementForm> {
  final _amount = TextEditingController(), _note = TextEditingController();
  late String _kind;
  String? _account, _category, _destination, _error;
  late DateTime _date;
  late final String _operation;
  Map<String, Object?>? _attempt;
  bool _busy = false;
  bool get _locked => _busy || _attempt != null;
  @override
  void initState() {
    super.initState();
    _operation = operationId();
    final movement = widget.movement;
    _kind = movement?.kind ?? 'expense';
    _date = movement?.occurred ?? DateTime.now();
    _category = movement?.data['category_id'] as String?;
    _note.text = movement?.note ?? '';
    if (movement != null) {
      final source = movement.entries.firstWhere(
        (entry) =>
            _kind != 'transfer' ||
            BigInt.parse(entry['amount_minor'].toString()).isNegative,
      );
      _account = source['account_id'] as String;
      final amount = BigInt.parse(source['amount_minor'].toString()).abs();
      _amount.text =
          '${amount ~/ BigInt.from(100)}.${(amount % BigInt.from(100)).toString().padLeft(2, '0')}';
      if (_kind == 'transfer') {
        _destination =
            movement.entries.firstWhere(
                  (entry) =>
                      BigInt.parse(entry['amount_minor'].toString()) >
                      BigInt.zero,
                )['account_id']
                as String;
      }
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !widget.workspace.canWrite) return;
    try {
      if (_attempt == null) {
        final amount = parseAmountMinor(_amount.text);
        if (BigInt.parse(amount) <= BigInt.zero) {
          throw const FormatException('El importe debe ser mayor que cero.');
        }
        final source = widget.accounts
            .where((a) => a.id == _account && !a.archived)
            .firstOrNull;
        if (source == null) {
          throw const FormatException('Selecciona una cuenta activa.');
        }
        if (_kind == 'transfer') {
          if (!widget.accounts.any(
            (a) =>
                a.id == _destination &&
                a.id != source.id &&
                !a.archived &&
                a.currency == source.currency,
          )) {
            throw const FormatException(
              'Selecciona otra cuenta activa de la misma moneda.',
            );
          }
        } else if (!widget.categories.any(
          (c) => c.id == _category && !c.archived && c.kind == _kind,
        )) {
          throw const FormatException(
            'Selecciona una categoría activa del tipo correcto.',
          );
        }
        _attempt = {
          'kind': _kind,
          'accountId': _account,
          if (_kind == 'transfer')
            'destinationAccountId': _destination
          else
            'categoryId': _category,
          'amountMinor': amount,
          'occurredAt': _date.toUtc().toIso8601String(),
          'note': _note.text,
          if (widget.movement == null) 'operationId': _operation,
        };
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      await widget.repository.saveMovement(
        widget.workspace.id,
        _attempt!,
        id: widget.movement?.id,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException
            ? error.message.toString()
            : error is ApiException
            ? error.message
            : 'No pudimos guardar el movimiento.';
        if (error is ApiException &&
            error.status != null &&
            error.status! >= 400 &&
            error.status! < 500 &&
            error.status != 409) {
          _attempt = null;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _select(
    String label,
    String? value,
    List<(String, String)> items,
    ValueChanged<String?> changed,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label:$value:${items.map((i) => i.$1).join(',')}'),
    initialValue: items.any((i) => i.$1 == value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: items
        .map(
          (i) => DropdownMenuItem(
            value: i.$1,
            child: Text(i.$2, overflow: TextOverflow.ellipsis),
          ),
        )
        .toList(),
    onChanged: _locked ? null : changed,
  );
  @override
  Widget build(BuildContext context) {
    final source = widget.accounts.where((a) => a.id == _account).firstOrNull;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(
          widget.movement == null ? 'Nuevo movimiento' : 'Corregir movimiento',
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 14,
              children: [
                if (widget.movement == null)
                  _select(
                    'Tipo',
                    _kind,
                    [
                      ('expense', 'Gasto'),
                      ('income', 'Ingreso'),
                      ('transfer', 'Transferencia'),
                    ],
                    (value) => setState(() {
                      _kind = value!;
                      _category = null;
                      _destination = null;
                    }),
                  ),
                _select(
                  'Cuenta',
                  _account,
                  widget.accounts
                      .where((a) => !a.archived)
                      .map((a) => (a.id, '${a.name} · ${a.currency}'))
                      .toList(),
                  (value) => setState(() {
                    _account = value;
                    _destination = null;
                  }),
                ),
                if (_kind == 'transfer')
                  _select(
                    'Destino',
                    _destination,
                    widget.accounts
                        .where(
                          (a) =>
                              !a.archived &&
                              a.id != _account &&
                              a.currency == source?.currency,
                        )
                        .map((a) => (a.id, a.name))
                        .toList(),
                    (value) => setState(() => _destination = value),
                  )
                else
                  _select(
                    'Categoría',
                    _category,
                    widget.categories
                        .where((c) => !c.archived && c.kind == _kind)
                        .map((c) => (c.id, c.name))
                        .toList(),
                    (value) => setState(() => _category = value),
                  ),
                TextField(
                  controller: _amount,
                  enabled: !_locked,
                  decoration: const InputDecoration(labelText: 'Importe'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                TextField(
                  controller: _note,
                  enabled: !_locked,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Nota',
                    counterText: '',
                  ),
                ),
                ListTile(
                  title: const Text('Fecha y hora local'),
                  subtitle: Text(formatDateTime(_date)),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: _locked
                      ? null
                      : () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: _date,
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2100, 12, 31),
                          );
                          if (date == null || !context.mounted) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(_date),
                          );
                          if (time != null && mounted) {
                            setState(
                              () => _date = DateTime(
                                date.year,
                                date.month,
                                date.day,
                                time.hour,
                                time.minute,
                              ),
                            );
                          }
                        },
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (_attempt != null && !_busy)
                  const Text(
                    'La respuesta no fue concluyente. Reintenta el mismo movimiento; si sales, revisa el historial antes de crear otro.',
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(
              _busy
                  ? 'Guardando…'
                  : _attempt != null
                  ? 'Reintentar'
                  : 'Guardar',
            ),
          ),
        ],
      ),
    );
  }
}
