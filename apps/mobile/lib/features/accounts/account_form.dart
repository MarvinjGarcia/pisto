import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/privacy.dart';
import '../../core/operation_id.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/searchable_picker.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';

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

  /// Mientras el usuario no elija el tipo, el nombre lo propone solo.
  bool _kindChosen = false;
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

  void _suggestKind() {
    if (_kindChosen || widget.account != null) return;
    final kind = suggestAccountKind(_name.text);
    if (kind != null && kind != _kind) setState(() => _kind = kind);
  }

  Future<void> _pickCurrency() async {
    final code = await showSearchablePicker<String>(
      context,
      title: 'Moneda de la cuenta',
      searchLabel: 'Buscar moneda',
      selected: _currency,
      items: [
        for (final currency in currencyCatalog)
          PickerItem(
            value: currency.code,
            title: '${currency.code} · ${currency.name}',
            search: currencySymbol(currency.code),
          ),
      ],
    );
    if (code != null && mounted) setState(() => _currency = code);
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
                onChanged: (_) => _suggestKind(),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        value.trim().length > 100
                    ? 'Escribe un nombre de 1 a 100 caracteres.'
                    : null,
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tipo de cuenta',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Define el icono y color con que reconocerás esta cuenta.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final entry in accountKindStyles.entries)
                    ChoiceChip(
                      avatar: Icon(
                        entry.value.icon,
                        size: 18,
                        color: _kind == entry.key
                            ? Theme.of(context).colorScheme.surface
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                      label: Text(entry.value.label),
                      selected: _kind == entry.key,
                      onSelected: _locked
                          ? null
                          : (_) => setState(() {
                              _kind = entry.key;
                              _kindChosen = true;
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (widget.account == null) ...[
                PickerField(
                  label: 'Moneda',
                  value: '$_currency · ${currencyName(_currency)}',
                  onTap: _locked ? null : _pickCurrency,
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
                  'Moneda: $_currency · Saldo actual: ${PrivacyScope.of(context).total(widget.account!.balance, _currency)}',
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
