import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/operation_id.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/searchable_picker.dart';
import '../workspaces/finance_repository.dart';
import '../categories/category.dart';
import '../categories/category_icon_picker.dart';
import '../categories/category_icons.dart';
import '../categories/category_palette.dart';
import '../categories/category_swatches.dart';
import 'account_style.dart';
import 'account_wallet.dart';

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
  late final _balance = TextEditingController(
    text: widget.account == null
        ? ''
        : '${widget.account!.balance.isNegative ? '-' : ''}${widget.account!.balance.abs() ~/ BigInt.from(100)}.${(widget.account!.balance.abs() % BigInt.from(100)).toString().padLeft(2, '0')}',
  );
  late String _kind = widget.account?.kind ?? 'cash';
  late String _cardDesign = widget.account?.cardDesign ?? 'plain';
  late String _icon =
      widget.account?.icon ??
      accountDefaultIcon(widget.account?.kind ?? 'cash');
  late String _color =
      widget.account?.color ??
      accountDefaultColor(widget.account?.kind ?? 'cash');
  late String _currency =
      widget.account?.currency ??
      (['HNL', 'USD', 'EUR'].contains(widget.workspace.currency)
          ? widget.workspace.currency
          : 'HNL');
  late bool _included = widget.account?.included ?? true;

  /// Mientras el usuario no elija el tipo, el nombre lo propone solo.
  bool _kindChosen = false;
  late bool _styleChosen =
      widget.account?.icon != null || widget.account?.color != null;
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
          'icon': _icon,
          'color': _color,
          'cardDesign': _cardDesign,
          'includeInTotal': _included,
          if (widget.account == null) ...{
            'operationId': _operation,
            'currency': _currency,
            'openingBalanceMinor': parseAmountMinor(_opening.text),
          } else if (parseAmountMinor(_balance.text) !=
              widget.account!.balance.toString()) ...{
            'balanceMinor': parseAmountMinor(_balance.text),
            'expectedBalanceMinor': widget.account!.balance.toString(),
            'adjustmentOperationId': _operation,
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
    if (kind != null && kind != _kind) {
      setState(() {
        _kind = kind;
        if (!_styleChosen) {
          _icon = accountDefaultIcon(kind);
          _color = accountDefaultColor(kind);
        }
      });
    }
  }

  void _selectKind(String kind) => setState(() {
    _kind = kind;
    _kindChosen = true;
    if (!_styleChosen) {
      _icon = accountDefaultIcon(kind);
      _color = accountDefaultColor(kind);
    }
  });

  Future<void> _pickIcon() async {
    final icon = await showCategoryIconPicker(
      context,
      selected: _icon,
      color: categoryColor(_color),
    );
    if (icon != null && mounted) {
      setState(() {
        _icon = icon;
        _styleChosen = true;
      });
    }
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
    _balance.dispose();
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
                onChanged: (_) {
                  _suggestKind();
                  setState(() {});
                },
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
                      'Describe qué clase de cuenta es. El aspecto se puede personalizar debajo.',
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
                          : (_) => _selectKind(entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Apariencia',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height:
                    190 +
                    (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(
                          0,
                          100,
                        ) *
                        6,
                child: AccountWalletCard(
                  account: Account(
                    id: widget.account?.id ?? 'preview',
                    name: _name.text.trim().isEmpty
                        ? 'Tu cuenta'
                        : _name.text.trim(),
                    currency: _currency,
                    balance: widget.account?.balance ?? BigInt.zero,
                    included: _included,
                    archived: false,
                    kind: _kind,
                    icon: _icon,
                    color: _color,
                    cardDesign: _cardDesign,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              PickerField(
                label: 'Icono',
                value: categoryIconFor(_icon).label,
                leading: AccountDot(
                  kind: _kind,
                  icon: _icon,
                  color: _color,
                  size: 38,
                ),
                onTap: _locked ? null : _pickIcon,
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Color · ${paletteName(_color)}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const SizedBox(height: 4),
              CategorySwatches(
                selected: _color,
                enabled: !_locked,
                onSelected: (color) => setState(() {
                  _color = color;
                  _styleChosen = true;
                }),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Fondo de la tarjeta',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final design in accountCardDesigns.entries)
                    ChoiceChip(
                      label: Text(design.value),
                      selected: _cardDesign == design.key,
                      onSelected: _locked
                          ? null
                          : (_) => setState(() => _cardDesign = design.key),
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
                TextFormField(
                  controller: _balance,
                  enabled: !_locked,
                  decoration: InputDecoration(
                    labelText: 'Saldo actual · $_currency',
                    helperText: 'La diferencia se registra como ingreso o gasto por ajuste de saldo.',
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
              ],
              TextFormField(
                key: ValueKey('custom-color-$_color'),
                initialValue: _color,
                enabled: !_locked,
                maxLength: 7,
                decoration: const InputDecoration(
                  labelText: 'Color personalizado',
                  helperText: 'Código hexadecimal, por ejemplo #35483C',
                  counterText: '',
                ),
                validator: (value) =>
                    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value ?? '')
                    ? null
                    : 'Usa un color como #35483C.',
                onChanged: (value) {
                  if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
                    setState(() {
                      _color = value;
                      _styleChosen = true;
                    });
                  }
                },
              ),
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
