import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/api/api_client.dart';
import '../../../core/money_format.dart';
import '../../../core/motion/haptics.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/staggered_entry.dart';
import '../../../core/operation_id.dart';
import '../../../core/privacy.dart';
import '../../../core/theme/semantic_colors.dart';
import '../../../core/usage_store.dart';
import '../../../core/widgets/pisto_loader.dart';
import '../../accounts/account_mini_card.dart';
import '../../categories/category.dart';
import '../../merchants/note_dot.dart';
import '../../workspaces/finance_repository.dart';
import '../movement_category_picker.dart';
import '../movement_flow.dart';
import '../movement_groups.dart';
import '../movement_repository.dart';
import '../movement_row.dart';
import 'batch_parser.dart';
import 'category_guess.dart';
import '../../../core/motion/sheets.dart';
import '../../../core/widgets/pressable.dart';

/// Abre «Anotar varios» a pantalla completa. Devuelve cuántos movimientos se
/// guardaron (0 si ninguno).
Future<int> showBatchAdd(
  BuildContext context, {
  required Workspace workspace,
  required FinanceRepository finance,
  required MovementRepository repository,
  UsageStore? usage,
  DateTime Function()? now,
}) async {
  final saved = await showPistoSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: .96,
      child: BatchAddSheet(
        workspace: workspace,
        finance: finance,
        repository: repository,
        usage: usage,
        now: now,
      ),
    ),
  );
  return saved ?? 0;
}

/// Clave del campo de texto del lote (para las pruebas).
const batchTextKey = ValueKey<String>('batch-text');

/// Un movimiento del lote, ya revisable: lo que se entendió de una línea más
/// lo que la persona corrigió.
class BatchItem {
  BatchItem({
    required this.kind,
    required this.amountMinor,
    required this.day,
    required this.note,
    required this.order,
    required this.line,
    required this.source,
    this.categoryId,
    this.guessed = false,
  });

  String kind;
  BigInt amountMinor;
  DateTime day;
  String note;
  String? categoryId;

  /// La categoría la puso Pisto (no la persona).
  bool guessed;

  /// El orden en que se escribió (para la hora dentro del día).
  final int order;

  /// En qué renglón estaba y qué decía con su día: al volver al texto se sabe
  /// cuál es, para no repetirlo.
  int line;
  final (String, DateTime) source;

  /// Una por movimiento y por intento: reintentar nunca lo duplica.
  String operation = operationId();
  bool saved = false;

  /// El mismo movimiento en otro sitio de la lista.
  BatchItem moved({required int order, required int line}) => BatchItem(
    kind: kind,
    amountMinor: amountMinor,
    day: day,
    note: note,
    order: order,
    line: line,
    source: source,
    categoryId: categoryId,
    guessed: guessed,
  )..operation = operation;
}

enum _Phase { write, review }

/// Registrar muchos movimientos de una vez: se escriben como una lista («150
/// almuerzo», «ayer 800 gasolina»), Pisto los entiende y sugiere la categoría
/// de cada uno, se revisan y se guardan todos juntos.
class BatchAddSheet extends StatefulWidget {
  const BatchAddSheet({
    super.key,
    required this.workspace,
    required this.finance,
    required this.repository,
    this.usage,
    this.now,
  });

  final Workspace workspace;
  final FinanceRepository finance;
  final MovementRepository repository;
  final UsageStore? usage;
  final DateTime Function()? now;

  @override
  State<BatchAddSheet> createState() => _BatchAddSheetState();
}

class _BatchAddSheetState extends State<BatchAddSheet> {
  final _text = TextEditingController();
  final _textFocus = FocusNode();
  _Phase _phase = _Phase.write;
  List<Account> _accounts = [];
  List<Category> _categories = [];
  List<Movement> _history = [];
  CategoryGuess? _guess;
  String? _account;
  bool _loaded = false, _loadFailed = false, _saving = false;
  String? _error;
  List<BatchItem> _items = [];

  /// Renglones que se quitaron al revisar: tampoco vuelven con el texto.
  final Set<int> _dropped = {};
  List<BatchLine> _unclear = [];

  /// El movimiento que se está guardando ahora (para su indicador).
  BatchItem? _current;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loaded = false;
      _loadFailed = false;
    });
    final id = widget.workspace.id;
    final last = widget.usage?.lastAccount(id) ?? Future<String?>.value();
    Future<List<Movement>> history() async {
      try {
        return (await widget.repository.movements(id, {
          'limit': '100',
          'offset': '0',
        })).items;
      } catch (_) {
        return []; // Sin historial se sugiere con los nombres y los temas.
      }
    }

    final recent = history();
    try {
      final results = await Future.wait<Object>([
        widget.finance.accounts(id),
        widget.finance.categories(id),
      ]);
      final accounts = (results[0] as List<Account>)
          .where((a) => !a.archived)
          .toList();
      final categories = (results[1] as List<Category>)
          .where((c) => !c.archived)
          .toList();
      final remembered = await last;
      final movements = await recent;
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _history = movements;
        _guess = CategoryGuess(categories: categories, history: movements);
        _account = accounts.any((a) => a.id == remembered)
            ? remembered
            : accounts.firstOrNull?.id;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Account? get _source => _accounts.where((a) => a.id == _account).firstOrNull;
  String get _currency => _source?.currency ?? widget.workspace.currency;

  BatchParse get _parse => parseBatch(_text.text, now: _now);

  /// Del texto a la lista para revisar, con la categoría sugerida.
  void _review() {
    final parse = _parse;
    if (parse.understood.isEmpty) return;
    Haptics.selection();
    FocusScope.of(context).unfocus();
    final guess = _guess!;
    // Lo ya guardado se queda en la lista. Lo que sigue escrito igual conserva
    // lo que se le corrigió y, sobre todo, su operación: si el intento de antes
    // llegó al servidor, guardarlo otra vez no lo duplica.
    final saved = _items.where((i) => i.saved).toList();
    final before = <(String, DateTime), List<BatchItem>>{};
    for (final item in _pending) {
      before.putIfAbsent(item.source, () => []).add(item);
    }
    final next = _items.fold(0, (n, i) => i.order >= n ? i.order + 1 : n);
    setState(() {
      _dropped.clear();
      _items = [
        ...saved,
        for (final (i, line) in parse.understood.indexed)
          () {
            final source = (line.source, line.day);
            final same = before[source];
            if (same != null && same.isNotEmpty) {
              return same.removeAt(0).moved(order: next + i, line: line.line);
            }
            final kind = line.income ? 'income' : 'expense';
            final category = guess.guess(line.note, kind: kind);
            return BatchItem(
              kind: kind,
              amountMinor: line.amountMinor!,
              day: line.day,
              note: line.note,
              order: next + i,
              line: line.line,
              source: source,
              categoryId: category,
              guessed: category != null,
            );
          }(),
      ];
      _unclear = parse.unclear;
      _error = null;
      _phase = _Phase.review;
    });
  }

  void _backToWrite() {
    Haptics.selection();
    // Lo que ya se guardó (o se quitó) sale del texto: si no, al revisarlo de
    // nuevo se guardaría otra vez.
    final gone = {
      ..._dropped,
      for (final item in _items)
        if (item.saved) item.line,
    };
    if (gone.isNotEmpty) {
      _dropped.clear();
      for (final item in _items) {
        if (item.saved) item.line = -1; // Su renglón ya no está en el texto.
      }
      final rows = _text.text.split(RegExp(r'\r?\n'));
      _text.text = [
        for (final (i, row) in rows.indexed)
          if (!gone.contains(i)) row,
      ].join('\n');
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    }
    setState(() {
      _phase = _Phase.write;
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _textFocus.requestFocus();
    });
  }

  List<BatchItem> get _pending => [
    for (final item in _items)
      if (!item.saved) item,
  ];

  /// Hay algo que se perdería al cerrar: el texto, mientras se escribe, o los
  /// movimientos sin guardar, mientras se revisan.
  bool get _dirty => _phase == _Phase.write
      ? _text.text.trim().isNotEmpty
      : _pending.isNotEmpty;

  /// Cierra la hoja; si hay algo por guardar, pregunta antes.
  Future<void> _close() async {
    if (_saving) return;
    if (_dirty && !await _confirmDiscard()) return;
    if (mounted) Navigator.pop(context, _items.where((i) => i.saved).length);
  }

  Future<bool> _confirmDiscard() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Salir sin guardar?'),
          content: Text(
            _items.any((i) => i.saved)
                ? 'Lo que ya se guardó se queda. Se perderá lo que falta.'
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

  List<BatchItem> get _missing => [
    for (final item in _pending)
      if (!_categories.any(
        (c) => c.id == item.categoryId && c.kind == item.kind,
      ))
        item,
  ];

  /// La hora de cada uno: hoy, la de ahora (unos segundos antes por cada uno
  /// que viene detrás); otro día, el mediodía más su orden. Así quedan en la
  /// lista en el orden en que se escribieron.
  DateTime _occurredAt(BatchItem item) {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    if (item.day == today) {
      final last = _items.fold(0, (n, i) => i.order > n ? i.order : n);
      return now.subtract(Duration(seconds: last + 1 - item.order));
    }
    return DateTime(
      item.day.year,
      item.day.month,
      item.day.day,
      12,
    ).add(Duration(seconds: item.order));
  }

  Future<void> _saveAll() async {
    if (_saving || !widget.workspace.canWrite) return;
    final missing = _missing;
    if (missing.isNotEmpty) {
      // Lleva a lo que falta en vez de solo decirlo.
      await _edit(missing.first);
      return;
    }
    final source = _source;
    if (source == null) return;
    // Un momento al final para ver la última palomita antes de cerrar.
    final linger = motionDuration(context, const Duration(milliseconds: 450));
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final item in _pending) {
        setState(() => _current = item);
        await widget.repository.saveMovement(widget.workspace.id, {
          'kind': item.kind,
          'accountId': source.id,
          'categoryId': item.categoryId,
          'amountMinor': item.amountMinor.toString(),
          'occurredAt': _occurredAt(item).toUtc().toIso8601String(),
          'note': item.note,
          'operationId': item.operation,
        });
        if (!mounted) return;
        Haptics.selection();
        setState(() => item.saved = true);
      }
      await widget.usage?.saveLastAccount(widget.workspace.id, source.id);
      Haptics.saved();
      await Future<void>.delayed(linger);
      if (mounted) Navigator.pop(context, _items.length);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiException
            ? '${error.message.trim().replaceFirst(RegExp(r'[.\s]*$'), '')}. '
                  'Lo guardado se queda. Reintenta lo que falta.'
            : 'No pudimos guardar todos. Lo guardado se queda. Reintenta lo que falta.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _current = null;
        });
      }
    }
  }

  /// Corrige un movimiento de la lista. Al elegir una categoría, los demás
  /// con la misma nota y sin categoría elegida a mano la toman también.
  Future<void> _edit(BatchItem item) async {
    if (_saving || item.saved) return;
    final frequent = <String>{
      for (final m in _history)
        if (m.data['category_id'] case final String id) id,
    };
    final result = await showPistoSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ItemEditor(
        item: item,
        categories: _categories,
        frequent: frequent,
        currency: _currency,
        now: _now,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.remove) {
        _items.remove(item);
        _dropped.add(item.line);
        return;
      }
      final changedCategory = result.categoryId != item.categoryId;
      item
        ..kind = result.kind
        ..amountMinor = result.amountMinor!
        ..note = result.note
        ..day = result.day!
        ..categoryId = result.categoryId;
      if (changedCategory && result.categoryId != null) {
        item.guessed = false;
        _guess?.learn(item.kind, item.note, result.categoryId!);
        final key = item.note.trim().toLowerCase();
        for (final other in _items) {
          if (other == item || other.saved || other.kind != item.kind) continue;
          if (other.note.trim().toLowerCase() != key) continue;
          if (other.categoryId == null || other.guessed) {
            other
              ..categoryId = result.categoryId
              ..guessed = true;
          }
        }
      }
    });
    if (_items.isEmpty) _backToWrite();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: MovementFlow(
        label: 'Anotar varios',
        header: MovementFlowTitle(
          'Anotar varios',
          detail: widget.workspace.name,
        ),
        onClose: _saving ? null : _close,
        content: (_) => AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.standard),
          switchInCurve: PistoMotion.curve,
          switchOutCurve: PistoMotion.curve,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: Offset(_phase == _Phase.review ? .06 : -.06, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(_phase),
            child: _phase == _Phase.write ? _write(theme) : _reviewList(theme),
          ),
        ),
        actions: _actions(theme),
      ),
    );
  }

  Widget _write(ThemeData theme) {
    final scheme = theme.colorScheme;
    if (_loadFailed) {
      return Column(
        children: [
          const Text('No pudimos cargar tus cuentas y categorías.'),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _load, child: const Text('Reintentar')),
        ],
      );
    }
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: PistoLoader(size: 22, label: 'Cargando')),
      );
    }
    if (_accounts.isEmpty) {
      return const Text(
        'Necesitas una cuenta activa. Crea una en Cuentas para registrar tus movimientos.',
      );
    }
    final parse = _parse;
    final understood = parse.understood;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Escribe uno por línea, con el importe y en qué fue. Pisto entiende la '
          'fecha y sugiere la categoría.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Material(
          color: theme.brightness == Brightness.dark
              ? scheme.surfaceContainerHigh
              : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: TextField(
            key: batchTextKey,
            controller: _text,
            focusNode: _textFocus,
            autofocus: true,
            minLines: 7,
            maxLines: 14,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              hintText: '150 almuerzo\nayer 800 gasolina\nlunes\n300 súper\n85 uber\n+12000 sueldo',
              hintStyle: theme.textTheme.bodyLarge?.copyWith(
                height: 1.5,
                color: scheme.onSurfaceVariant.withValues(alpha: .55),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _UnderstoodCount(
          count: understood.length,
          unclear: parse.unclear.length,
          total: understood
              .where((l) => !l.income)
              .fold(BigInt.zero, (sum, l) => sum + l.amountMinor!),
          currency: _currency,
        ),
        const SizedBox(height: 18),
        Text(
          '¿De qué cuenta?',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        AccountMiniCardRow(
          accounts: _accounts,
          selected: _account,
          onSelected: (id) => setState(() => _account = id),
        ),
        const SizedBox(height: 18),
        const _Tips(),
      ],
    );
  }

  Widget _reviewList(ThemeData theme) {
    final scheme = theme.colorScheme;
    final privacy = PrivacyScope.of(context);
    final expenses = _items.where((i) => i.kind == 'expense').toList();
    final incomes = _items.where((i) => i.kind == 'income').toList();
    BigInt sum(List<BatchItem> list) =>
        list.fold(BigInt.zero, (s, i) => s + i.amountMinor);
    final days = <DateTime, List<BatchItem>>{};
    for (final item
        in [..._items]..sort((a, b) {
          final byDay = b.day.compareTo(a.day);
          return byDay != 0 ? byDay : a.order.compareTo(b.order);
        })) {
      days.putIfAbsent(item.day, () => []).add(item);
    }
    final missing = _missing.length;
    var index = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (expenses.isNotEmpty)
              _SummaryPill(
                label:
                    '${expenses.length} ${expenses.length == 1 ? 'gasto' : 'gastos'}',
                value: privacy.amount(sum(expenses), _currency),
                color: PistoColors.of(context).negative,
              ),
            if (incomes.isNotEmpty)
              _SummaryPill(
                label:
                    '${incomes.length} ${incomes.length == 1 ? 'ingreso' : 'ingresos'}',
                value: privacy.amount(sum(incomes), _currency),
                color: PistoColors.of(context).income,
              ),
            _SummaryPill(
              label: 'en',
              value: _source?.name ?? '',
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedSwitcher(
          duration: motionDuration(context, PistoMotion.fast),
          child: Text(
            key: ValueKey(missing),
            missing == 0
                ? 'Toca uno para corregirlo.'
                : 'Falta la categoría de $missing. Toca para elegirla.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: missing == 0
                  ? scheme.onSurfaceVariant
                  : PistoColors.of(context).actionText,
              fontWeight: missing == 0 ? null : FontWeight.w700,
            ),
          ),
        ),
        for (final entry in days.entries) ...[
          DayCard(
            top: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
              child: Text(
                dayLabel(entry.key, now: _now),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          for (final (i, item) in entry.value.indexed)
            DayCard(
              divider: i > 0,
              bottom: i == entry.value.length - 1,
              child: StaggeredEntry(
                index: index++,
                child: _ItemRow(
                  item: item,
                  category: _categories
                      .where((c) => c.id == item.categoryId)
                      .firstOrNull,
                  currency: _currency,
                  saving: _current == item,
                  onTap: _saving ? null : () => _edit(item),
                ),
              ),
            ),
        ],
        if (_unclear.isNotEmpty) ...[
          const SizedBox(height: 14),
          Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: .6),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.circleHelp,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _unclear.length == 1
                              ? 'Esta línea no tiene importe y no se guardará'
                              : 'Estas ${_unclear.length} líneas no tienen importe y no se guardarán',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final line in _unclear)
                    Padding(
                      padding: const EdgeInsets.only(left: 26, bottom: 2),
                      child: Text(
                        '«${line.source}»',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _saving ? null : _backToWrite,
                      child: const Text('Corregir el texto'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _actions(ThemeData theme) {
    if (_phase == _Phase.write) {
      final count = _loaded ? _parse.understood.length : 0;
      return FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: count > 0 ? _review : null,
        child: Text(
          count == 0
              ? 'Revisar'
              : count == 1
              ? 'Revisar 1 movimiento'
              : 'Revisar $count movimientos',
        ),
      );
    }
    final pending = _pending.length;
    final missing = _missing.length;
    final done = _items.length - pending;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _saving || !widget.workspace.canWrite || pending == 0
              ? null
              : _saveAll,
          child: _saving
              ? Text('Guardando ${done + 1} de ${_items.length}…')
              : Text(
                  missing > 0
                      ? (missing == 1
                            ? 'Elegir 1 categoría'
                            : 'Elegir $missing categorías')
                      : _error != null
                      ? 'Reintentar ($pending)'
                      : pending == 1
                      ? 'Guardar 1 movimiento'
                      : 'Guardar $pending movimientos',
                ),
        ),
        if (!_saving)
          TextButton(
            onPressed: _backToWrite,
            child: const Text('Volver a escribir'),
          ),
      ],
    );
  }
}

/// «Entendí 5 · L 2,350.00 en gastos» mientras se escribe.
class _UnderstoodCount extends StatelessWidget {
  const _UnderstoodCount({
    required this.count,
    required this.unclear,
    required this.total,
    required this.currency,
  });
  final int count, unclear;
  final BigInt total;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final privacy = PrivacyScope.of(context);
    final text = count == 0
        ? (unclear == 0
              ? 'Aún no hay movimientos.'
              : 'Falta el importe en lo que escribiste.')
        : [
            count == 1 ? 'Entendí 1 movimiento' : 'Entendí $count movimientos',
            if (total > BigInt.zero)
              '${privacy.amount(total, currency)} en gastos',
            if (unclear > 0)
              unclear == 1
                  ? '1 línea sin importe'
                  : '$unclear líneas sin importe',
          ].join(' · ');
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          AnimatedContainer(
            duration: motionDuration(context, PistoMotion.fast),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: count > 0
                  ? PistoColors.of(context).income
                  : scheme.outlineVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: motionDuration(context, PistoMotion.fast),
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                text,
                key: ValueKey(text),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cómo escribir, en ejemplos cortos.
class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tips = [
      ('85 uber', 'importe y en qué fue'),
      ('ayer 800 gasolina', 'hoy, ayer, antier, «12/12» o «12 dic»'),
      ('lunes', 'sola en su línea, y las de abajo son de ese día'),
      ('+12000 sueldo', 'con «+» es un ingreso'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Así lo entiende',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final (example, meaning) in tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    example,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      meaning,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? theme.colorScheme.surfaceContainerHigh
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text.rich(
        TextSpan(
          text: '$label ',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          children: [
            TextSpan(
              text: value,
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        style: theme.textTheme.labelLarge,
      ),
    );
  }
}

/// Un movimiento de la lista: su categoría (o que falta), la nota y el
/// importe; al guardarse, una palomita.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.category,
    required this.currency,
    required this.saving,
    required this.onTap,
  });
  final BatchItem item;
  final Category? category;
  final String currency;
  final bool saving;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final privacy = PrivacyScope.of(context);
    final income = item.kind == 'income';
    final amount = privacy.amount(
      income ? item.amountMinor : -item.amountMinor,
      currency,
      signed: true,
    );
    final missing = category == null;
    final title = item.note.isEmpty
        ? (category?.name ?? 'Sin nota')
        : item.note;
    return Semantics(
      button: onTap != null,
      label:
          '$title, $amount, ${missing ? 'sin categoría' : category!.name}'
          '${item.saved ? ', guardado' : ''}',
      excludeSemantics: true,
      child: Sinks(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, PistoMotion.standard),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: CurvedAnimation(
                      parent: animation,
                      curve: PistoMotion.spring,
                    ),
                    child: child,
                  ),
                  child: item.saved
                      ? Container(
                          key: const ValueKey('saved'),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.income,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            LucideIcons.check,
                            color: Colors.white,
                            size: 22,
                          ),
                        )
                      : saving
                      ? SizedBox(
                          key: const ValueKey('saving'),
                          width: 40,
                          height: 40,
                          child: Center(
                            child: PistoLoader(
                              size: 16,
                              color: scheme.onSurface,
                              label: 'Guardando',
                            ),
                          ),
                        )
                      : missing
                      ? Container(
                          key: const ValueKey('missing'),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.actionText,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            LucideIcons.shapes,
                            size: 18,
                            color: colors.actionText,
                          ),
                        )
                      : NoteDot(
                          key: ValueKey(category!.id),
                          note: item.note,
                          category: movementCategoryPresentation(category!),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        missing
                            ? 'Elige la categoría'
                            : '${category!.name}${item.guessed ? ' · sugerida' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: missing
                              ? colors.actionText
                              : scheme.onSurfaceVariant,
                          fontWeight: missing ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  amount,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: income ? colors.income : scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditResult {
  const _EditResult({
    required this.kind,
    required this.amountMinor,
    required this.note,
    required this.day,
    required this.categoryId,
  }) : remove = false;
  const _EditResult.remove()
    : kind = '',
      amountMinor = null,
      note = '',
      day = null,
      categoryId = null,
      remove = true;
  final String kind;
  final BigInt? amountMinor;
  final String note;
  final DateTime? day;
  final String? categoryId;
  final bool remove;
}

/// Corregir un movimiento del lote: tipo, importe, nota, día y categoría.
class _ItemEditor extends StatefulWidget {
  const _ItemEditor({
    required this.item,
    required this.categories,
    required this.frequent,
    required this.currency,
    required this.now,
  });
  final BatchItem item;
  final List<Category> categories;
  final Set<String> frequent;
  final String currency;
  final DateTime now;

  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  late String _kind = widget.item.kind;
  late final _amount = TextEditingController(
    text: _typed(widget.item.amountMinor),
  );
  late final _note = TextEditingController(text: widget.item.note);
  late DateTime _day = widget.item.day;
  late String? _category = widget.item.categoryId;

  static String _typed(BigInt minor) {
    final units = minor ~/ BigInt.from(100);
    final cents = (minor % BigInt.from(100)).toInt();
    return cents == 0 ? '$units' : '$units.${cents.toString().padLeft(2, '0')}';
  }

  BigInt? get _minor {
    final parsed = parseBatch(
      _amount.text.trim(),
      now: widget.now,
    ).understood.firstOrNull;
    return parsed?.amountMinor;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final ready =
        _minor != null &&
        widget.categories.any((c) => c.id == _category && c.kind == _kind);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .85,
        minChildSize: .5,
        maxChildSize: .95,
        builder: (context, scroll) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Gasto')),
                      ButtonSegment(value: 'income', label: Text('Ingreso')),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (v) => setState(() {
                      _kind = v.first;
                      if (!widget.categories.any(
                        (c) => c.id == _category && c.kind == _kind,
                      )) {
                        _category = null;
                      }
                    }),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _amount,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Importe',
                            prefixText: '${currencySymbol(widget.currency)} ',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _note,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(labelText: 'Nota'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (label, day) in [
                        ('Hoy', today),
                        ('Ayer', yesterday),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _day == day,
                          onSelected: (_) => setState(() => _day = day),
                        ),
                      ChoiceChip(
                        avatar: const Icon(LucideIcons.calendar, size: 16),
                        label: Text(
                          _day == today || _day == yesterday
                              ? 'Otro día'
                              : dayLabel(_day, now: widget.now),
                        ),
                        selected: _day != today && _day != yesterday,
                        onSelected: (_) async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _day,
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2100, 12, 31),
                          );
                          if (picked != null) setState(() => _day = picked);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  MovementCategoryPicker(
                    categories: [
                      for (final c in widget.categories)
                        if (c.kind == _kind) c,
                    ],
                    frequentIds: widget.frequent,
                    selected: _category,
                    onSelected: (id) {
                      Haptics.selection();
                      setState(() => _category = id);
                    },
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, const _EditResult.remove()),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      label: const Text('Quitar'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: ready
                            ? () => Navigator.pop(
                                context,
                                _EditResult(
                                  kind: _kind,
                                  amountMinor: _minor!,
                                  note: _note.text.trim(),
                                  day: _day,
                                  categoryId: _category,
                                ),
                              )
                            : null,
                        child: const Text('Listo'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
