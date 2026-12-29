import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/phone_unlock.dart';
import '../../core/auth/workspace_protection.dart';
import '../../core/catalogs/currencies.dart';
import '../../core/operation_id.dart';
import '../accounts/account_style.dart' show cardPalette;
import '../categories/category.dart' show categoryColor;
import '../categories/category_icon_picker.dart';
import '../categories/category_swatches.dart';
import '../profile/form_sheet.dart';
import 'finance_repository.dart';
import 'space_style.dart';
import 'workspace_repository.dart';
import '../../core/widgets/pressable.dart';

/// Cómo quedó un espacio. [protect]: es nuevo y se pidió protegerlo; se hace al
/// entrar en él, para no pedir la huella dos veces.
typedef SpaceSaved = ({Workspace space, bool protect});

/// Quién puede cambiar el nombre y la moneda de un espacio, que son de todos.
bool canEditSpace(Workspace space) => ['owner', 'admin'].contains(space.role);

/// Crear un espacio o editar uno: su nombre y su moneda, que los guarda el
/// servidor, y su color, su icono y su candado, que son de este teléfono. Se cierra
/// con [SpaceSaved], o con nada si no se guardó.
class SpaceForm extends StatefulWidget {
  const SpaceForm({
    super.key,
    required this.repository,
    required this.styles,
    this.space,
    this.currency,
    this.protection,
    this.onUnsure,
  });

  /// Sin él solo se cambia lo de este teléfono.
  final WorkspaceRepository? repository;
  final SpaceStyles styles;

  /// El que se edita; nulo, uno nuevo.
  final Workspace? space;

  /// La moneda con que empieza uno nuevo.
  final String? currency;
  final WorkspaceProtection? protection;

  /// Se intentó guardar y no se sabe si el servidor llegó a hacerlo.
  final VoidCallback? onUnsure;

  @override
  State<SpaceForm> createState() => _SpaceFormState();
}

class _SpaceFormState extends State<SpaceForm> {
  final String _operation = operationId();
  late final _space = widget.space;
  late final _style = widget.styles.chosen(_space?.id);
  late final _name = TextEditingController(text: _space?.name ?? '');
  late String? _icon = _style.icon, _color = _style.color;
  late final String _firstCurrency =
      _space?.currency ??
      (accountCurrencies.contains(widget.currency)
          ? widget.currency!
          : accountCurrencies.first);
  late String _currency = _firstCurrency;
  late bool _protect = _protected;
  bool _defaults = true, _busy = false;

  /// Se pidió crearlo y no llegó respuesta: solo se puede repetir lo mismo, que no
  /// lo duplica.
  bool _unsure = false;
  String? _error, _nameError, _protectError;

  bool get _creating => _space == null;
  bool get _shared =>
      widget.repository != null && (_creating || canEditSpace(_space!));
  bool get _locked => _busy || _unsure;

  /// Si está protegido ahora. Uno que aún no existe, no.
  bool get _protected =>
      !_creating && widget.protection?.isProtected(_space!.id) == true;
  bool get _renamed => _name.text.trim() != (_space?.name ?? '');
  bool get _dirty =>
      _unsure ||
      _renamed ||
      _currency != _firstCurrency ||
      _icon != _style.icon ||
      _color != _style.color ||
      _protect != _protected ||
      !_defaults;

  SpaceLook get _look => (
    icon: _icon ?? suggestSpaceIcon(_name.text),
    color: _color ?? widget.styles.defaultColor(_space?.id),
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (_shared && name.isEmpty) {
      setState(() => _nameError = 'Escribe un nombre.');
      return;
    }
    setState(() {
      _busy = true;
      _error = _protectError = null;
    });
    try {
      final saved = _creating ? await _create(name) : await _update(name);
      if (saved == null || !mounted) return;
      await widget.styles.save(saved.id, (icon: _icon, color: _color));
      if (!mounted) return;
      Navigator.pop<SpaceSaved>(context, (
        space: saved,
        protect: _creating && _protect,
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Un error que se sabe que no guardó nada: se puede corregir y volver a probar.
  static bool _rejected(Object cause) =>
      cause is ApiException &&
      (cause.status ?? 0) >= 400 &&
      cause.status! < 500;

  static String _text(Object cause, String fallback) =>
      cause is ApiException ? cause.message : fallback;

  Future<Workspace?> _create(String name) async {
    try {
      return await widget.repository!.create(
        _operation,
        name,
        _currency,
        _defaults,
      );
    } catch (cause) {
      final rejected = _rejected(cause);
      if (!rejected) widget.onUnsure?.call();
      if (!mounted) return null;
      setState(() {
        // Tras una duda, solo un «esos datos no valen» asegura que no se creó.
        _unsure =
            !rejected ||
            (_unsure && ![400, 422].contains((cause as ApiException).status));
        _error = rejected ? _text(cause, 'No pudimos crear el espacio.') : 'No sabemos si llegó a crearse. Reintenta: con los mismos datos no se duplica.';
      });
      return null;
    }
  }

  Future<Workspace?> _update(String name) async {
    final space = _space!, protection = widget.protection;
    // Primero el candado: necesita la huella, y si no se confirma no se guarda
    // nada a medias.
    if (protection != null && _protect != _protected) {
      await protection.setProtected(space.id, _protect);
      if (!mounted) return null;
      if (_protect != _protected) {
        setState(
          () => _protectError =
              protection.message ?? 'No se confirmó. Inténtalo otra vez.',
        );
        return null;
      }
    }
    if (!_shared || (!_renamed && _currency == _firstCurrency)) return space;
    try {
      await widget.repository!.update(space.id, name, _currency);
      return Workspace(
        id: space.id,
        name: name,
        currency: _currency,
        role: space.role,
      );
    } catch (cause) {
      if (!_rejected(cause)) widget.onUnsure?.call();
      if (mounted) {
        setState(
          () => _error = _rejected(cause)
              ? _text(cause, 'No pudimos guardar los cambios.')
              : 'No pudimos confirmar los cambios. Revisa tu conexión y guarda otra vez.',
        );
      }
      return null;
    }
  }

  Future<void> _pickIcon() async {
    final icon = await showCategoryIconPicker(
      context,
      selected: _look.icon,
      color: categoryColor(_look.color),
    );
    if (icon != null && mounted) setState(() => _icon = icon);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return FormSheet(
      title: _creating ? 'Nuevo espacio' : 'Editar espacio',
      action: _unsure
          ? 'Reintentar'
          : _creating
          ? 'Crear'
          : 'Guardar',
      dirty: _dirty,
      busy: _busy,
      error: _error,
      discard: _unsure
          ? 'No sabemos si «${_name.text.trim()}» llegó a crearse. Míralo en la lista antes de crearlo otra vez.'
          : _creating
          ? 'El espacio aún no se ha creado.'
          : 'Los cambios de «${_space!.name}» no se han guardado.',
      onSave: _save,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Tooltip(
              message: 'Cambiar icono',
              child: Sinks(
                child: InkWell(
                  onTap: _locked ? null : _pickIcon,
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SpaceTile(_look, size: 56),
                      // Se ve que el icono se puede cambiar.
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            LucideIcons.pencil,
                            size: 12,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _shared
                  ? TextField(
                      controller: _name,
                      enabled: !_locked,
                      autofocus: _creating,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Nombre',
                        hintText: 'Negocio, casa, un viaje…',
                        counterText: '',
                        errorText: _nameError,
                      ),
                      onChanged: (_) => setState(() => _nameError = null),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_space!.name, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          'El nombre y la moneda los cambia quien lo administra. Lo demás es solo de este teléfono.',
                          style: muted,
                        ),
                      ],
                    ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwatchRow(
          palette: cardPalette,
          selected: _look.color,
          enabled: !_locked,
          onSelected: (color) => setState(() => _color = color),
        ),
        if (_shared) ...[const SizedBox(height: 16), ..._money(theme, muted)],
        const SizedBox(height: 8),
        if (_creating)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Categorías para empezar'),
            subtitle: const Text('Alimentación, transporte, salario…'),
            value: _defaults,
            onChanged: _locked
                ? null
                : (value) => setState(() => _defaults = value),
          ),
        if (widget.protection != null)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Proteger'),
            subtitle: Text('Pide ${PhoneUnlock.either} al entrar.'),
            value: _protect,
            onChanged: _locked || !widget.protection!.ready
                ? null
                : (value) => setState(() {
                    _protect = value;
                    _protectError = null;
                  }),
          ),
        if (_protectError != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _protectError!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }

  /// Solo las monedas en que se puede tener una cuenta. Si el espacio ya estaba en
  /// otra, se ve la suya y se dice qué pasa con ella.
  List<Widget> _money(ThemeData theme, TextStyle? muted) {
    final note = !accountCurrencies.contains(_currency)
        ? 'Todavía no se pueden crear cuentas en $_currency. Mejor una de las otras.'
        : !_creating && _currency != _firstCurrency
        ? 'Tus saldos no se convierten: cada cuenta sigue en su moneda.'
        : null;
    return [
      Text(
        'Moneda · ${currencyName(_currency)}',
        style: theme.textTheme.labelLarge,
      ),
      const SizedBox(height: 4),
      Semantics(
        label: 'Moneda',
        container: true,
        explicitChildNodes: true,
        child: Wrap(
          spacing: 8,
          children: [
            for (final code in [
              if (!accountCurrencies.contains(_firstCurrency)) _firstCurrency,
              ...accountCurrencies,
            ])
              ChoiceChip(
                showCheckmark: false,
                label: Text(code),
                tooltip: currencyName(code),
                selected: _currency == code,
                onSelected: _locked
                    ? null
                    : (_) => setState(() => _currency = code),
              ),
          ],
        ),
      ),
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(liveRegion: true, child: Text(note, style: muted)),
        ),
    ];
  }
}
