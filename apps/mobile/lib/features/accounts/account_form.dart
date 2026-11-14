import 'package:flutter/material.dart';

import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/operation_id.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/content_transition.dart';
import '../../core/theme/pisto_theme.dart';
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
import 'account_color_picker.dart';

const _walletPalette = [
  PaletteColor('#35483c', 'Bosque'),
  PaletteColor('#2c3038', 'Grafito'),
  PaletteColor('#dcc99c', 'Arena'),
  PaletteColor('#2f6fb3', 'Azul'),
  PaletteColor('#8a5a9b', 'Violeta'),
  PaletteColor('#c2456b', 'Rosa'),
  PaletteColor('#167d8d', 'Petróleo'),
  PaletteColor('#368b72', 'Jade'),
  PaletteColor('#95b8a0', 'Salvia'),
  PaletteColor('#79a9d1', 'Cielo'),
  PaletteColor('#464d91', 'Índigo'),
  PaletteColor('#b4a1d8', 'Lavanda'),
  PaletteColor('#8c394d', 'Vino'),
  PaletteColor('#d77357', 'Terracota'),
  PaletteColor('#dd9842', 'Ámbar'),
  PaletteColor('#c5b9a9', 'Piedra'),
  PaletteColor('#f1e9dc', 'Marfil'),
  PaletteColor('#17191c', 'Negro'),
];

Future<bool?> showAccountEditor(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository repository,
  Account? account,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  constraints: const BoxConstraints(maxWidth: 640),
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  sheetAnimationStyle: AnimationStyle(
    duration: motionDuration(context, const Duration(milliseconds: 320)),
    reverseDuration: motionDuration(context, const Duration(milliseconds: 240)),
  ),
  builder: (_) => AccountForm(
    workspace: workspace,
    repository: repository,
    account: account,
  ),
);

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

  int _tab = 0;
  final _scroll = ScrollController();
  late final _balance = TextEditingController(
    text: widget.account == null
        ? ''
        : '${widget.account!.balance.isNegative ? '-' : ''}${widget.account!.balance.abs() ~/ BigInt.from(100)}.${(widget.account!.balance.abs() % BigInt.from(100)).toString().padLeft(2, '0')}',
  );
  late String _kind = widget.account?.kind ?? 'cash';
  late String _cardDesign = widget.account?.cardDesign ?? 'plain';

  /// Los controles del color personalizado (tono, saturación, brillo) se abren
  /// a petición; al editar una cuenta con un color fuera de la paleta, ya
  /// abiertos.
  /// El fondo elegido, para centrarlo en su fila al abrir el diseño.
  final _designKey = GlobalKey();

  late bool _customColor =
      widget.account?.color != null &&
      !_walletPalette.any((c) => c.hex == widget.account!.color!.toLowerCase());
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

  /// Cuánto se ha arrastrado la hoja hacia abajo (px).
  double _sheetDrag = 0;
  bool _dragging = false;

  /// Zona desde la que se arrastra para cerrar (cabecera y tarjeta). El gesto
  /// propio de la hoja de Flutter está apagado porque la cierra aunque se esté
  /// guardando; este respeta el guardado: mientras hay uno en curso, no cierra.
  Widget _dragZone({required Widget child}) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => setState(() => _dragging = true),
    onVerticalDragUpdate: (details) => setState(
      () => _sheetDrag = (_sheetDrag + details.delta.dy).clamp(0.0, 600.0),
    ),
    onVerticalDragEnd: (details) {
      final fast = (details.primaryVelocity ?? 0) > 700;
      final far = _sheetDrag > 120;
      setState(() => _dragging = false);
      if ((fast || far) && !_busy) {
        Navigator.of(context).maybePop(false);
      } else {
        setState(() => _sheetDrag = 0);
      }
    },
    onVerticalDragCancel: () => setState(() {
      _dragging = false;
      _sheetDrag = 0;
    }),
    child: child,
  );
  Future<void> _save() async {
    if (_busy ||
        !widget.workspace.canWrite ||
        widget.account?.archived == true ||
        !_validate()) {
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

  bool _validate() {
    if (_name.text.trim().isEmpty || _name.text.trim().length > 100) {
      setState(() => _tab = 0);
    } else {
      try {
        parseAmountMinor(
          widget.account == null ? _opening.text : _balance.text,
        );
      } on FormatException {
        setState(() => _tab = 0);
      }
    }
    return _form.currentState!.validate();
  }

  void _setColor(String color) => setState(() {
    _color = color;

    _styleChosen = true;
  });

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

    _scroll.dispose();
    super.dispose();
  }

  Account get _preview => Account(
    id: widget.account?.id ?? 'preview',
    name: _name.text.trim().isEmpty ? 'Tu cuenta' : _name.text.trim(),
    currency: _currency,
    balance: widget.account?.balance ?? BigInt.zero,
    included: _included,
    archived: false,
    kind: _kind,
    icon: _icon,
    color: _color,
    cardDesign: _cardDesign,
  );

  String? _amountError(String? value) {
    try {
      parseAmountMinor(value ?? '');
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  void _selectTab(int tab) {
    FocusScope.of(context).unfocus();
    setState(() => _tab = tab);
    // En «Diseño», el fondo elegido se centra en su fila (puede estar al final).
    if (tab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final chosen = _designKey.currentContext;
        final box = chosen?.findRenderObject();
        if (chosen != null && chosen.mounted && box != null) {
          // Solo la fila de fondos (horizontal): la hoja no se mueve.
          Scrollable.of(chosen).position.ensureVisible(
            box,
            alignment: .5,
            duration: motionDuration(
              context,
              const Duration(milliseconds: 260),
            ),
          );
        }
      });
    }
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: motionDuration(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final screen = MediaQuery.sizeOf(context);
    final duration = motionDuration(context, const Duration(milliseconds: 240));
    return PopScope(
      canPop: !_busy,
      child: AnimatedPadding(
        duration: duration,
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: keyboard),
        child: AnimatedContainer(
          // Sigue al dedo al arrastrar hacia abajo; si no llega, vuelve.
          duration: _dragging
              ? Duration.zero
              : motionDuration(context, PistoMotion.standard),
          curve: PistoMotion.curve,
          transform: Matrix4.translationValues(0, _sheetDrag, 0),
          width: 640,
          height: (screen.height * .92 - keyboard).clamp(240, screen.height),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  _dragZone(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 16, 12),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 32,
                              height: 4,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.outlineVariant,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.account == null
                                      ? 'Nueva cuenta'
                                      : 'Editar cuenta',
                                  style: theme.textTheme.titleLarge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Cerrar editor',
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.pop(context, false),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 0,
                            icon: Icon(Icons.account_balance_wallet_outlined),
                            label: Text('Cuenta'),
                          ),
                          ButtonSegment(
                            value: 1,
                            icon: Icon(Icons.palette_outlined),
                            label: Text('Diseño'),
                          ),
                        ],
                        selected: {_tab},
                        onSelectionChanged: _busy
                            ? null
                            : (value) => _selectTab(value.first),
                      ),
                    ),
                  ),
                  // La tarjeta queda fija arriba: al bajar a los colores y fondos
                  // se sigue viendo cómo queda. También se puede arrastrar
                  // desde ella para cerrar.
                  _dragZone(
                    child: AnimatedSize(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: keyboard > 0
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                              child: SizedBox(
                                height:
                                    108 +
                                    (MediaQuery.textScalerOf(context)
                                                    .scale(16) -
                                                16)
                                            .clamp(0, 100) *
                                        6,
                                child: AccountWalletCard(
                                  account: _preview,
                                  compact: true,
                                  dense: true,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                      child: Column(
                        children: [
                          ContentTransition(
                            changeKey: _tab,
                            child: Form(
                              key: _form,
                              child: Column(
                                children: [
                                  Offstage(
                                    offstage: _tab != 0,
                                    child: ExcludeFocus(
                                      excluding: _tab != 0,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          TextFormField(
                                            controller: _name,
                                            enabled: !_locked,
                                            maxLength: 100,
                                            textCapitalization:
                                                TextCapitalization.sentences,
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
                                          const SizedBox(height: 18),
                                          Text(
                                            'Tipo de cuenta',
                                            style: theme.textTheme.labelLarge,
                                          ),
                                          const SizedBox(height: 8),
                                          // Una sola fila que se desliza, en
                                          // lugar de chips apilados de uno en
                                          // uno.
                                          SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              spacing: 8,
                                              children: [
                                                for (final entry
                                                    in accountKindStyles
                                                        .entries)
                                                  ChoiceChip(
                                                    showCheckmark: false,
                                                    avatar: Icon(
                                                      entry.value.icon,
                                                      size: 18,
                                                      color: _kind == entry.key
                                                          ? theme
                                                                .colorScheme
                                                                .surface
                                                          : theme
                                                                .colorScheme
                                                                .onSurface,
                                                    ),
                                                    label: Text(
                                                      entry.value.label,
                                                    ),
                                                    selected:
                                                        _kind == entry.key,
                                                    onSelected: _locked
                                                        ? null
                                                        : (_) => _selectKind(
                                                            entry.key,
                                                          ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 18),
                                          if (widget.account == null) ...[
                                            PickerField(
                                              label: 'Moneda',
                                              value:
                                                  '$_currency · ${currencyName(_currency)}',
                                              onTap: _locked
                                                  ? null
                                                  : _pickCurrency,
                                            ),
                                            const SizedBox(height: 18),
                                            TextFormField(
                                              controller: _opening,
                                              enabled: !_locked,
                                              decoration: const InputDecoration(
                                                labelText: 'Saldo inicial',
                                                helperText: 'Puede ser negativo. Sin separadores de miles.',
                                                helperMaxLines: 3,
                                              ),
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                    signed: true,
                                                  ),
                                              validator: _amountError,
                                            ),
                                          ] else
                                            TextFormField(
                                              controller: _balance,
                                              enabled: !_locked,
                                              decoration: InputDecoration(
                                                labelText:
                                                    'Saldo actual · $_currency',
                                                helperText: 'La diferencia se registra como un ajuste de saldo.',
                                                helperMaxLines: 3,
                                              ),
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                    signed: true,
                                                  ),
                                              validator: _amountError,
                                            ),
                                          const SizedBox(height: 12),
                                          SwitchListTile.adaptive(
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Incluir en el saldo total',
                                            ),
                                            value: _included,
                                            onChanged: _locked
                                                ? null
                                                : (value) => setState(
                                                    () => _included = value,
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Offstage(
                                    offstage: _tab != 1,
                                    child: ExcludeFocus(
                                      excluding: _tab != 1,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          PickerField(
                                            label: 'Icono',
                                            value: categoryIconFor(_icon).label,
                                            leading: AccountDot(
                                              kind: _kind,
                                              icon: _icon,
                                              color: _color,
                                              size: 36,
                                            ),
                                            onTap: _locked ? null : _pickIcon,
                                          ),
                                          const SizedBox(height: 18),
                                          // Color: la paleta en una sola fila
                                          // que se desliza; el color a medida,
                                          // plegado detrás de «Personalizar».
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Color · ${paletteName(_color)}',
                                                  style: theme
                                                      .textTheme
                                                      .labelLarge,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              TextButton.icon(
                                                onPressed: _locked
                                                    ? null
                                                    : () => setState(
                                                        () => _customColor =
                                                            !_customColor,
                                                      ),
                                                icon: Icon(
                                                  _customColor
                                                      ? Icons.expand_less
                                                      : Icons.tune_rounded,
                                                  size: 18,
                                                ),
                                                label: const Text(
                                                  'Personalizar',
                                                ),
                                              ),
                                            ],
                                          ),
                                          SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: CategorySwatches(
                                              palette: _walletPalette,
                                              selected: _color,
                                              enabled: !_locked,
                                              onSelected: _setColor,
                                            ),
                                          ),
                                          AnimatedSize(
                                            duration: duration,
                                            curve: Curves.easeOutCubic,
                                            alignment: Alignment.topCenter,
                                            child: _customColor
                                                ? Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 8,
                                                        ),
                                                    child: AccountColorPicker(
                                                      color: _color,
                                                      enabled: !_locked,
                                                      onChanged: _setColor,
                                                    ),
                                                  )
                                                : const SizedBox(
                                                    width: double.infinity,
                                                  ),
                                          ),
                                          const SizedBox(height: 18),
                                          // Fondo: muestras reales del dibujo
                                          // sobre el color elegido, en una fila.
                                          Text(
                                            'Fondo de la tarjeta · ${accountCardDesigns[_cardDesign] ?? ''}',
                                            style: theme.textTheme.labelLarge,
                                          ),
                                          const SizedBox(height: 8),
                                          SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                for (final design
                                                    in accountCardDesigns
                                                        .entries)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          right: 6,
                                                        ),
                                                    child: Semantics(
                                                      key:
                                                          _cardDesign ==
                                                              design.key
                                                          ? _designKey
                                                          : null,
                                                      button: true,
                                                      selected:
                                                          _cardDesign ==
                                                          design.key,
                                                      label:
                                                          'Fondo ${design.value}',
                                                      excludeSemantics: true,
                                                      child: InkWell(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              14,
                                                            ),
                                                        onTap: _locked
                                                            ? null
                                                            : () => setState(
                                                                () =>
                                                                    _cardDesign =
                                                                        design
                                                                            .key,
                                                              ),
                                                        child: Column(
                                                          children: [
                                                            AccountCardSwatch(
                                                              color:
                                                                  accountDisplayColor(
                                                                    _kind,
                                                                    _color,
                                                                  ),
                                                              design:
                                                                  design.key,
                                                              selected:
                                                                  _cardDesign ==
                                                                  design.key,
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              design.value,
                                                              style: theme
                                                                  .textTheme
                                                                  .labelSmall
                                                                  ?.copyWith(
                                                                    fontWeight:
                                                                        _cardDesign ==
                                                                            design.key
                                                                        ? FontWeight
                                                                              .w700
                                                                        : FontWeight
                                                                              .w500,
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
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
                          if (_attempt != null && !_busy)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Text(
                                'El reintento conserva los mismos datos. Si cierras, verifica la lista antes de crear otro registro.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        // Con letra grande «Guardar» baja de renglón en vez de salirse.
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => Navigator.pop(context, false),
                            child: const Text('Cancelar'),
                          ),
                          // Del ancho de su texto (con un mínimo), a la derecha:
                          // no una barra amarilla de lado a lado.
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 132),
                            child: FilledButton(
                              style: compactButtonStyle,
                              onPressed: _busy ? null : _save,
                              child: ContentTransition(
                                changeKey: (_busy, _attempt != null),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_busy) ...[
                                      const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Text(
                                      _busy
                                          ? 'Guardando…'
                                          : _attempt != null
                                          ? 'Reintentar guardado'
                                          : 'Guardar',
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
