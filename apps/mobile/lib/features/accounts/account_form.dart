import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/money.dart';
import '../../core/operation_id.dart';
import '../workspaces/finance_repository.dart';

const accountKinds = {
  'cash': 'Efectivo',
  'bank': 'Cuenta bancaria',
  'credit': 'Tarjeta de crédito',
  'other': 'Otra',
};

class AccountForm extends StatefulWidget {
  const AccountForm({
    super.key,
    required this.workspace,
    required this.repository,
    this.account,
  });
  final Workspace workspace;
  final FinanceRepository repository;
  final Account? account;
  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _form = GlobalKey<FormState>();
  final _operation = operationId();
  late final TextEditingController _name = TextEditingController(
    text: widget.account?.name ?? '',
  );
  final _opening = TextEditingController(text: '0');
  late String _kind = widget.account?.kind ?? 'cash';
  late String _currency =
      widget.account?.currency ??
      (['HNL', 'USD', 'EUR'].contains(widget.workspace.currency)
          ? widget.workspace.currency
          : 'HNL');
  late bool _included = widget.account?.included ?? true;
  bool _busy = false;
  String? _error;
  Map<String, Object?>? _attempt;
  bool get _locked => _busy || _attempt != null;
  Future<void> _save() async {
    if (_busy ||
        !widget.workspace.canWrite ||
        widget.account?.archived == true ||
        !_form.currentState!.validate()) {
      return;
    }
    final data =
        _attempt ??
        {
          'name': _name.text.trim(),
          'kind': _kind,
          'includeInTotal': _included,
          if (widget.account == null) ...{
            'operationId': _operation,
            'currency': _currency,
            'openingBalanceMinor': parseAmountMinor(_opening.text),
          },
        };
    setState(() {
      _busy = true;
      _error = null;
      _attempt = data;
    });
    try {
      await widget.repository.saveAccount(
        widget.workspace.id,
        data,
        id: widget.account?.id,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (cause) {
      if (!mounted) return;
      setState(() {
        _error = cause is ApiException ? cause.message : 'No pudimos confirmar el guardado. Reintenta con los mismos datos.';
        if (cause is ApiException &&
            cause.status != null &&
            cause.status! >= 400 &&
            cause.status! < 500 &&
            cause.status != 409) {
          _attempt = null;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(widget.account == null ? 'Nueva cuenta' : 'Editar cuenta'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_locked,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  counterText: '',
                ),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        value.trim().length > 100
                    ? 'Escribe un nombre de 1 a 100 caracteres.'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Tipo de cuenta'),
                items: accountKinds.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: _locked
                    ? null
                    : (value) => setState(() => _kind = value!),
              ),
              const SizedBox(height: 16),
              if (widget.account == null) ...[
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Moneda'),
                  items: ['HNL', 'USD', 'EUR']
                      .map(
                        (code) =>
                            DropdownMenuItem(value: code, child: Text(code)),
                      )
                      .toList(),
                  onChanged: _locked
                      ? null
                      : (value) => setState(() => _currency = value!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _opening,
                  enabled: !_locked,
                  decoration: const InputDecoration(
                    labelText: 'Saldo inicial',
                    helperText: 'Puede ser negativo. Sin separadores de miles.',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  validator: (value) {
                    try {
                      parseAmountMinor(value ?? '');
                      return null;
                    } on FormatException catch (error) {
                      return error.message;
                    }
                  },
                ),
              ] else ...[
                Text(
                  'Moneda: $_currency · Saldo actual: ${formatMoney(widget.account!.balance, _currency)}',
                ),
                const Text(
                  'La moneda y el saldo inicial no se modifican al editar. Los saldos cambian mediante movimientos.',
                ),
              ],
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Incluir en el saldo total'),
                value: _included,
                onChanged: _locked
                    ? null
                    : (value) => setState(() => _included = value!),
              ),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_attempt != null && !_busy)
                const Text(
                  'El reintento conservará exactamente los mismos datos. Si cierras, verifica la lista antes de crear otro registro.',
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
            _busy
                ? 'Guardando…'
                : _attempt != null
                ? 'Reintentar guardado'
                : 'Guardar',
          ),
        ),
      ],
    ),
  );
}
