import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/amount_input.dart';
import '../../core/api/api_client.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/motion/content_transition.dart';
import '../../core/motion/motion.dart';
import '../../core/operation_id.dart';
import '../../core/privacy.dart';
import '../../core/theme/pisto_theme.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/discard_confirmation.dart';
import '../../core/widgets/picker_field.dart';
import '../../core/widgets/pisto_loader.dart';
import '../../core/widgets/row_card.dart';
import '../categories/category.dart';
import '../categories/category_icon_picker.dart';
import '../categories/category_icons.dart';
import '../categories/category_palette.dart';
import '../categories/category_swatches.dart';
import '../movements/amount_keypad.dart';
import '../workspaces/finance_repository.dart';
import 'account_color_picker.dart';
import 'account_style.dart';
import 'account_wallet.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

/// Abre la hoja de crear o editar una cuenta. Devuelve true si se guardó, false
/// si no se intentó y null si no se sabe (no llegó la respuesta).
Future<bool?> showAccountEditor(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository repository,
  Account? account,
  UsageStore? usage,
}) async {
  var attempted = false;
  final saved = await showPistoSheet<bool>(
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
      reverseDuration: motionDuration(
        context,
        const Duration(milliseconds: 240),
      ),
    ),
    builder: (_) => AccountForm(
      workspace: workspace,
      repository: repository,
      account: account,
      usage: usage,
      onAttempt: () => attempted = true,
    ),
  );
  if (saved == true) return true;
  return attempted ? null : false;
}

/// Crear o editar una cuenta. La tarjeta de arriba se va pintando con lo que se
/// escribe; su botón «Diseño» lleva al icono, el color y el fondo. El saldo se
/// escribe con el teclado de importes de la app, siempre en positivo: si es lo que
/// se debe, lo dice la pregunta («¿Cuánto debes hoy?») y no un signo.
class AccountForm extends StatefulWidget {
  const AccountForm({
    super.key,
    required this.workspace,
    required this.repository,
    this.account,
    this.usage,
    this.onAttempt,
  });
  final Workspace workspace;
  final FinanceRepository repository;
  final Account? account;
  final UsageStore? usage;

  /// Se va a guardar: desde aquí el servidor pudo cambiar aunque no conteste.
  final VoidCallback? onAttempt;
  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();

  /// La de este intento; cambia si el servidor lo rechazó porque el saldo ya era
  /// otro, y entonces el siguiente es un ajuste distinto.
  String _operation = operationId();

  /// La cuenta como la tiene el servidor, hasta donde se sabe. Null al crear.
  late Account? _original = widget.account;
  bool get _creating => widget.account == null;

  late final _name = TextEditingController(text: widget.account?.name ?? '');

  // ---------------------------------------------------------------- importe

  /// El saldo sin signo, con comas («18,450.00»).
  final _amount = TextEditingController();
  final _amountFocus = FocusNode();
  final _amountKey = GlobalKey();

  /// Hasta billones: hay saldos en monedas de mucha cifra.
  static const _formatter = GroupedAmountFormatter(maxIntegerDigits: 13);

  /// Lo escrito es lo que se debe (o el saldo está en negativo).
  late bool _negative = _creating || widget.account!.balance == BigInt.zero
      ? _kind == 'credit'
      : widget.account!.balance.isNegative;

  /// La persona dijo si debe o tiene: ya no lo cambia el tipo de cuenta.
  bool _signChosen = false;

  /// Los saldos están ocultos: ni el que tiene ni el ajuste se enseñan.
  late bool _hidden;

  /// El saldo cambió en el servidor y no se pudo leer el nuevo.
  bool _stale = false;

  // ----------------------------------------------------------------- diseño

  bool _design = false;

  /// El fondo elegido, para centrarlo en su fila al abrir el diseño.
  final _designKey = GlobalKey();
  late String _kind = widget.account?.kind ?? 'cash';
  late String _cardDesign = widget.account?.cardDesign ?? 'plain';

  /// Los controles del color personalizado (tono, saturación, brillo) se abren
  /// a petición; al editar una cuenta con un color fuera de la paleta, ya
  /// abiertos.
  late bool _customColor =
      widget.account?.color != null &&
      !cardPalette.any((c) => c.hex == widget.account!.color!.toLowerCase());
  late String _icon = widget.account?.icon ?? accountDefaultIcon(_kind);
  late String _color = widget.account?.color ?? accountDefaultColor(_kind);
  late String _currency =
      widget.account?.currency ??
      (accountCurrencies.contains(widget.workspace.currency)
          ? widget.workspace.currency
          : accountCurrencies.first);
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

  bool _started = false;
  late Object _untouched;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _hidden = PrivacyScope.of(context).hideTotals;
    if (_hidden && !_creating) {
      // El signo también delataría que se debe: se propone el del tipo.
      _negative = _kind == 'credit';
    } else if (!_creating) {
      _amount.text = _written(_original!.balance);
    }
    _untouched = _state;
    _amountFocus.addListener(_onAmountFocus);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _amountFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Un saldo como se escribe en el campo: sin signo ni símbolo.
  static String _written(BigInt minor) {
    final cents = (minor.abs() % BigInt.from(100)).toString().padLeft(2, '0');
    return groupAmount('${minor.abs() ~/ BigInt.from(100)}.$cents');
  }

  /// Lo escrito, en centavos y sin signo; null si está vacío.
  BigInt? get _typed {
    final raw = ungroupAmount(_amount.text).replaceFirst(RegExp(r'\.$'), '');
    return raw.isEmpty ? null : BigInt.parse(parseAmountMinor(raw));
  }

  /// El saldo con el que quedará la cuenta. Vacío: cero al crear; al editar, el
  /// que tiene.
  BigInt get _target {
    final typed = _typed;
    if (typed == null) return _original?.balance ?? BigInt.zero;
    return _negative ? -typed : typed;
  }

  /// Todo lo que se puede cambiar aquí: si es otro que al abrir, hay algo que
  /// perder.
  Object get _state => (
    _name.text.trim(),
    _kind,
    _currency,
    _target,
    _included,
    _icon,
    _color,
    _cardDesign,
  );
  bool get _dirty => _state != _untouched;

  // ---------------------------------------------------------------- cerrar

  /// Zona desde la que se arrastra para cerrar (cabecera y tarjeta). El gesto
  /// propio de la hoja de Flutter está apagado porque la cierra sin preguntar y
  /// aunque se esté guardando.
  Widget _dragZone({required Widget child}) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => setState(() => _dragging = true),
    onVerticalDragUpdate: (details) => setState(
      () => _sheetDrag = (_sheetDrag + details.delta.dy).clamp(0.0, 600.0),
    ),
    onVerticalDragEnd: (details) {
      final fast = (details.primaryVelocity ?? 0) > 700;
      final close = (fast || _sheetDrag > 120) && !_busy;
      setState(() {
        _dragging = false;
        // Si va a preguntar, la hoja vuelve a su sitio mientras tanto.
        if (!close || _dirty || _attempt != null) _sheetDrag = 0;
      });
      if (close) _close();
    },
    onVerticalDragCancel: () => setState(() {
      _dragging = false;
      _sheetDrag = 0;
    }),
    child: child,
  );

  /// Cierra la hoja; si hay algo que perder (o no se sabe si se guardó), pregunta.
  Future<void> _close() async {
    if (_busy) return;
    if (_attempt != null || _dirty) {
      final discard = await confirmDiscard(
        context,
        message: _attempt != null
            ? _creating
                  ? 'No sabemos si la cuenta llegó a guardarse. Búscala en la lista antes de crearla otra vez.'
                  : 'No sabemos si los cambios llegaron a guardarse. Revisa la cuenta al salir.'
            : _creating
            ? 'La cuenta aún no se ha guardado.'
            : 'Los cambios de «${widget.account!.name}» no se han guardado.',
      );
      if (!discard || !mounted) return;
    }
    Navigator.pop(context, false);
  }

  /// El gesto o el botón de volver del teléfono: primero sale del diseño; luego,
  /// cierra como la «×».
  void _onBack(bool didPop, Object? _) {
    if (didPop || _busy) return;
    _design ? _showDesign(false) : _close();
  }

  // --------------------------------------------------------------- guardar

  Future<void> _save() async {
    if (_busy ||
        !widget.workspace.canWrite ||
        widget.account?.archived == true ||
        !_validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (_stale) {
      setState(() => _busy = true);
      await _reread();
      if (mounted) setState(() => _busy = false);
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
          if (_creating) ...{
            'operationId': _operation,
            'currency': _currency,
            'openingBalanceMinor': _target.toString(),
          } else if (_target != _original!.balance) ...{
            'balanceMinor': _target.toString(),
            'expectedBalanceMinor': _original!.balance.toString(),
            'adjustmentOperationId': _operation,
          },
        };
    widget.onAttempt?.call();
    setState(() {
      _busy = true;
      _error = null;
      _attempt = data;
    });
    try {
      final saved = await widget.repository.saveAccount(
        widget.workspace.id,
        data,
        id: widget.account?.id,
      );
      // Elegir «Otra» es una respuesta: no se vuelve a pedir que la clasifique.
      if (_kind == 'other' && (_creating || _kindChosen)) {
        await widget.usage?.addOtherAccounts(widget.workspace.id, [saved.id]);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (cause) {
      if (!mounted) return;
      final status = cause is ApiException ? cause.status : null;
      if (status == 409 && data.containsKey('balanceMinor')) {
        // Hubo otro movimiento mientras tanto: repetir lo mismo fallaría siempre.
        await _reread();
        return;
      }
      setState(() {
        _error = cause is ApiException ? cause.message : 'No pudimos confirmar el guardado. Reintenta con los mismos datos.';
        if (status != null && status >= 400 && status < 500 && status != 409) {
          _attempt = null;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// El saldo ya no es el que se vio al abrir: lee el nuevo y deja lo escrito tal
  /// cual, para que se vea de cuánto sería ahora el ajuste.
  Future<void> _reread() async {
    Account? fresh;
    var read = false;
    try {
      final all = await widget.repository.accounts(widget.workspace.id);
      fresh = all.where((a) => a.id == widget.account!.id).firstOrNull;
      read = true;
    } catch (_) {
      /* Se dice abajo y se vuelve a leer al guardar. */
    }
    if (!mounted) return;
    setState(() {
      _attempt = null;
      _operation = operationId();
      _stale = !read;
      if (!read) {
        _error = 'El saldo cambió mientras editabas y no pudimos leer el nuevo. Toca «Guardar» para volver a leerlo.';
      } else if (fresh == null || fresh.archived) {
        _stale = true;
        _error = 'Esta cuenta ya no está abierta. Cierra y revisa la lista.';
      } else {
        _original = fresh;
        _error = _hidden
            ? 'El saldo cambió mientras editabas. Revísalo y guarda otra vez.'
            : 'El saldo cambió mientras editabas: ahora es ${formatAmount(fresh.balance, _currency)}. Revisa el ajuste y guarda otra vez.';
      }
    });
  }

  bool _validate() {
    final valid = _form.currentState!.validate();
    if (!valid && _design) _showDesign(false);
    return valid;
  }

  // ----------------------------------------------------------- lo que elige

  void _setColor(String color) => setState(() {
    _color = color;
    _styleChosen = true;
  });

  void _applyKind(String kind) {
    _kind = kind;
    if (!_styleChosen) {
      _icon = accountDefaultIcon(kind);
      _color = accountDefaultColor(kind);
    }
    // En una tarjeta de crédito se empieza por lo que se debe. Una cuenta con
    // saldo ya tiene su signo.
    if (!_signChosen &&
        (_creating || _hidden || _original!.balance == BigInt.zero)) {
      _negative = kind == 'credit';
    }
  }

  void _suggestKind() {
    if (_kindChosen || !_creating) return;
    final kind = suggestAccountKind(_name.text);
    if (kind != null && kind != _kind) setState(() => _applyKind(kind));
  }

  void _selectKind(String kind) => setState(() {
    _kindChosen = true;
    _applyKind(kind);
  });

  /// «Grafito» si es uno de los de tarjeta; si no, el de la paleta.
  String get _colorName =>
      cardPalette
          .where((c) => c.hex == _color.toLowerCase())
          .firstOrNull
          ?.name ??
      paletteName(_color);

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

  void _flipSign() => setState(() {
    _negative = !_negative;
    _signChosen = true;
  });

  /// El teclado de la hoja sale al tocar el saldo, que se queda a la vista y
  /// entero seleccionado: lo primero que se teclea lo reemplaza.
  void _onAmountFocus() {
    setState(() {});
    if (!_amountFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = _amountKey.currentContext;
      if (!mounted || field == null || !_amountFocus.hasFocus) return;
      _amount.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _amount.text.length,
      );
      Scrollable.ensureVisible(
        field,
        alignment: .5,
        duration: motionDuration(context, const Duration(milliseconds: 200)),
      );
    });
  }

  void _keypad(String key) {
    final next = applyAmountKey(_amount.value, key, formatter: _formatter);
    if (next == _amount.value) return;
    setState(() => _amount.value = next);
  }

  /// Un «-» pegado o de un teclado físico dice que el saldo es negativo.
  TextEditingValue _readSign(TextEditingValue old, TextEditingValue next) {
    if (!next.text.contains(RegExp('[-−]'))) return next;
    if (!_negative) _flipSign();
    final text = next.text.replaceAll(RegExp('[-−]'), '');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Account get _preview => Account(
    id: widget.account?.id ?? 'preview',
    name: _name.text.trim().isEmpty ? 'Tu cuenta' : _name.text.trim(),
    currency: _currency,
    balance: _target,
    included: _included,
    archived: false,
    kind: _kind,
    icon: _icon,
    color: _color,
    cardDesign: _cardDesign,
  );

  void _showDesign(bool design) {
    FocusScope.of(context).unfocus();
    setState(() => _design = design);
    // El fondo elegido se centra en su fila (puede estar al final).
    if (design) {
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
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // --------------------------------------------------------------- pantalla

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final screen = MediaQuery.sizeOf(context);
    final duration = motionDuration(context, const Duration(milliseconds: 240));
    final large = largeText(context);
    final typing = _amountFocus.hasFocus && !_locked && keyboard == 0;
    // Con un teclado abierto manda lo que se escribe: la tarjeta solo se queda
    // si aun así sobra sitio.
    final card = keyboard == 0 && !(typing && (large || screen.height < 720));
    return PopScope(
      canPop: !_busy && !_design && !_dirty && _attempt == null,
      onPopInvokedWithResult: _onBack,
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
                  _dragZone(child: _header(theme)),
                  // La tarjeta queda fija arriba: al bajar a los colores y
                  // fondos se sigue viendo cómo queda. También se puede
                  // arrastrar desde ella para cerrar.
                  _dragZone(
                    child: AnimatedSize(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: card
                          ? _card()
                          : const SizedBox(width: double.infinity),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ContentTransition(
                            changeKey: _design,
                            child: Form(
                              key: _form,
                              child: Column(
                                children: [
                                  _section(!_design, _data(theme)),
                                  _section(_design, _look(theme, duration)),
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
                                'El reintento conserva los mismos datos.',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (typing)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: AmountKeypad(
                        onKey: _keypad,
                        keyHeight: large ? 56 : 46,
                      ),
                    ),
                  const Divider(height: 1),
                  _actions(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(bool shown, List<Widget> children) => Offstage(
    offstage: !shown,
    child: ExcludeFocus(
      excluding: !shown,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _header(ThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 16, 8),
    child: Column(
      children: [
        Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: theme.colorScheme.outlineVariant,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                _creating ? 'Nueva cuenta' : 'Editar cuenta',
                style: theme.textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Cerrar editor',
              onPressed: _busy ? null : _close,
              icon: const Icon(LucideIcons.x),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _card() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
    child: SizedBox(
      height:
          122 +
          (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 100) * 6,
      width: double.infinity,
      child: AccountWalletCard(
        account: _preview,
        // Va y vuelve entre los datos y el diseño de la tarjeta.
        action: (ink, base) => FilledButton.icon(
          onPressed: _busy ? null : () => _showDesign(!_design),
          style: FilledButton.styleFrom(
            foregroundColor: base,
            backgroundColor: ink,
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.fromLTRB(11, 6, 13, 6),
            visualDensity: VisualDensity.standard,
            shape: const StadiumBorder(),
            textStyle: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          icon: Icon(
            _design ? LucideIcons.check : LucideIcons.palette,
            size: 15,
          ),
          label: Text(_design ? 'Listo' : 'Diseño'),
        ),
      ),
    ),
  );

  List<Widget> _data(ThemeData theme) => [
    TextFormField(
      controller: _name,
      enabled: !_locked,
      maxLength: 100,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Nombre', counterText: ''),
      onChanged: (_) {
        _suggestKind();
        setState(() {});
      },
      validator: (value) =>
          value == null || value.trim().isEmpty || value.trim().length > 100
          ? 'Escribe un nombre de 1 a 100 caracteres.'
          : null,
    ),
    const SizedBox(height: 14),
    // Los cinco tipos enteros, en los renglones que hagan falta.
    Semantics(
      label: 'Tipo de cuenta',
      container: true,
      explicitChildNodes: true,
      child: Wrap(
        spacing: 8,
        // Con letra grande los chips llenan su alto y se tocarían.
        runSpacing: largeText(context) ? 8 : 0,
        children: [
          for (final MapEntry(:key, value: style) in accountKindStyles.entries)
            ChoiceChip(
              showCheckmark: false,
              avatar: Icon(
                style.icon,
                size: 17,
                color: _kind == key
                    ? theme.colorScheme.surface
                    : theme.colorScheme.onSurface,
              ),
              label: Text(style.short),
              selected: _kind == key,
              onSelected: _locked ? null : (_) => _selectKind(key),
            ),
        ],
      ),
    ),
    const SizedBox(height: 14),
    KeyedSubtree(key: _amountKey, child: _balance(theme)),
    const SizedBox(height: 8),
    SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: const Text('Suma a tu total'),
      value: _included,
      onChanged: _locked ? null : (value) => setState(() => _included = value),
    ),
  ];

  Widget _balance(ThemeData theme) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final figure = theme.textTheme.headlineMedium?.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final credit = _kind == 'credit';
    final question = switch ((credit, _negative)) {
      (true, true) => '¿Cuánto debes hoy?',
      (true, false) => '¿Cuánto tienes a favor?',
      (false, false) => '¿Cuánto hay hoy?',
      (false, true) => '¿De cuánto es el saldo negativo?',
    };
    final flip = switch ((credit, _negative)) {
      (true, true) => 'Tengo saldo a favor',
      (true, false) => 'Debo dinero',
      (false, false) => 'Está en negativo',
      (false, true) => 'Está en positivo',
    };
    final note = _adjustment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(question, style: theme.textTheme.labelLarge)),
            if (_creating) _currencyMenu(theme),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${currencySymbol(_currency)} ',
                style: figure?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: TextFormField(
                controller: _amount,
                focusNode: _amountFocus,
                enabled: !_locked,
                // El del teléfono no sale: se escribe con el de la hoja.
                keyboardType: TextInputType.none,
                style: figure,
                inputFormatters: [
                  TextInputFormatter.withFunction(_readSign),
                  _formatter,
                ],
                decoration: InputDecoration(
                  hintText: _hidden && !_creating ? maskedAmount : '0.00',
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  border: const UnderlineInputBorder(),
                  enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                      color: theme.colorScheme.onSurface,
                      width: 2,
                    ),
                  ),
                  errorMaxLines: 3,
                ),
                onChanged: (_) => setState(() {}),
                // Oculto y vacío es «déjalo como está».
                validator: (value) =>
                    !_creating && !_hidden && (value ?? '').isEmpty
                    ? 'Escribe cuánto hay; si no hay nada, 0.'
                    : null,
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: _locked ? null : _flipSign,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          child: Text(flip),
        ),
        if (note != null)
          Semantics(liveRegion: true, child: Text(note, style: muted)),
      ],
    );
  }

  /// De cuánto será el ajuste, antes de guardar: el servidor lo anota como un
  /// ingreso o un gasto.
  String? get _adjustment {
    if (_creating) return null;
    if (_hidden) {
      return _typed == null
          ? 'Déjalo vacío para no cambiarlo.'
          : 'Al guardar, la diferencia se anota como un ajuste.';
    }
    final delta = _target - _original!.balance;
    if (delta == BigInt.zero) {
      return 'Si lo cambias, la diferencia se anota como un ajuste.';
    }
    return 'Al guardar se anota un ajuste de ${formatAmount(delta, _currency, signed: true)}, como ${delta.isNegative ? 'gasto' : 'ingreso'}.';
  }

  /// Solo las monedas que el servidor acepta en una cuenta.
  Widget _currencyMenu(ThemeData theme) => PopupMenuButton<String>(
    tooltip: 'Moneda de la cuenta',
    enabled: !_locked,
    initialValue: _currency,
    onSelected: (code) => setState(() => _currency = code),
    itemBuilder: (_) => [
      for (final code in accountCurrencies)
        PopupMenuItem(
          value: code,
          child: Text('$code · ${currencyName(code)}'),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _currency,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(LucideIcons.chevronDown, size: 17),
        ],
      ),
    ),
  );

  List<Widget> _look(ThemeData theme, Duration duration) => [
    PickerField(
      label: 'Icono',
      value: categoryIconFor(_icon).label,
      leading: AccountDot(kind: _kind, icon: _icon, color: _color, size: 36),
      onTap: _locked ? null : _pickIcon,
    ),
    const SizedBox(height: 18),
    // Color: la paleta en una sola fila que se desliza; el color a medida,
    // plegado detrás de «Personalizar».
    Row(
      children: [
        Expanded(
          child: Text('Color · $_colorName', style: theme.textTheme.labelLarge),
        ),
        TextButton.icon(
          onPressed: _locked
              ? null
              : () => setState(() => _customColor = !_customColor),
          icon: Icon(
            _customColor
                ? LucideIcons.chevronUp
                : LucideIcons.slidersHorizontal,
            size: 18,
          ),
          label: const Text('Personalizar'),
        ),
      ],
    ),
    SwatchRow(
      palette: cardPalette,
      selected: _color,
      enabled: !_locked,
      onSelected: _setColor,
    ),
    AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _customColor
          ? Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AccountColorPicker(
                color: _color,
                enabled: !_locked,
                onChanged: _setColor,
              ),
            )
          : const SizedBox(width: double.infinity),
    ),
    const SizedBox(height: 18),
    // Fondo: muestras reales del dibujo sobre el color elegido, en una fila.
    Text(
      'Fondo de la tarjeta · ${accountCardDesigns[_cardDesign] ?? ''}',
      style: theme.textTheme.labelLarge,
    ),
    const SizedBox(height: 8),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          for (final MapEntry(:key, value: name) in accountCardDesigns.entries)
            _background(theme, key, name, selected: _cardDesign == key),
        ],
      ),
    ),
  ];

  Widget _background(
    ThemeData theme,
    String design,
    String name, {
    required bool selected,
  }) => Semantics(
    key: selected ? _designKey : null,
    button: true,
    selected: selected,
    label: 'Fondo $name',
    excludeSemantics: true,
    child: Sinks(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _locked ? null : () => setState(() => _cardDesign = design),
        child: Column(
          children: [
            AccountCardSwatch(
              color: accountDisplayColor(_kind, _color),
              design: design,
              selected: selected,
            ),
            const SizedBox(height: 4),
            Text(
              name,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _actions() => Padding(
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
            onPressed: _busy ? null : _close,
            child: const Text('Cancelar'),
          ),
          // Del ancho de su texto (con un mínimo), a la derecha: no una barra
          // amarilla de lado a lado.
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
                      const PistoLoader(size: 16),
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
  );
}
