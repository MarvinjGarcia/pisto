import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/amount_input.dart';
import '../../core/api/api_client.dart';
import '../../core/api/response_snapshot.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/operation_id.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/theme/tokens.g.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/pisto_loader.dart';
import '../accounts/account_mini_card.dart';
import '../categories/category.dart';
import '../categories/category_dot.dart';
import '../categories/category_form.dart';
import '../workspaces/finance_repository.dart';
import 'amount_keypad.dart';
import 'batch/category_guess.dart';
import 'category_tiles.dart';
import 'movement_category_picker.dart';
import 'movement_flow.dart';
import 'movement_repository.dart';
import 'movement_saved.dart';
import 'movement_type_selector.dart';
import 'note_suggestions.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

/// Abre la hoja para registrar. Devuelve `true` si se guardó algo.
///
/// Con [movement] la misma hoja **corrige** ese movimiento: el tipo no cambia,
/// los demás datos vienen rellenos y se guarda con PATCH. Con [template] se
/// **repite**: uno nuevo con sus mismos datos y fecha de hoy, que se confirma al
/// guardar. [usage] recuerda la última cuenta (al crear) y las categorías más
/// usadas. [onSaved] recibe qué se guardó, para el aviso. [onFirstMovement] se
/// avisa una sola vez, al guardar el primer movimiento del espacio (sin contar
/// las aperturas de saldo), para poder celebrarlo.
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
  ValueChanged<SavedMovement>? onSaved,
  VoidCallback? onBatch,
}) => showPistoSheet<bool>(
  context: context,
  isScrollControlled: true,
  // Una hoja alta sobre la app, con la app atenuada detrás: se ve de dónde se
  // vino y adónde se vuelve al cerrar.
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => FractionallySizedBox(
    heightFactor: .96,
    child: QuickAddSheet(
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
    ),
  ),
);

/// Clave del campo del importe (para las pruebas).
@visibleForTesting
const amountFieldKey = ValueKey<String>('amount-field');

/// Los dos botones bajo el importe, y las notas que se ofrecen.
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

/// Registro (y corrección) de un movimiento en una sola vista: tipo, importe,
/// fecha y nota, cuenta y categoría (las más usadas primero).
///
/// El importe es un campo de texto de verdad que escribe el teclado de la hoja
/// ([AmountKeypad]), siempre entero encima de «Guardar»; mientras falta algo, ese
/// botón dice qué. Cerrar con algo escrito pregunta antes de perderlo.
///
/// Pisto propone, sin pisar lo que la persona ya eligió: la última cuenta, la que
/// suele usar con esa categoría y la categoría que parece por la nota. Adónde va
/// una transferencia no lo propone: se elige.
///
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

  /// A qué cuenta va una transferencia («Pagar» una tarjeta de crédito).
  final String? destination;
  final VoidCallback? onFirstMovement;

  /// Al cerrar tras guardar algo nuevo: qué se guardó, para el aviso («Gasto de
  /// L 150.00 en Efectivo»). También si se guardó con «Y otro» y luego se cerró.
  final ValueChanged<SavedMovement>? onSaved;

  /// «Varios»: cierra esta hoja para anotar muchos de una vez (quien la abrió
  /// abre el lote al recibir el aviso).
  final VoidCallback? onBatch;
  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

/// La categoría de un tipo: cuál, si la eligió la persona y si no, que la
/// propuso Pisto.
typedef _Choice = ({String? id, bool chosen});

class _QuickAddSheetState extends State<QuickAddSheet> {
  final _note = TextEditingController(), _amount = TextEditingController();
  final _amountFocus = FocusNode(), _noteFocus = FocusNode();
  List<Account> _accounts = [];
  List<Category> _categories = [];

  /// Las archivadas: al crear una con el mismo nombre se ofrece recuperarla.
  List<Category> _archivedCategories = [];

  /// Se pidió crear una y no se supo si llegó: antes de otra, se mira.
  bool _categoryUnsure = false;
  List<Movement> _recent = [];
  bool _loaded = false, _loadFailed = false, _busy = false;

  /// El orden de las categorías (las más usadas), que no cambia con la hoja
  /// abierta para que nada se mueva bajo el dedo. Null mientras no se sabe.
  List<String>? _order;

  /// Cuánto se espera al historial para ordenarlas, si no se recuerda de antes.
  static const _orderPatience = Duration(milliseconds: 1500);
  Timer? _orderTimer;

  /// Se está escribiendo la nota: ocupa el sitio del teclado y de lo demás.
  bool _noteOpen = false;

  /// Lo que se guardó con «Y otro» en esta hoja.
  final List<SavedMovement> _saved = [];

  /// Se acaba de guardar con «Y otro» y aún no se escribe el siguiente.
  bool _justSaved = false;

  /// El espacio aún no tiene ningún movimiento «real»: se celebra el primero.
  bool _noHistory = false;
  String _kind = 'expense';
  String? _account, _destination, _error;

  /// La cuenta de siempre (la última usada), y si la persona eligió otra.
  String? _usualAccount;
  bool _accountChosen = false;

  /// Una por tipo: pasar a Transferencia y volver no la pierde.
  final Map<String, _Choice> _choices = {};
  _When _when = _When.today;
  DateTime? _picked;
  String _operation = operationId();
  Map<String, Object?>? _attempt;
  bool get _locked => _busy || _attempt != null;
  bool get _editing => widget.movement != null;

  String? get _category => _choices[_kind]?.id;
  bool get _categoryChosen => _choices[_kind]?.chosen ?? false;

  /// Lo que se perdería al cerrar: al crear, lo escrito (importe y nota); al
  /// corregir, cualquier cambio.
  Object get _written => _editing ? _state : (_typed, _note.text.trim());

  /// Todo lo que se puede cambiar en la hoja.
  Object get _state => (
    _typed,
    _note.text.trim(),
    _kind,
    _account,
    _destination,
    _category,
    _when,
    _picked,
  );

  /// Cómo quedó al rellenarla con el movimiento que se corrige o se repite.
  Object? _prefilled;

  /// Cómo estaba al abrirse (o tras guardar con «Y otro»).
  late Object _untouched;

  bool get _dirty => _written != _untouched;

  @override
  void initState() {
    super.initState();
    final kind = widget.movement?.kind ?? widget.template?.kind ?? widget.kind;
    if (kind != null) _kind = kind;
    _untouched = _written;
    _noteFocus.addListener(_onNoteFocus);
    _load();
    _loadOrder();
    if (_kind == 'transfer') _fetchNoteSuggestions();
  }

  @override
  void dispose() {
    _orderTimer?.cancel();
    _note.dispose();
    _amount.dispose();
    _amountFocus.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- cerrar

  /// Dejar la nota (con «Listo» o tocando el importe) vuelve a la vista con el
  /// teclado de la hoja.
  void _onNoteFocus() {
    if (!mounted || !_noteOpen || _noteFocus.hasFocus) return;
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

  /// Cierra la hoja; si hay algo que perder (o que no se sabe si se guardó),
  /// pregunta antes. [then] se avisa solo si de verdad se cierra.
  Future<void> _close({VoidCallback? then}) async {
    if (_busy) return;
    if ((_attempt != null || _dirty) && !await _confirmDiscard()) return;
    if (!mounted) return;
    then?.call();
    _reportSaved();
    Navigator.pop(context, _saved.isEmpty ? null : true);
  }

  /// Avisa de lo guardado en esta hoja, al cerrarla. Solo si fue uno se puede
  /// deshacer desde el aviso.
  void _reportSaved() {
    if (_saved.isEmpty) return;
    widget.onSaved?.call(
      _saved.length == 1
          ? _saved.single
          : SavedMovement(savedMovementsText(_saved.length)),
    );
  }

  Future<bool> _confirmDiscard() async {
    final uncertain = _attempt != null;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              uncertain ? '¿Salir sin confirmar?' : '¿Salir sin guardar?',
            ),
            content: Text(
              uncertain
                  ? 'No sabemos si llegó a guardarse. Si sales, búscalo en '
                        'Movimientos antes de volver a registrarlo.'
                  : _editing
                  ? 'Se perderán los cambios que hiciste.'
                  : _saved.isEmpty
                  ? 'Se perderá lo que llevas escrito.'
                  : 'Lo que ya se guardó se queda. Se perderá lo que llevas '
                        'escrito.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: Text(uncertain ? 'Salir' : 'Descartar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Seguir aquí'),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// El gesto o el botón de volver del teléfono: primero deja la nota; luego,
  /// cierra como la «×».
  void _onBack(bool didPop, Object? _) {
    if (didPop || _busy) return;
    if (_noteOpen) {
      _noteFocus.unfocus();
      setState(() => _noteOpen = false);
    } else {
      _close();
    }
  }

  /// Con algo ya guardado no se cierra sola: hay que avisar de ello.
  bool get _canPop => !_locked && !_dirty && !_noteOpen && _saved.isEmpty;

  /// Esconde el teclado al pasar a otra cosa (elegir categoría, fecha…).
  void _dismissKeyboard() => FocusScope.of(context).unfocus();

  // ---------------------------------------------------------------- cargar

  Future<(List<Account>, List<Category>)> _read() async {
    final id = widget.workspace.id;
    final results = await Future.wait<Object>([
      widget.finance.accounts(id),
      widget.finance.categories(id),
    ]);
    return (results[0] as List<Account>, results[1] as List<Category>);
  }

  /// Las cuentas y las categorías: primero las guardadas en el teléfono, al
  /// instante, y enseguida las del servidor. Sin él se sigue con las guardadas.
  Future<void> _load() async {
    setState(() => _loadFailed = false);
    final last =
        widget.usage?.lastAccount(widget.workspace.id) ??
        Future<String?>.value();
    final fresh = _read().then<(List<Account>, List<Category>)?>(
      (data) => data,
      onError: (Object _) => null,
    );
    final kept = await fromSnapshot(_read);
    final remembered = await last;
    if (!mounted) return;
    if (kept != null) _apply(kept, remembered);
    final data = await fresh;
    if (!mounted) return;
    if (data != null) {
      _apply(data, remembered);
    } else if (!_loaded) {
      setState(() => _loadFailed = true);
    }
  }

  void _apply((List<Account>, List<Category>) data, String? remembered) {
    final first = !_loaded;
    setState(() {
      _accounts = data.$1.where((a) => !a.archived).toList();
      _takeCategories(data.$2);
      _guess = null;
      bool active(String? id) => _accounts.any((a) => a.id == id);
      if (first || !active(_usualAccount)) {
        _usualAccount = active(remembered)
            ? remembered
            : _accounts.firstOrNull?.id;
      }
      if (first && active(widget.account)) {
        _account = widget.account;
        _accountChosen = true;
      } else if (!_editing && !active(_account)) {
        _account = _usualAccount;
        _accountChosen = false;
      }
      if (first && _kind == 'transfer') _destination = widget.destination;
      final source = widget.movement ?? widget.template;
      // Lo del servidor puede traer una cuenta que la copia no tenía: mientras
      // no se haya tocado nada, se rellena otra vez.
      final prefill = source != null && (first || _state == _prefilled);
      if (prefill) _prefill(source);
      _choices.removeWhere(
        (_, choice) => !_categories.any((c) => c.id == choice.id),
      );
      _checkDestination();
      if (prefill) {
        _untouched = _written;
        _prefilled = _state;
      }
      _loaded = true;
    });
    if (first && widget.template != null) _fetchNoteSuggestions();
  }

  /// El orden de las categorías y lo que se aprende del historial. No bloquea la
  /// hoja: si se recuerda el orden de la última vez, sale con ese.
  Future<void> _loadOrder() async {
    final id = widget.workspace.id;
    final recent = _recents();
    final known = await widget.usage?.topCategories(id) ?? const <String>[];
    if (!mounted) return;
    if (known.isNotEmpty) {
      setState(() => _order = known);
    } else {
      _orderTimer = Timer(_orderPatience, () {
        if (mounted && _order == null) setState(() => _order = const []);
      });
    }
    final movements = await recent;
    _orderTimer?.cancel();
    if (!mounted) return;
    final used = _mostUsed(movements ?? const []);
    setState(() {
      _recent = movements ?? const [];
      _guess = null;
      _noHistory =
          !_editing &&
          _saved.isEmpty &&
          movements != null &&
          movements.every((m) => m.kind == 'opening_balance');
      final order = _order;
      if (order == null || order.isEmpty && _category == null) _order = used;
    });
    if (used.isNotEmpty) await widget.usage?.saveTopCategories(id, used);
  }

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

  /// Las categorías usadas en [movements], de más a menos.
  static List<String> _mostUsed(List<Movement> movements) {
    final counts = <String, int>{};
    for (final movement in movements) {
      if (movement.cancelled) continue;
      final id = movement.data['category_id'] as String?;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts.keys.toList()..sort((a, b) => counts[b]! - counts[a]!);
  }

  /// Rellena la hoja con los datos del movimiento que se corrige o se repite. Si
  /// su cuenta o su categoría ya no están activas, queda sin elegir (la API exige
  /// activas); al repetir, sirve la cuenta de siempre.
  void _prefill(Movement movement) {
    final entries = movement.entries;
    bool negative(Map<String, dynamic> e) =>
        BigInt.parse(e['amount_minor'].toString()).isNegative;
    final from = entries.firstWhere(negative, orElse: () => entries.first);
    final to = entries.firstWhere(
      (e) => !negative(e),
      orElse: () => entries.last,
    );
    String? active(Object? id) =>
        _accounts.where((a) => a.id == id).firstOrNull?.id;
    _kind = movement.kind;
    final source = movement.kind == 'income' ? to : from;
    final account = active(source['account_id']);
    _account = account ?? (_editing ? null : _usualAccount);
    _accountChosen = account != null;
    if (_kind == 'transfer') {
      _destination = active(to['account_id']);
    } else {
      final category = movement.data['category_id'] as String?;
      _choices[_kind] = (
        id: _categories.where((c) => c.id == category).firstOrNull?.id,
        chosen: true,
      );
    }
    _amount.text = groupAmount(
      typedAmount(BigInt.parse(to['amount_minor'].toString()).abs()),
    );
    _amount.selection = TextSelection.collapsed(offset: _amount.text.length);
    _note.text = movement.note;
    if (!_editing) return; // Lo que se repite es de hoy.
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

  // ----------------------------------------------------------- lo elegido

  Account? get _source => _accounts.where((a) => a.id == _account).firstOrNull;
  String get _currency => _source?.currency ?? widget.workspace.currency;
  List<Account> get _destinations => _accounts
      .where((a) => a.id != _account && a.currency == _source?.currency)
      .toList();
  Account? get _selectedDestination =>
      _destinations.where((a) => a.id == _destination).firstOrNull;

  /// Deja la cuenta de destino solo si vale. Si no, no se propone otra (sería
  /// mandar el dinero adonde nadie dijo), salvo que solo haya una posible.
  void _checkDestination() {
    if (_kind != 'transfer' || _selectedDestination != null) return;
    final options = _destinations;
    _destination = options.length == 1 ? options.single.id : null;
  }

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

  /// Qué falta para poder guardar, tal como lo dice el botón; null si nada.
  String? get _missing {
    if (_amountMinor == null) return 'Escribe el importe';
    if (_source == null) return 'Elige una cuenta';
    if (_kind == 'transfer') {
      if (_destinations.isEmpty) return 'Falta otra cuenta';
      return _selectedDestination == null ? 'Elige la cuenta de destino' : null;
    }
    return _categories.any((c) => c.id == _category && c.kind == _kind)
        ? null
        : 'Elige una categoría';
  }

  bool get _ready => _loaded && _accounts.isNotEmpty && _missing == null;

  /// Categorías del tipo actual, las más usadas primero.
  List<Category> get _ranked {
    final order = _order ?? const <String>[];
    int place(Category c) {
      final index = order.indexOf(c.id);
      return index < 0 ? order.length : index;
    }

    return _categories.where((c) => c.kind == _kind).toList()..sort((a, b) {
      final byUse = place(a).compareTo(place(b));
      return byUse != 0
          ? byUse
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  void _setKind(String kind) {
    if (_kind == kind) return;
    setState(() {
      _dismissKeyboard();
      Haptics.selection();
      _kind = kind;
      _justSaved = false;
      _proposeAccount();
      _checkDestination();
      _proposeCategory();
    });
    // Las notas de las transferencias no dependen de una categoría.
    _fetchNoteSuggestions();
  }

  void _setAccount(String id) => setState(() {
    Haptics.selection();
    _account = id;
    _accountChosen = true;
    _error = null;
    _checkDestination();
  });

  void _setCategory(String id) {
    setState(() {
      _choices[_kind] = (id: id, chosen: true);
      _justSaved = false;
      _error = null;
      _proposeAccount();
    });
    // Con la categoría elegida ya se puede ir a por sus notas: suelen llegar
    // antes de que se toque la nota.
    _fetchNoteSuggestions();
  }

  /// La cuenta que se suele usar con la categoría elegida (al menos dos veces y
  /// más de la mitad), o la de siempre. Nunca cambia una que eligió la persona,
  /// ni de moneda: lo ya escrito pasaría a valer otra cosa.
  void _proposeAccount() {
    if (_editing || _accountChosen || !_loaded) return;
    final uses = <String, int>{};
    var total = 0;
    if (_kind != 'transfer' && _category != null) {
      for (final movement in _recent) {
        if (movement.cancelled ||
            movement.kind != _kind ||
            movement.data['category_id'] != _category) {
          continue;
        }
        final id = movement.entries.firstOrNull?['account_id'];
        if (id is! String) continue;
        uses[id] = (uses[id] ?? 0) + 1;
        total++;
      }
    }
    final currency = _accounts
        .where((a) => a.id == _usualAccount)
        .firstOrNull
        ?.currency;
    final usual = _accounts.where((a) {
      final count = uses[a.id] ?? 0;
      return a.currency == currency && count >= 2 && count * 2 > total;
    }).firstOrNull;
    _account = usual?.id ?? _usualAccount;
  }

  CategoryGuess? _guess;

  /// La categoría que parece por la nota («Burger King» → Comida rápida), si la
  /// persona no ha elegido una.
  void _proposeCategory() {
    if (_kind == 'transfer' || _categoryChosen || !_loaded) return;
    final note = _note.text.trim();
    final id = note.isEmpty
        ? null
        : (_guess ??= CategoryGuess(
            categories: _categories,
            history: _recent,
          )).guess(note, kind: _kind);
    if (id == _category) return;
    _choices[_kind] = (id: id, chosen: false);
    _proposeAccount();
  }

  void _takeCategories(List<Category> all) {
    _categories = all.where((c) => !c.archived).toList();
    _archivedCategories = all.where((c) => c.archived).toList();
  }

  /// Las vuelve a pedir tras una duda. Sin conexión se queda la duda.
  Future<void> _checkCategories() async {
    try {
      final all = await widget.finance.categories(widget.workspace.id);
      if (!mounted) return;
      setState(() => _takeCategories(all));
      _categoryUnsure = false;
    } catch (_) {
      _categoryUnsure = true;
    }
  }

  /// Crea una categoría sin salir de la hoja (ni perder lo escrito) y la deja
  /// elegida. Devuelve su id, o null si no se creó.
  Future<String?> _createCategory(String name) async {
    if (_categoryUnsure) await _checkCategories();
    if (!mounted) return null;
    final known = {for (final category in _categories) category.id};
    // Se buscó en minúsculas («veterinario»), pero se llama «Veterinario».
    final title = name.trim();
    final result = await showCategoryEditor(
      context,
      workspace: widget.workspace,
      repository: widget.finance,
      name: title.isEmpty ? title : title[0].toUpperCase() + title.substring(1),
      kind: _kind,
      existing: [..._categories, ..._archivedCategories],
      usage: widget.usage,
    );
    if (!mounted) return null;
    if (result.unsure) {
      await _checkCategories();
      if (!mounted) return null;
      // Si al final sí se creó, es la que se quería.
      final arrived = _categories
          .where((c) => c.kind == _kind && !known.contains(c.id))
          .lastOrNull;
      if (arrived != null) setState(() => _guess = null);
      return arrived?.id;
    }
    final category = result.category;
    if (category == null) return null;
    setState(() {
      _categories = [..._categories, category];
      _archivedCategories = [
        for (final c in _archivedCategories)
          if (c.id != category.id) c,
      ];
      _guess = null;
    });
    return category.id;
  }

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
    if (_when == _When.today && !_editing) return now;
    final day = switch (_when) {
      _When.today => now,
      _When.yesterday => DateTime(now.year, now.month, now.day - 1),
      _When.other => _picked!,
    };
    // Al corregir se conserva la hora original; solo cambia el día.
    final time = widget.movement?.occurred;
    return DateTime(
      day.year,
      day.month,
      day.day,
      time?.hour ?? now.hour,
      time?.minute ?? now.minute,
      time?.second ?? 0,
    );
  }

  // --------------------------------------------------------------- guardar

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

  Future<void> _save({bool another = false}) async {
    if (_busy || !widget.workspace.canWrite) return;
    if (_attempt == null && !_ready) return;
    _attempt ??= {
      'kind': _kind,
      'accountId': _account,
      if (_kind == 'transfer')
        'destinationAccountId': _destination
      else
        'categoryId': _category,
      'amountMinor': _amountMinor.toString(),
      'occurredAt': _occurredAt().toUtc().toIso8601String(),
      'note': _note.text,
      // Al corregir no hay operación de alta: el movimiento ya existe.
      if (!_editing) 'operationId': _operation,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await widget.repository.saveMovement(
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
      if (!_editing) _saved.add(SavedMovement(_savedSummary(), id: id));
      if (another) {
        _startAnother();
      } else {
        _reportSaved();
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (!mounted) return;
      final status = error is ApiException ? error.status : null;
      setState(() {
        if (status == null || status >= 500) {
          // Pudo llegar o no. Reintentar es seguro: van los mismos datos y el
          // mismo identificador, y el servidor no lo guarda dos veces.
          _error =
              'No sabemos si llegó a guardarse. Si reintentas y ya estaba '
              'guardado, no se duplica.';
        } else {
          _error = (error as ApiException).message;
          // Rechazo definitivo: se puede corregir y volver a guardar.
          if (status != 409) _attempt = null;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tras «Y otro»: la hoja vacía, con la misma cuenta y el mismo día.
  void _startAnother() {
    // Lo recién anotado ya cuenta en el historial: la próxima vez que se elija
    // esta categoría se le pregunta de nuevo al servidor.
    _serverNotes.remove(_notesKey);
    _notesAsked.remove(_notesKey);
    if (_category case final category? when _note.text.trim().isNotEmpty) {
      _guess?.learn(_kind, _note.text, category);
    }
    setState(() {
      _attempt = null;
      _operation = operationId();
      _usualAccount = _account;
      _amount.clear();
      _note.clear();
      _choices.clear();
      _destination = null;
      _checkDestination();
      _noteOpen = false;
      _justSaved = true;
      _untouched = _written;
    });
    // El cursor vuelve al importe para seguir anotando sin tocar nada más.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _amountFocus.requestFocus();
    });
  }

  // --------------------------------------------------------------- dibujar

  /// Todo a la vista: arriba, fijos, el tipo, el importe, la fecha y la nota;
  /// en medio la cuenta y la categoría (o la cuenta de destino); abajo, el
  /// teclado entero y guardar.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final kindName = (movementNames[_kind] ?? 'movimiento').toLowerCase();
    // Mientras cargan las cuentas ya se puede teclear; al corregir o repetir se
    // espera, porque el importe viene puesto.
    final keypad =
        !_noteOpen &&
        !_loadFailed &&
        (_loaded ? _accounts.isNotEmpty : widget.template == null && !_editing);
    return ListenableBuilder(
      // Si se puede cerrar sin preguntar depende de lo escrito: lo sigue desde
      // fuera, sin rehacer la hoja (que va entera en `child`).
      listenable: _amount,
      builder: (context, child) => PopScope(
        canPop: _canPop,
        onPopInvokedWithResult: _onBack,
        child: child!,
      ),
      child: MovementFlow(
        label: _editing
            ? 'Corregir movimiento'
            : widget.template == null
            ? 'Nuevo movimiento'
            : 'Repetir movimiento',
        // El tipo de un movimiento no se cambia: se anula y se crea otro.
        header: _editing
            ? MovementFlowTitle('Corregir $kindName')
            : MovementTypeSelector(
                selected: _kind,
                onSelected: _locked ? null : _setKind,
              ),
        onClose: _busy ? null : _close,
        trailing: widget.onBatch == null
            ? null
            : IconButton.filledTonal(
                tooltip: 'Anotar varios',
                onPressed: _busy
                    ? null
                    : () {
                        Haptics.selection();
                        _close(then: widget.onBatch);
                      },
                style: movementFlowButtonStyle(scheme),
                icon: const Icon(LucideIcons.listPlus, size: 20),
              ),
        pinned: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _notice(theme),
            _amountField(theme),
            if (!_noteOpen) ...[const SizedBox(height: 10), _details()],
          ],
        ),
        content: (compact) =>
            _noteOpen ? _noteEditor(theme) : _form(theme, compact),
        keypad: keypad
            ? (height) => AmountKeypad(
                onKey: _locked ? null : _keypad,
                keyHeight: height,
              )
            : null,
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(error, style: TextStyle(color: scheme.error)),
                ),
              ),
            _withAmount(() => _saveButtons(theme)),
          ],
        ),
      ),
    );
  }

  /// Encima del importe, en un hueco que siempre está (así nada se mueve): lo
  /// que se acaba de guardar con «Y otro», o que se está repitiendo.
  Widget _notice(ThemeData theme) {
    final saved = _justSaved ? _saved.lastOrNull : null;
    final text = saved != null
        ? '${_saved.length == 1 ? 'Guardado' : '${_saved.length} guardados'} · ${saved.text}'
        : widget.template != null
        ? 'Repetir movimiento'
        : null;
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      alignment: Alignment.center,
      child: text == null
          ? null
          : Semantics(
              liveRegion: saved != null,
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: saved == null
                      ? theme.colorScheme.onSurfaceVariant
                      : PistoColors.of(context).income,
                  fontWeight: saved == null ? null : FontWeight.w700,
                ),
              ),
            ),
    );
  }

  /// «Guardar gasto» y, al lado, «Y otro»: guarda y deja la hoja lista para el
  /// siguiente. Mientras falta algo, el botón dice qué. Con letra grande van uno
  /// bajo el otro.
  Widget _saveButtons(ThemeData theme) {
    final scheme = theme.colorScheme;
    final retry = _attempt != null && !_busy;
    final missing = _attempt == null && _loaded && _accounts.isNotEmpty
        ? _missing
        : null;
    final enabled =
        (_ready || _attempt != null) && !_busy && widget.workspace.canWrite;
    final save = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        disabledBackgroundColor: missing == null
            ? null
            : scheme.primaryContainer,
        disabledForegroundColor: missing == null
            ? null
            : PistoColors.of(context).actionText,
      ),
      onPressed: enabled ? () => _save() : null,
      // Mientras guarda, tres puntos en el mismo botón: no cambia de tamaño ni
      // de sitio.
      child: _busy
          ? const PistoLoader(size: 18, label: 'Guardando…')
          : Text(
              retry
                  ? 'Reintentar'
                  : missing ??
                        (_editing
                            ? 'Guardar cambios'
                            : 'Guardar ${movementNames[_kind]!.toLowerCase()}'),
            ),
    );
    if (_editing || retry) return save;
    final another = OutlinedButton(
      onPressed: enabled ? () => _save(another: true) : null,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant, width: 1.5),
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

  Widget _form(ThemeData theme, bool compact) {
    if (_loadFailed) return _loadError(theme);
    if (!_loaded) return _skeleton(theme.colorScheme, compact);
    if (_accounts.isEmpty) {
      return const Text(
        'Necesitas una cuenta activa. Crea una en Cuentas para registrar tu movimiento.',
      );
    }
    final transfer = _kind == 'transfer';
    // Las cuentas a la vista, como tarjetitas de colores: se elige de un toque,
    // sin abrir otra hoja.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_source == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'La cuenta de este movimiento ya no está activa. Elige otra o restáurala desde Cuentas.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (transfer) _label(theme, 'Sale de'),
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: _kind == 'income'
              ? '¿A qué cuenta entra?'
              : '¿De qué cuenta sale?',
          child: _withAmount(
            () => AccountMiniCardRow(
              accounts: _accounts,
              selected: _account,
              preview: _preview(_source, out: _kind != 'income'),
              onSelected: _locked ? null : _setAccount,
            ),
          ),
        ),
        SizedBox(height: transfer ? 8 : 12),
        if (transfer) ...[
          _label(theme, 'Va a'),
          if (_destinations.isEmpty)
            Text(
              'Necesitas otra cuenta activa en $_currency para hacer esta transferencia.',
            )
          else
            Semantics(
              container: true,
              explicitChildNodes: true,
              label: '¿A qué cuenta va?',
              child: _withAmount(
                () => AccountMiniCardRow(
                  key: const ValueKey('transfer-destinations'),
                  accounts: _destinations,
                  selected: _destination,
                  preview: _preview(_selectedDestination, out: false),
                  onSelected: _locked
                      ? null
                      : (id) {
                          Haptics.selection();
                          setState(() => _destination = id);
                        },
                ),
              ),
            ),
        ] else if (_order == null)
          CategoryTilesSkeleton(compact: compact)
        else ...[
          if (_ranked.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Aún no tienes categorías de este tipo. Crea la primera para continuar.',
              ),
            ),
          CategoryTiles(
            key: ValueKey(_kind),
            categories: _ranked,
            frequentIds: {...?_order},
            selected: _category,
            suggested: !_categoryChosen,
            compact: compact,
            onSelected: _locked ? null : _setCategory,
            onCreate: _createCategory,
          ),
        ],
      ],
    );
  }

  Widget _label(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: ExcludeSemantics(
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );

  /// Cómo quedará [account] con el importe escrito; null si aún no hay importe o
  /// los saldos están ocultos.
  AccountPreview? _preview(Account? account, {required bool out}) {
    final amount = _amountMinor;
    final privacy = PrivacyScope.of(context);
    if (account == null || amount == null || privacy.hideTotals) return null;
    var before = account.balance;
    // Al corregir, el saldo ya cuenta con el movimiento tal como estaba.
    for (final entry in widget.movement?.entries ?? const []) {
      if (entry['account_id'] == account.id) {
        before -= BigInt.parse(entry['amount_minor'].toString());
      }
    }
    final after = out ? before - amount : before + amount;
    String total(BigInt value) => privacy.total(value, account.currency);
    // Una tarjeta de crédito en negativo no está sin fondos: es lo que se debe.
    if (account.kind == 'credit' && after.isNegative) {
      return AccountPreview('Deberás ${total(after.abs())}');
    }
    if (!out) return AccountPreview('Tendrá ${total(after)}');
    return after.isNegative
        ? AccountPreview('Faltan ${total(after.abs())}', short: true)
        : AccountPreview('Quedan ${total(after)}');
  }

  // --------------------------------------------------------------- importe

  /// Rehace [build] con cada tecla del importe. Todo lo que en la hoja se
  /// calcule con la cifra (la cifra misma, lo que falta para guardar, cómo
  /// quedará la cuenta) va aquí dentro: una tecla ya no rehace la hoja entera.
  Widget _withAmount(Widget Function() build) =>
      ListenableBuilder(listenable: _amount, builder: (context, _) => build());

  /// Cada tecla rehace solo lo que va en [_withAmount]. El resto de la hoja se
  /// rehace si la tecla, además, quita el aviso de guardado o un error.
  void _onAmountChanged() {
    final clears = _justSaved || (_attempt == null && _error != null);
    if (!clears) return;
    setState(() {
      _justSaved = false;
      if (_attempt == null) _error = null;
    });
  }

  /// Una tecla del teclado de la hoja.
  void _keypad(String key) {
    final next = applyAmountKey(_amount.value, key);
    if (next == _amount.value) return;
    _amount.value = next;
    if (key == amountKeypadClear) return _onAmountChanged();
    if (!_amountFocus.hasFocus) _amountFocus.requestFocus();
    _onAmountChanged();
  }

  /// El importe, enorme: es lo que se viene a escribir. Solo se encoge cuando la
  /// cifra es larga, para que quepa sin desplazarse dentro del campo.
  Widget _amountField(ThemeData theme) {
    final symbol = currencySymbol(_currency);
    final scheme = theme.colorScheme;
    return Semantics(
      label: 'Importe en $_currency',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Toda la franja vale para volver al importe, no solo la cifra.
        onTap: _locked ? null : _amountFocus.requestFocus,
        child: _withAmount(() {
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
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              ExcludeSemantics(
                child: Text(
                  symbol,
                  style: _amount.text.isEmpty
                      ? style?.copyWith(color: scheme.outline)
                      : style,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                // El campo mide lo que mide el importe, pegado al símbolo: con él
                // vacío, el cursor va delante del «0» y no encima.
                child: IntrinsicWidth(
                  child: TextField(
                    key: amountFieldKey,
                    controller: _amount,
                    focusNode: _amountFocus,
                    enabled: !_locked,
                    autofocus: true,
                    // El teclado es el de la hoja: el del sistema no se abre (uno
                    // físico sigue funcionando).
                    keyboardType: TextInputType.none,
                    cursorColor: scheme.primary,
                    cursorWidth: 3,
                    textInputAction: TextInputAction.done,
                    style: style,
                    inputFormatters: const [GroupedAmountFormatter()],
                    onChanged: (_) => _onAmountChanged(),
                    onSubmitted: (_) => _dismissKeyboard(),
                    // Sin subrayado ni caja: el cursor y el «0» en tono suave
                    // bastan para ver dónde se teclea.
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      // Un poco a la derecha: el cursor va delante, sin taparlo.
                      hint: Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          '0',
                          style: style?.copyWith(color: scheme.outline),
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  // ---------------------------------------------------------- fecha y nota

  /// Bajo el importe, en una fila que empieza siempre en el mismo sitio: el día,
  /// la nota y lo que ya anotaste en esta categoría, que se pone de un toque.
  Widget _details() {
    final note = _note.text.trim();
    final suggestions = [
      for (final text in matchingNoteSuggestions(_noteChips, note))
        if (noteKey(text) != noteKey(note)) text,
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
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
            label: note.isEmpty ? 'Nota' : note,
            semanticLabel: note.isEmpty ? 'Añadir nota' : 'Nota: $note',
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
    );
  }

  /// La nota, con el teclado del dispositivo: mientras se escribe ocupa el sitio
  /// de lo demás, con el importe y «Guardar» a la vista.
  Widget _noteEditor(ThemeData theme) {
    final guessed = _categoryChosen
        ? null
        : _categories.where((c) => c.id == _category).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          // Las sugerencias y la categoría se ajustan a lo que se escribe.
          onChanged: (_) => setState(_proposeCategory),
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
        // Todo lo que va y viene mientras se escribe, debajo: así el campo no se
        // mueve. Primero, adónde irá (desde aquí también se puede guardar).
        if (guessed != null && _kind != 'transfer')
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Row(
                children: [
                  CategoryDot(
                    category: movementCategoryPresentation(guessed),
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Irá a ${guessed.name} · sugerida',
                      semanticsLabel:
                          'Irá a ${guessed.name}, sugerida por Pisto',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
          ),
        NoteSuggestionChips(
          suggestions: _noteChips,
          note: _note.text,
          onChanged: _locked ? null : _pickNote,
        ),
      ],
    );
  }

  /// Lo que el servidor sugiere por «tipo|categoría», ya respondido. Ver
  /// [_fetchNoteSuggestions].
  final Map<String, List<String>> _serverNotes = {};
  final Set<String> _notesAsked = {};

  String get _notesKey =>
      '$_kind|${_kind == 'transfer' ? '' : _category ?? ''}';

  /// Lo que ya anotaste en esta categoría (o en otras transferencias). Si el
  /// servidor ya respondió, sale de todo el historial; mientras tanto, o si no
  /// pudo responder, de los últimos movimientos que descarga la hoja (así siempre
  /// hay algo que ofrecer, y al instante).
  ///
  /// Al llegar la respuesta, las que ya se veían siguen en su sitio y las nuevas
  /// van detrás: no se cambian justo cuando se van a tocar.
  List<String> get _noteChips {
    final recent = noteSuggestions(
      _recent,
      kind: _kind,
      categoryId: _kind == 'transfer' ? null : _category,
    );
    final server = _serverNotes[_notesKey];
    if (server == null) return recent;
    final known = {for (final text in server) noteKey(text)};
    final shown = [
      for (final text in recent)
        if (known.contains(noteKey(text))) text,
    ];
    final keys = {for (final text in shown) noteKey(text)};
    return [
      ...shown,
      for (final text in server)
        if (!keys.contains(noteKey(text))) text,
    ].take(maxNoteSuggestions).toList();
  }

  /// Pregunta al servidor por las notas de la categoría elegida (una sola vez
  /// por categoría y tipo). Sin respuesta no pasa nada: se siguen ofreciendo las
  /// de los movimientos recientes.
  Future<void> _fetchNoteSuggestions() async {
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
      _proposeCategory();
    });
  }

  // ------------------------------------------------------------- al cargar

  Widget _skeleton(ColorScheme scheme, bool compact) => Column(
    children: [
      SizedBox(
        height: 72,
        child: Row(
          spacing: 8,
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_kind != 'transfer') CategoryTilesSkeleton(compact: compact),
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
                child: Sinks(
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
            ),
            if (clear != null)
              Tooltip(
                message: 'Quitar nota',
                child: Sinks(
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
              ),
          ],
        ),
      ),
    );
  }
}
