import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/amount_input.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/operation_id.dart';
import '../../core/privacy.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/pisto_loader.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../accounts/account_mini_card.dart';
import '../accounts/account_picker.dart';
import '../accounts/account_style.dart';
import '../workspaces/finance_repository.dart';
import 'movement_repository.dart';
import 'amount_keypad.dart';
import 'movement_flow.dart';
import 'movement_category_picker.dart';
import 'movement_type_selector.dart';
import 'note_suggestions.dart';
import '../../core/theme/tokens.g.dart';

/// Abre el alta rápida a pantalla completa. Devuelve `true` si se guardó algo.
///
/// Con [movement] una hoja compacta **corrige** ese movimiento: el tipo no cambia,
/// los demás datos vienen rellenos y se guarda con PATCH. [usage] solo sirve para
/// recordar la última cuenta al crear. Con [template] se **repite** ese movimiento:
/// uno nuevo con sus mismos datos y fecha de hoy, que se confirma al guardar.
/// [onFirstMovement] se avisa una sola vez, al guardar el primer movimiento del espacio (sin contar las aperturas de saldo),
/// para poder celebrarlo.
Future<bool?> showQuickAdd(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository finance,
  required MovementRepository repository,
  UsageStore? usage,
  Movement? movement,
  Movement? template,
  String? account,
  String? kind,
  String? destination,
  VoidCallback? onFirstMovement,
  ValueChanged<String>? onSaved,
  VoidCallback? onBatch,
}) {
  final form = QuickAddSheet(
    workspace: workspace,
    finance: finance,
    repository: repository,
    usage: usage,
    movement: movement,
    template: template,
    account: account,
    kind: kind,
    destination: destination,
    onFirstMovement: onFirstMovement,
    onSaved: onSaved,
    onBatch: onBatch,
  );
  if (movement == null) {
    // Una hoja alta sobre la app, con la app atenuada detrás: se ve de dónde
    // se vino y adónde se vuelve al cerrar.
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => FractionallySizedBox(heightFactor: .96, child: form),
    );
  }
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // La corrección conserva su hoja compacta y no se cierra durante un guardado.
    isDismissible: false,
    enableDrag: false,
    builder: (_) => form,
  );
}

/// Clave del campo del importe (para las pruebas).
@visibleForTesting
const amountFieldKey = ValueKey<String>('amount-field');

/// Los dos botones bajo el importe al registrar, y las notas que se ofrecen.
const movementDateKey = ValueKey<String>('movement-date');
const movementNoteKey = ValueKey<String>('movement-note');

ValueKey<String> noteSuggestionKey(String text) =>
    ValueKey<String>('note-suggestion-$text');

enum _When { today, yesterday, other }

/// [minor] (centavos) como se teclea en el formulario: «1250.5» → «12.50».
@visibleForTesting
String typedAmount(BigInt minor) {
  final units = minor ~/ BigInt.from(100);
  final cents = (minor % BigInt.from(100)).toInt();
  return cents == 0 ? '$units' : '$units.${cents.toString().padLeft(2, '0')}';
}

/// Registro de un movimiento en una sola vista: tipo, importe, fecha y nota,
/// cuenta (la última usada) y categoría (las más usadas primero, con buscador).
/// El importe es un campo de texto de verdad: al crear lo escribe el teclado de
/// la hoja ([AmountKeypad]), siempre entero encima de «Guardar»; al corregir, el
/// numérico del dispositivo. Cerrar con algo escrito pregunta antes de perderlo.
/// Mantiene las garantías del formulario clásico: un identificador de operación
/// por intento y los mismos datos al reintentar tras una respuesta incierta.
class QuickAddSheet extends StatefulWidget {
  const QuickAddSheet({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.usage,
    this.movement,
    this.template,
    this.account,
    this.kind,
    this.destination,
    this.onFirstMovement,
    this.onSaved,
    this.onBatch,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final MovementRepository repository;
  final UsageStore? usage;

  /// Movimiento que se corrige; sin él, la pantalla crea uno nuevo.
  final Movement? movement;

  /// Movimiento que se repite: el nuevo empieza con sus datos y fecha de hoy.
  final Movement? template;

  /// Cuenta que viene elegida (al registrar desde el detalle de una cuenta);
  /// sin ella, la última usada.
  final String? account;

  /// El tipo con que empieza (una transferencia desde el detalle de una
  /// cuenta); sin él, un gasto.
  final String? kind;

  /// A qué cuenta va una transferencia («Pagar» una tarjeta de crédito); sin
  /// ella, la primera que pueda recibirla.
  final String? destination;
  final VoidCallback? onFirstMovement;

  /// Al guardar un movimiento nuevo y cerrar: qué se guardó, para el aviso
  /// («Gasto de L 150.00 en Efectivo»).
  final ValueChanged<String>? onSaved;

  /// «Varios»: cierra esta hoja para anotar muchos de una vez (quien la abrió
  /// abre el lote al recibir el aviso).
  final VoidCallback? onBatch;
  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  final _note = TextEditingController(), _search = TextEditingController();
  final _amount = TextEditingController();
  final _amountFocus = FocusNode(), _noteFocus = FocusNode();
  List<Account> _accounts = [];
  List<Category> _categories = [];
  List<Movement> _recent = [];
  bool _loaded = false, _loadFailed = false, _busy = false;
  bool _showAll = false, _justSaved = false;

  /// Al corregir, el campo de la nota está a la vista. Al crear, se está
  /// escribiendo la nota: ocupa el sitio del teclado y de lo demás.
  bool _noteOpen = false;

  /// Cuántos se guardaron con «Y otro» en esta hoja.
  int _savedCount = 0;

  /// El espacio aún no tiene ningún movimiento «real»: se celebra el primero.
  bool _noHistory = false;
  String _kind = 'expense';
  String? _account, _destination, _category, _error;
  _When _when = _When.today;
  DateTime? _picked;
  String _operation = operationId();
  Map<String, Object?>? _attempt;
  bool get _locked => _busy || _attempt != null;
  bool get _editing => widget.movement != null;

  /// Lo que se perdería al cerrar: al crear, lo escrito (importe y nota); al
  /// corregir, cualquier cambio.
  Object get _written {
    final note = _note.text.trim();
    return _editing
        ? (_typed, note, _account, _destination, _category, _when, _picked)
        : (_typed, note);
  }

  /// Cómo estaba al abrirse (o tras guardar con «Y otro»).
  late Object _untouched;

  /// Hay algo que perder. Tras una respuesta incierta no: quizá ya se guardó, y
  /// la hoja explica qué hacer.
  bool get _dirty => _attempt == null && _written != _untouched;

  @override
  void initState() {
    super.initState();
    final kind = widget.template?.kind ?? widget.kind;
    if (!_editing && kind != null) _kind = kind;
    _untouched = _written;
    _noteFocus.addListener(_onNoteFocus);
    _load();
    if (_kind == 'transfer') _fetchNoteSuggestions();
  }

  @override
  void dispose() {
    _note.dispose();
    _search.dispose();
    _amount.dispose();
    _amountFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  /// Al crear, dejar la nota (con «Listo» o tocando el importe) vuelve a la vista
  /// con el teclado de la hoja.
  void _onNoteFocus() {
    if (!mounted || _editing || !_noteOpen || _noteFocus.hasFocus) return;
    setState(() => _noteOpen = false);
  }

  /// Pasa a escribir la nota. El importe suele tener el foco, y con él puesto
  /// `autofocus` no lo toma: se pide a mano.
  void _openNote() {
    setState(() => _noteOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _noteOpen) _noteFocus.requestFocus();
    });
  }

  /// Lo que hay escrito en el campo del importe, sin las comas («1250.5»).
  String get _typed => ungroupAmount(_amount.text);

  /// Cierra la hoja; si hay algo escrito, pregunta antes. [then] se avisa solo
  /// si de verdad se cierra.
  Future<void> _close({VoidCallback? then}) async {
    if (_busy) return;
    if (_dirty && !await _confirmDiscard()) return;
    if (!mounted) return;
    then?.call();
    Navigator.pop(context);
  }

  Future<bool> _confirmDiscard() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Salir sin guardar?'),
          content: Text(
            _editing
                ? 'Se perderán los cambios que hiciste.'
                : 'Se perderá lo que llevas escrito.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('Descartar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Seguir aquí'),
            ),
          ],
        ),
      ) ??
      false;

  /// El gesto o el botón de volver del teléfono: primero deja la nota; luego,
  /// cierra como la «×».
  void _onBack(bool didPop, Object? _) {
    if (didPop || _busy) return;
    if (!_editing && _noteOpen) {
      _noteFocus.unfocus();
      setState(() => _noteOpen = false);
    } else {
      _close();
    }
  }

  bool get _canPop => !_busy && !_dirty && (_editing || !_noteOpen);

  /// Esconde el teclado al pasar al siguiente paso (elegir categoría, fecha…),
  /// para ver el formulario completo y el botón «Guardar».
  void _dismissKeyboard() => FocusScope.of(context).unfocus();

  /// `null` si no se pudo consultar (no se asume que el historial esté vacío).
  Future<List<Movement>?> _recents() async {
    try {
      final page = await widget.repository.movements(widget.workspace.id, {
        'limit': '100',
        'offset': '0',
      });
      return page.items;
    } catch (_) {
      return null; // Sin historial las categorías salen por orden alfabético.
    }
  }

  Future<void> _load() async {
    setState(() {
      _loaded = false;
      _loadFailed = false;
    });
    final id = widget.workspace.id;
    final last = widget.usage?.lastAccount(id) ?? Future<String?>.value();
    final recent = _editing ? Future<List<Movement>?>.value([]) : _recents();
    try {
      final results = await Future.wait<Object>([
        widget.finance.accounts(id),
        widget.finance.categories(id),
      ]);
      final accounts = (results[0] as List<Account>)
          .where((account) => !account.archived)
          .toList();
      final categories = (results[1] as List<Category>)
          .where((category) => !category.archived)
          .toList();
      final remembered = await last;
      final movements = await recent;
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _recent = movements ?? [];
        _noHistory =
            !_editing &&
            movements != null &&
            movements.every((m) => m.kind == 'opening_balance');
        final preferred = widget.account ?? remembered;
        _account = accounts.any((a) => a.id == preferred)
            ? preferred
            : accounts.firstOrNull?.id;
        if (_kind == 'transfer' && !_editing) {
          _destination =
              (_destinations
                          .where((a) => a.id == widget.destination)
                          .firstOrNull ??
                      _destinations.firstOrNull)
                  ?.id;
        }
        final source = widget.movement ?? widget.template;
        if (source != null) {
          final fallback = _account;
          _prefill(source, accounts);
          // Al repetir, si su cuenta ya no está activa sirve la de siempre.
          if (!_editing) _account ??= fallback;
          _untouched = _written;
        }
        _loaded = true;
      });
      if (widget.template != null) _fetchNoteSuggestions();
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  /// Rellena la hoja con los datos del movimiento que se corrige o se repite. Si
  /// su cuenta o su categoría ya no están activas, queda sin elegir (la API exige
  /// activas).
  void _prefill(Movement movement, List<Account> accounts) {
    final entries = movement.entries;
    bool negative(Map<String, dynamic> e) =>
        BigInt.parse(e['amount_minor'].toString()).isNegative;
    final from = entries.firstWhere(negative, orElse: () => entries.first);
    final to = entries.firstWhere(
      (e) => !negative(e),
      orElse: () => entries.last,
    );
    _kind = movement.kind;
    final source = movement.kind == 'income' ? to : from;
    _account = accounts.any((a) => a.id == source['account_id'])
        ? source['account_id'] as String
        : null;
    if (_kind == 'transfer') {
      _destination = accounts.any((a) => a.id == to['account_id'])
          ? to['account_id'] as String
          : null;
    } else {
      final category = movement.data['category_id'] as String?;
      _category = _categories.any((c) => c.id == category) ? category : null;
    }
    _amount.text = groupAmount(
      typedAmount(BigInt.parse(to['amount_minor'].toString()).abs()),
    );
    _note.text = movement.note;
    if (!_editing) return; // Lo que se repite es de hoy.
    _noteOpen = movement.note.isNotEmpty;
    final now = DateTime.now();
    final day = DateTime(
      movement.occurred.year,
      movement.occurred.month,
      movement.occurred.day,
    );
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) {
      _when = _When.today;
    } else if (day == DateTime(now.year, now.month, now.day - 1)) {
      _when = _When.yesterday;
    } else {
      _when = _When.other;
      _picked = day;
    }
  }

  Account? get _source => _accounts.where((a) => a.id == _account).firstOrNull;

  /// «Gasto de L 150.00 en Efectivo», «Transferencia de L 500.00 a Ahorro».
  String _savedSummary() {
    // Con los importes ocultos, el aviso tampoco enseña la cifra.
    final amount = PrivacyScope.of(context)
        .amount(_amountMinor ?? BigInt.zero, _currency);
    return switch (_kind) {
      'income' => 'Ingreso de $amount en ${_source?.name ?? 'tu cuenta'}',
      'transfer' =>
        'Transferencia de $amount a ${_selectedDestination?.name ?? 'otra cuenta'}',
      _ => 'Gasto de $amount en ${_source?.name ?? 'tu cuenta'}',
    };
  }

  String get _currency => _source?.currency ?? widget.workspace.currency;
  List<Account> get _destinations => _accounts
      .where((a) => a.id != _account && a.currency == _source?.currency)
      .toList();
  Account? get _selectedDestination =>
      _destinations.where((a) => a.id == _destination).firstOrNull;

  BigInt? get _amountMinor {
    final text = _typed.endsWith('.')
        ? _typed.substring(0, _typed.length - 1)
        : _typed;
    if (text.isEmpty) return null;
    try {
      final value = BigInt.parse(parseAmountMinor(text));
      return value > BigInt.zero ? value : null;
    } on FormatException {
      return null;
    }
  }

  bool get _ready =>
      _loaded &&
      _source != null &&
      _amountMinor != null &&
      (_kind == 'transfer'
          ? _destinations.any((a) => a.id == _destination)
          : _categories.any((c) => c.id == _category && c.kind == _kind));

  /// Categorías del tipo actual, las más usadas recientemente primero.
  List<Category> get _ranked {
    final counts = <String, int>{};
    for (final movement in _recent) {
      if (movement.cancelled || movement.kind != _kind) continue;
      final id = movement.data['category_id'] as String?;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    return _categories.where((c) => c.kind == _kind).toList()..sort((a, b) {
      final byUse = (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0);
      return byUse != 0
          ? byUse
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  List<Category> get _visible {
    final query = _search.text.trim().toLowerCase();
    final ranked = _ranked;
    if (query.isNotEmpty) {
      return ranked.where((c) => c.name.toLowerCase().contains(query)).toList();
    }
    return _showAll ? ranked : ranked.take(8).toList();
  }

  void _onAmountChanged() => setState(() {
    _justSaved = false;
    _error = null;
  });

  void _setKind(String kind) {
    if (_kind == kind) return;
    setState(() {
      _dismissKeyboard();
      Haptics.selection();
      _kind = kind;
      _category = null;
      _destination = kind == 'transfer' ? _destinations.firstOrNull?.id : null;
      _search.clear();
      _showAll = false;
    });
    // Las notas de las transferencias no dependen de una categoría.
    if (kind == 'transfer') _fetchNoteSuggestions();
  }

  void _setAccount(String id) => setState(() {
    _account = id;
    if (_kind == 'transfer' &&
        !_destinations.any((a) => a.id == _destination)) {
      _destination = _destinations.firstOrNull?.id;
    }
  });

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _picked ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date != null && mounted) {
      setState(() {
        _picked = date;
        _when = _When.other;
      });
    }
  }

  DateTime _occurredAt() {
    final now = DateTime.now();
    if (_editing) {
      // Al corregir se conserva la hora original; solo cambia el día si se eligió otro.
      final original = widget.movement!.occurred;
      final day = switch (_when) {
        _When.today => DateTime(now.year, now.month, now.day),
        _When.yesterday => DateTime(now.year, now.month, now.day - 1),
        _When.other => _picked!,
      };
      return DateTime(
        day.year,
        day.month,
        day.day,
        original.hour,
        original.minute,
        original.second,
      );
    }
    return switch (_when) {
      _When.today => now,
      _When.yesterday => DateTime(
        now.year,
        now.month,
        now.day - 1,
        now.hour,
        now.minute,
      ),
      _When.other => DateTime(
        _picked!.year,
        _picked!.month,
        _picked!.day,
        now.hour,
        now.minute,
      ),
    };
  }

  Future<void> _save({bool another = false}) async {
    if (_busy || !widget.workspace.canWrite) return;
    try {
      if (_attempt == null) {
        final amount = _amountMinor;
        final source = _source;
        if (amount == null || source == null) {
          throw const FormatException('Escribe un importe mayor que cero.');
        }
        if (_kind == 'transfer') {
          if (!_destinations.any((a) => a.id == _destination)) {
            throw const FormatException(
              'Selecciona otra cuenta activa de la misma moneda.',
            );
          }
        } else if (!_categories.any(
          (c) => c.id == _category && c.kind == _kind,
        )) {
          throw const FormatException('Selecciona una categoría.');
        }
        _attempt = {
          'kind': _kind,
          'accountId': source.id,
          if (_kind == 'transfer')
            'destinationAccountId': _destination
          else
            'categoryId': _category,
          'amountMinor': amount.toString(),
          'occurredAt': _occurredAt().toUtc().toIso8601String(),
          'note': _note.text,
          // Al corregir no hay operación de alta: el movimiento ya existe.
          if (!_editing) 'operationId': _operation,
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
      if (!_editing) {
        await widget.usage?.saveLastAccount(widget.workspace.id, _account!);
      }
      Haptics.saved();
      if (_noHistory) {
        _noHistory = false;
        widget.onFirstMovement?.call();
      }
      if (!mounted) return;
      if (another) {
        // Lo recién anotado ya cuenta en el historial: la próxima vez que se
        // elija esta categoría se le pregunta de nuevo al servidor.
        _serverNotes.remove(_notesKey);
        _notesAsked.remove(_notesKey);
        setState(() {
          _attempt = null;
          _operation = operationId();
          _amount.clear();
          _category = null;
          _note.clear();
          _noteOpen = false;
          _search.clear();
          _justSaved = true;
          _savedCount++;
          _untouched = _written;
        });
        // El teclado vuelve al importe para seguir anotando sin tocar nada más.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _amountFocus.requestFocus();
        });
      } else {
        if (!_editing) widget.onSaved?.call(_savedSummary());
        Navigator.pop(context, true);
      }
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
          _attempt =
              null; // Rechazo definitivo: se puede corregir y reintentar.
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) return _buildCreation(context);
    return _buildEditing(context);
  }

  /// «Guardar gasto», «Guardar ingreso», «Guardar transferencia».
  String get _saveLabel => switch (_kind) {
    'income' => 'Guardar ingreso',
    'transfer' => 'Guardar transferencia',
    _ => 'Guardar gasto',
  };

  bool get _canSave =>
      (_ready || _attempt != null) && !_busy && widget.workspace.canWrite;

  /// Todo a la vista: arriba, fijos, el tipo, el importe, la fecha y la nota;
  /// en medio la cuenta y la categoría (o la cuenta de destino); abajo, el
  /// teclado entero y guardar.
  Widget _buildCreation(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Mientras cargan las cuentas ya se puede teclear; al repetir se espera,
    // porque el importe viene puesto.
    final keypad =
        !_locked &&
        !_noteOpen &&
        !_loadFailed &&
        (_loaded ? _accounts.isNotEmpty : widget.template == null);
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: _onBack,
      child: MovementFlow(
        workspace: widget.workspace.name,
        title: widget.template == null
            ? 'Nuevo movimiento'
            : 'Repetir movimiento',
        notice: !_justSaved
            ? null
            : _savedCount > 1
            ? '$_savedCount guardados. Puedes añadir otro.'
            : 'Guardado. Puedes añadir otro.',
        onClose: _busy ? null : _close,
        trailing: widget.onBatch == null || _justSaved
            ? null
            : TextButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        Haptics.selection();
                        _close(then: widget.onBatch);
                      },
                style: TextButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHighest,
                  foregroundColor: scheme.onSurface,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(LucideIcons.listPlus, size: 18),
                label: const Text('Varios'),
              ),
        pinned: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MovementTypeSelector(
              selected: _kind,
              onSelected: _locked ? null : _setKind,
            ),
            const SizedBox(height: 10),
            _amountField(theme),
            if (!_noteOpen) ...[const SizedBox(height: 8), _details(theme)],
          ],
        ),
        content: _noteOpen ? _noteEditor(theme) : _form(theme),
        keypad: keypad
            ? (height) => AmountKeypad(onKey: _keypad, keyHeight: height)
            : null,
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: TextStyle(color: scheme.error)),
              ),
            if (_attempt != null && !_busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'La respuesta no fue concluyente. Reintenta el mismo movimiento; si sales, revisa el historial antes de crear otro.',
                ),
              ),
            _saveButtons(theme),
          ],
        ),
      ),
    );
  }

  /// «Guardar gasto» y, al lado, «Y otro»: guarda y deja la hoja lista para el
  /// siguiente. Con letra grande van uno bajo el otro.
  Widget _saveButtons(ThemeData theme) {
    final scheme = theme.colorScheme;
    final save = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: _canSave ? () => _save() : null,
      // Mientras guarda, tres puntos en el mismo botón: no cambia de tamaño ni
      // de sitio.
      child: _busy
          ? const PistoLoader(size: 18, label: 'Guardando…')
          : Text(_attempt != null ? 'Reintentar' : _saveLabel),
    );
    if (_attempt != null && !_busy) return save;
    final another = TextButton(
      onPressed: _ready && !_busy && widget.workspace.canWrite
          ? () => _save(another: true)
          : null,
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        backgroundColor: scheme.surfaceContainerHighest,
        foregroundColor: scheme.onSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(PistoTokens.radiusLg),
        ),
      ),
      child: const Text('Y otro', semanticsLabel: 'Guardar y añadir otro'),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(spacing: 8, children: [save, another]);
    }
    return Row(
      spacing: 10,
      children: [
        Expanded(flex: 2, child: another),
        Expanded(flex: 5, child: save),
      ],
    );
  }

  Widget _label(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _form(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_loadFailed)
        _loadError(theme)
      else if (!_loaded)
        _skeleton(theme.colorScheme)
      else if (_accounts.isEmpty)
        const Text(
          'Necesitas una cuenta activa. Crea una en Cuentas para registrar tu movimiento.',
        )
      else ...[
        // Las cuentas a la vista, como tarjetitas de colores: se elige de un
        // toque, sin abrir otra hoja.
        _label(theme, switch (_kind) {
          'income' => '¿A qué cuenta entra?',
          _ => '¿De qué cuenta sale?',
        }),
        AccountMiniCardRow(
          accounts: _accounts,
          selected: _account,
          onSelected: _locked ? null : _setAccount,
        ),
        const SizedBox(height: 10),
        if (_kind == 'transfer') ...[
          _label(theme, '¿A qué cuenta va?'),
          if (_destinations.isEmpty)
            Text(
              'Necesitas otra cuenta activa en $_currency para hacer esta transferencia.',
            )
          else
            AccountMiniCardRow(
              key: const ValueKey('transfer-destinations'),
              accounts: _destinations,
              selected: _destination,
              onSelected: _locked
                  ? null
                  : (id) => setState(() => _destination = id),
            ),
        ] else ...[
          if (_ranked.isEmpty) ...[
            _label(theme, 'Categoría'),
            const Text(
              'Todavía no tienes categorías de este tipo. Crea una en Categorías para continuar.',
            ),
          ] else
            CategoryChipRow(
              key: ValueKey(_kind),
              categories: _ranked,
              frequentIds: {
                for (final movement in _recent)
                  if (!movement.cancelled &&
                      movement.kind == _kind &&
                      movement.data['category_id'] != null)
                    movement.data['category_id'] as String,
              },
              selected: _category,
              onSelected: _locked
                  ? null
                  : (id) {
                      setState(() => _category = id);
                      // Con la categoría elegida ya se puede ir a por sus
                      // notas: suelen llegar antes de que se toque la nota.
                      _fetchNoteSuggestions();
                    },
            ),
        ],
      ],
    ],
  );

  /// Una tecla del teclado de la hoja: pasa por el mismo formato que lo que se
  /// escribe con un teclado físico.
  void _keypad(String key) {
    final old = _amount.value;
    final text = key == amountKeypadDelete
        ? (old.text.isEmpty ? '' : old.text.substring(0, old.text.length - 1))
        : old.text + key;
    final next = const GroupedAmountFormatter().formatEditUpdate(
      old,
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
    if (next.text == old.text) return;
    _amount.value = next;
    _onAmountChanged();
  }

  /// Bajo el importe, en una fila: el día, la nota y lo que ya anotaste en esta
  /// categoría, que se pone de un toque.
  Widget _details(ThemeData theme) {
    final note = _note.text.trim();
    final suggestions = [
      for (final text in matchingNoteSuggestions(_noteChips, note))
        if (noteKey(text) != noteKey(note)) text,
    ];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              PopupMenuButton<_When>(
                key: movementDateKey,
                tooltip: 'Cambiar la fecha',
                enabled: !_locked,
                initialValue: _when,
                position: PopupMenuPosition.under,
                borderRadius: BorderRadius.circular(PistoTokens.radiusPill),
                onSelected: (when) => when == _When.other
                    ? _pickDate()
                    : setState(() => _when = when),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: _When.today, child: Text('Hoy')),
                  PopupMenuItem(value: _When.yesterday, child: Text('Ayer')),
                  PopupMenuItem(value: _When.other, child: Text('Otra fecha…')),
                ],
                child: _DetailPill(
                  icon: LucideIcons.calendar,
                  label: switch (_when) {
                    _When.today => 'Hoy',
                    _When.yesterday => 'Ayer',
                    _When.other => formatDay(_picked!),
                  },
                  menu: true,
                ),
              ),
              _DetailPill(
                key: movementNoteKey,
                icon: LucideIcons.notebookPen,
                label: note.isEmpty ? 'Añadir nota' : note,
                onTap: _locked ? null : _openNote,
                onClear: note.isEmpty || _locked ? null : () => _pickNote(null),
              ),
              if (!_locked)
                for (final text in suggestions)
                  _DetailPill(
                    key: noteSuggestionKey(text),
                    icon: LucideIcons.plus,
                    label: text,
                    semanticLabel: 'Nota: $text',
                    quiet: true,
                    onTap: () => _pickNote(text),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  /// La nota, con el teclado del dispositivo: mientras se escribe ocupa el sitio
  /// de lo demás, con el importe y «Guardar» a la vista.
  Widget _noteEditor(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Encima de la nota y no debajo: con el teclado levantado, lo de abajo
      // queda tapado por los botones.
      NoteSuggestionChips(
        suggestions: _noteChips,
        note: _note.text,
        onChanged: _locked ? null : _pickNote,
      ),
      TextField(
        controller: _note,
        focusNode: _noteFocus,
        enabled: !_locked,
        maxLength: 1000,
        minLines: 1,
        maxLines: 3,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        // Las sugerencias se ajustan a lo que se va escribiendo.
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _noteFocus.unfocus(),
        decoration: InputDecoration(
          labelText: 'Nota',
          hintText: 'Un detalle para recordarlo',
          counterText: '',
          suffixIcon: IconButton(
            tooltip: 'Listo',
            onPressed: _noteFocus.unfocus,
            icon: const Icon(LucideIcons.check),
          ),
        ),
      ),
    ],
  );

  /// Lo que el servidor sugiere por «tipo|categoría», ya respondido. Ver
  /// [_fetchNoteSuggestions].
  final Map<String, List<String>> _serverNotes = {};
  final Set<String> _notesAsked = {};

  String get _notesKey =>
      '$_kind|${_kind == 'transfer' ? '' : _category ?? ''}';

  /// Lo que ya anotaste en esta categoría (o en otras transferencias). Si el
  /// servidor ya respondió, sale de todo el historial; mientras tanto, o si no
  /// pudo responder, de los últimos movimientos que la hoja descarga para ordenar
  /// las categorías (así siempre hay algo que ofrecer, y al instante).
  List<String> get _noteChips =>
      _serverNotes[_notesKey]?.take(maxNoteSuggestions).toList() ??
      noteSuggestions(
        _recent,
        kind: _kind,
        categoryId: _kind == 'transfer' ? null : _category,
      );

  /// Pregunta al servidor por las notas de la categoría elegida (una sola vez
  /// por categoría y tipo). Se llama al elegir categoría, y al llegar al último
  /// paso por si no la hay (transferencias) o falló antes. Sin respuesta no
  /// pasa nada: se siguen ofreciendo las de los movimientos recientes.
  Future<void> _fetchNoteSuggestions() async {
    if (_editing) return;
    final category = _kind == 'transfer' ? null : _category;
    if (_kind != 'transfer' && category == null) return;
    final key = _notesKey, kind = _kind;
    if (!_notesAsked.add(key)) return;
    try {
      final notes = await widget.repository.noteSuggestions(
        widget.workspace.id,
        kind: kind,
        categoryId: category,
      );
      if (mounted) setState(() => _serverNotes[key] = notes);
    } catch (_) {
      _notesAsked.remove(key); // La próxima vez se vuelve a intentar.
    }
  }

  /// Un toque en una sugerencia la pone en la nota; otro sobre la misma la quita.
  void _pickNote(String? text) {
    Haptics.selection();
    setState(() {
      _note.text = text ?? '';
      _note.selection = TextSelection.collapsed(offset: _note.text.length);
    });
  }

  Widget _buildEditing(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final transfer = _kind == 'transfer';
    final canSave = (_ready || _attempt != null) && !_busy;
    final missingAccount = _editing && _loaded && _source == null;
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: _onBack,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Lo que se rellena se desplaza; los botones de abajo no se mueven.
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _editing
                                ? 'Corregir movimiento'
                                : 'Nuevo movimiento',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          onPressed: _busy ? null : _close,
                          icon: const Icon(LucideIcons.x),
                        ),
                      ],
                    ),
                    Text(
                      'Espacio: ${widget.workspace.name} · ${widget.workspace.currency}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (_editing)
                      // El tipo de un movimiento no se cambia: se anula y se crea otro.
                      Center(
                        child: Chip(
                          label: Text(movementNames[_kind] ?? _kind),
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                    else
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'expense', label: Text('Gasto')),
                          ButtonSegment(
                            value: 'income',
                            label: Text('Ingreso'),
                          ),
                          ButtonSegment(
                            value: 'transfer',
                            label: Text('Transferencia'),
                          ),
                        ],
                        selected: {_kind},
                        onSelectionChanged: _locked
                            ? null
                            : (v) => _setKind(v.first),
                      ),
                    const SizedBox(height: 14),
                    _amountField(theme),
                    const SizedBox(height: 10),
                    if (_loadFailed)
                      _loadError(theme)
                    else if (!_loaded)
                      _skeleton(scheme)
                    else if (transfer)
                      _transferAccounts()
                    else
                      _categoryPicker(theme),
                    const SizedBox(height: 10),
                    if (_loaded) _detailsRow(),
                    if (missingAccount)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'La cuenta de este movimiento ya no está activa. Elige otra o restáurala desde Cuentas.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    if (_noteOpen)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextField(
                          controller: _note,
                          enabled: !_locked,
                          // Al abrir la nota se escribe en ella enseguida.
                          autofocus: true,
                          maxLength: 1000,
                          minLines: 1,
                          maxLines: 3,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.done,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _dismissKeyboard(),
                          decoration: const InputDecoration(
                            labelText: 'Nota',
                            counterText: '',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Siempre a la vista, también con el teclado abierto.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  if (_attempt != null && !_busy)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'La respuesta no fue concluyente. Reintenta el mismo movimiento; si sales, revisa el historial antes de crear otro.',
                      ),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: canSave ? () => _save() : null,
                    child: Text(
                      _busy
                          ? 'Guardando…'
                          : _attempt != null
                          ? 'Reintentar'
                          : _editing
                          ? 'Guardar cambios'
                          : 'Guardar',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// El importe: un campo de texto con el teclado numérico del dispositivo, en
  /// grande. Debajo, el mismo importe con separador de miles y moneda.
  Widget _amountField(ThemeData theme) {
    final symbol = currencySymbol(_currency);
    final scheme = theme.colorScheme;
    // El importe es lo único que importa en este paso: enorme, y solo se encoge
    // cuando la cifra es larga, para que quepa sin desplazarse dentro del campo.
    final size = _typed.length <= 6
        ? 48.0
        : _typed.length <= 8
        ? 42.0
        : 34.0;
    final style = theme.textTheme.displayMedium?.copyWith(
      fontSize: size,
      height: 1.1,
      fontWeight: FontWeight.w800,
      color: scheme.onSurface,
      letterSpacing: -1.5,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: 'Importe en $_currency',
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              ExcludeSemantics(child: Text(symbol, style: style)),
              const SizedBox(width: 8),
              Flexible(
                // El campo mide lo que mide el importe, pegado al símbolo.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 72,
                    maxWidth: 300,
                  ),
                  child: IntrinsicWidth(
                    child: TextField(
                      key: amountFieldKey,
                      controller: _amount,
                      focusNode: _amountFocus,
                      enabled: !_locked,
                      // Crear: el teclado se abre solo, listo para teclear. Corregir:
                      // se deja ver el movimiento y se abre al tocar el importe.
                      autofocus: !_editing,
                      // Al crear, el teclado es el de la hoja: el del sistema
                      // no se abre (uno físico sigue funcionando).
                      keyboardType: _editing
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.none,
                      cursorColor: scheme.primary,
                      cursorWidth: 3,
                      textInputAction: TextInputAction.done,
                      textAlign: TextAlign.center,
                      style: style,
                      inputFormatters: const [GroupedAmountFormatter()],
                      onChanged: (_) => _onAmountChanged(),
                      onSubmitted: (_) => _dismissKeyboard(),
                      // Sin subrayado ni caja: el cursor y el «0» en tono suave
                      // bastan para ver dónde se teclea.
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        hintText: '0',
                        hintStyle: style?.copyWith(color: scheme.outline),
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _skeleton(ColorScheme scheme) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (var i = 0; i < 6; i++)
        Container(
          width: 84 + (i % 3) * 22,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(PistoTokens.radiusMd),
          ),
        ),
    ],
  );

  Widget _loadError(ThemeData theme) => Column(
    children: [
      Text(
        'No pudimos cargar tus cuentas y categorías.',
        style: TextStyle(color: theme.colorScheme.error),
      ),
      TextButton(onPressed: _load, child: const Text('Reintentar')),
    ],
  );

  Widget _categoryPicker(ThemeData theme) {
    final visible = _visible;
    final total = _ranked.length;
    final searching = _search.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          enabled: !_locked,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _dismissKeyboard(),
          decoration: const InputDecoration(
            isDense: true,
            hintText: 'Buscar categoría',
            prefixIcon: Icon(LucideIcons.search),
            // Sin etiqueta: relleno propio para que el texto quede centrado.
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          searching
              ? 'Resultados'
              : _showAll
              ? 'Todas las categorías'
              : 'Más usadas',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No hay categorías para esa búsqueda.'),
          )
        else
          // Fichas de color en cuadrícula, como al registrar: se reconocen por
          // el icono, no hay que leer un muro de chips.
          LayoutBuilder(
            builder: (context, box) {
              final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
              final columns = large || box.maxWidth < 300 ? 3 : 4;
              final width = (box.maxWidth - (columns - 1) * 6) / columns;
              return Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final category in visible)
                    SizedBox(
                      width: width,
                      child: _CategoryTile(
                        category: category,
                        selected: _category == category.id,
                        onTap: _locked
                            ? null
                            : () {
                                _dismissKeyboard();
                                setState(() => _category = category.id);
                              },
                      ),
                    ),
                ],
              );
            },
          ),
        if (!searching && total > 8)
          TextButton(
            onPressed: () => setState(() => _showAll = !_showAll),
            child: Text(_showAll ? 'Ver menos' : 'Ver todas ($total)'),
          ),
      ],
    );
  }

  Widget _accountMenu({
    required String label,
    required String? selected,
    required List<Account> options,
    required ValueChanged<String> onSelected,
  }) {
    final account = options.where((a) => a.id == selected).firstOrNull;
    final name = account?.name ?? 'Elegir cuenta';
    Future<void> pick() async {
      if (_locked || options.isEmpty) return;
      _dismissKeyboard();
      final id = await showAccountPicker(
        context,
        title: label,
        accounts: options,
        selected: selected,
      );
      if (id != null && mounted) onSelected(id);
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pill = BorderRadius.circular(PistoTokens.radiusPill);
    final control = Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: '$label, $name',
        child: InkWell(
          onTap: _locked || options.isEmpty ? null : pick,
          borderRadius: _editing
              ? BorderRadius.circular(PistoTokens.radiusLg)
              : pill,
          child: !_editing
              // Una píldora, no una tarjeta: icono, nombre y flecha. El tipo y
              // la moneda ya los dice la hoja al abrirla.
              ? Container(
                  padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: pill,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      account == null
                          ? const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(LucideIcons.wallet, size: 24),
                            )
                          : AccountDot(
                              kind: account.kind,
                              icon: account.icon,
                              color: account.color,
                              size: 28,
                            ),
                      const SizedBox(width: 10),
                      // En una transferencia hay dos cuentas: esta es la de origen.
                      if (_kind == 'transfer')
                        Text(
                          'Desde ',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(LucideIcons.chevronDown, size: 20),
                    ],
                  ),
                )
              : Chip(
                  avatar: account == null
                      ? const Icon(LucideIcons.wallet, size: 18)
                      : AccountDot(
                          kind: account.kind,
                          icon: account.icon,
                          color: account.color,
                          size: 24,
                        ),
                  label: Text(name),
                  deleteIcon: const Icon(LucideIcons.chevronDown, size: 18),
                  onDeleted: null,
                ),
        ),
      ),
    );
    return _editing ? control : Center(child: control);
  }

  Widget _transferAccounts() => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Text('De'),
      _accountMenu(
        label: 'Cuenta de origen',
        selected: _account,
        options: _accounts,
        onSelected: _setAccount,
      ),
      const Text('a'),
      _accountMenu(
        label: 'Cuenta de destino',
        selected: _destination,
        options: _destinations,
        onSelected: (id) => setState(() => _destination = id),
      ),
    ],
  );

  Widget _detailsRow({bool includeAccount = true}) => Wrap(
    spacing: 8,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (includeAccount && _kind != 'transfer')
        _accountMenu(
          label: 'Cuenta',
          selected: _account,
          options: _accounts,
          onSelected: _setAccount,
        ),
      ..._dateChoiceWidgets(),
      if (!_noteOpen)
        ActionChip(
          avatar: const Icon(LucideIcons.plus, size: 18),
          label: const Text('Añadir nota'),
          onPressed: _locked ? null : () => setState(() => _noteOpen = true),
        ),
    ],
  );

  List<Widget> _dateChoiceWidgets() => [
    ChoiceChip(
      label: const Text('Hoy'),
      selected: _when == _When.today,
      onSelected: _locked
          ? null
          : (_) {
              _dismissKeyboard();
              setState(() => _when = _When.today);
            },
    ),
    ChoiceChip(
      label: const Text('Ayer'),
      selected: _when == _When.yesterday,
      onSelected: _locked
          ? null
          : (_) {
              _dismissKeyboard();
              setState(() => _when = _When.yesterday);
            },
    ),
    ChoiceChip(
      avatar: const Icon(LucideIcons.calendar, size: 16),
      label: Text(_picked == null ? 'Otra fecha' : formatDay(_picked!)),
      selected: _when == _When.other,
      onSelected: _locked
          ? null
          : (_) {
              _dismissKeyboard();
              _pickDate();
            },
    ),
  ];
}

/// Un botón pequeño bajo el importe: la fecha, la nota o una nota ya usada. Con
/// [onClear] lleva una «×» que quita lo puesto; con [quiet] es una sugerencia y
/// va sin relleno.
class _DetailPill extends StatelessWidget {
  const _DetailPill({
    super.key,
    required this.icon,
    required this.label,
    this.semanticLabel,
    this.onTap,
    this.onClear,
    this.menu = false,
    this.quiet = false,
  });
  final IconData icon;
  final String label;
  final String? semanticLabel;
  final VoidCallback? onTap, onClear;
  final bool menu, quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = quiet ? scheme.onSurfaceVariant : scheme.onSurface;
    final clear = onClear;
    return Material(
      color: quiet ? Colors.transparent : scheme.surfaceContainerLowest,
      shape: StadiumBorder(side: BorderSide(color: scheme.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40, maxWidth: 210),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      10,
                      clear == null ? 14 : 4,
                      10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: quiet ? 15 : 17, color: ink),
                        SizedBox(width: quiet ? 5 : 7),
                        Flexible(
                          child: Text(
                            label,
                            semanticsLabel: semanticLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: ink,
                            ),
                          ),
                        ),
                        if (menu) ...[
                          const SizedBox(width: 5),
                          Icon(
                            LucideIcons.chevronDown,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (clear != null)
              Tooltip(
                message: 'Quitar nota',
                child: InkWell(
                  onTap: clear,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 12, 12, 12),
                    child: Icon(
                      LucideIcons.x,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Una categoría elegible al corregir: su ficha de color y su nombre. La elegida
/// lleva fondo tonal, borde de tinta y crece un poco con un resorte.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });
  final Category category;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: category.name,
      excludeSemantics: true,
      child: Material(
        color: selected ? scheme.surfaceContainerHighest : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: selected
              ? BorderSide(color: scheme.onSurface, width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('edit-category-${category.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(
              children: [
                AnimatedScale(
                  scale: selected ? 1.08 : 1,
                  duration: motionDuration(context, PistoMotion.springDuration),
                  curve: PistoMotion.spring,
                  child: CategoryDot(category: category, size: 40),
                ),
                const SizedBox(height: 6),
                // Una palabra larga («Suscripciones») se encoge un poco en vez
                // de partirse a la mitad; varias palabras bajan de renglón.
                Builder(
                  builder: (context) {
                    final style = theme.textTheme.labelSmall?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    );
                    final name = category.name.trim();
                    return name.contains(' ')
                        ? Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: style,
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name, maxLines: 1, style: style),
                          );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
