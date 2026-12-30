import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/money_format.dart';
import '../../core/motion/haptics.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/staggered_entry.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/pisto_loader.dart';
import '../../core/widgets/screen_title.dart';
import '../accounts/account_mini_card.dart';
import '../categories/category.dart';
import '../merchants/note_dot.dart';
import '../movements/batch/batch_parser.dart';
import '../movements/batch/category_guess.dart';
import '../movements/movement_category_picker.dart';
import '../movements/movement_groups.dart';
import '../movements/movement_repository.dart';
import '../movements/movement_row.dart';
import '../workspaces/finance_repository.dart';
import 'inbox_repository.dart';
import 'notice_keys_screen.dart';
import '../../core/motion/sheets.dart';
import '../../core/widgets/pressable.dart';

/// Lo que la persona decidió de un aviso antes de confirmarlo. Empieza con lo
/// que Pisto sugiere: la cuenta aprendida de la tarjeta y la categoría de la
/// nota.
class PendingDraft {
  PendingDraft({
    required this.kind,
    required this.amountMinor,
    required this.occurred,
    required this.note,
    this.accountId,
    this.destinationId,
    this.categoryId,
    this.guessed = false,
  });
  String kind;
  BigInt amountMinor;
  DateTime occurred;
  String note;
  String? accountId, destinationId, categoryId;

  /// La categoría la puso Pisto (se marca «sugerida» hasta que la persona elija).
  bool guessed;

  bool get ready =>
      accountId != null &&
      (kind == 'transfer'
          ? destinationId != null && destinationId != accountId
          : categoryId != null);

  Map<String, Object?> toJson() => {
    'kind': kind,
    'accountId': accountId,
    if (kind == 'transfer') 'destinationAccountId': destinationId,
    if (kind != 'transfer') 'categoryId': categoryId,
    'amountMinor': amountMinor.toString(),
    'occurredAt': occurred.toUtc().toIso8601String(),
    'note': note,
  };
}

/// «Por confirmar»: los avisos de los bancos que llegaron por correo. Cada uno
/// se confirma (se vuelve un movimiento), se corrige o se descarta.
class PendingScreen extends StatefulWidget {
  const PendingScreen({
    super.key,
    required this.workspace,
    required this.finance,
    required this.inbox,
    this.movements,
    this.now,
    this.onChanged,
  });
  final Workspace workspace;
  final FinanceRepository finance;
  final InboxRepository inbox;

  /// Un aviso se confirmó, se descartó o se recuperó, o pudo pasar.
  final VoidCallback? onChanged;

  /// El historial con que se sugieren las categorías; sin él, por nombre.
  final MovementRepository? movements;
  final DateTime Function()? now;

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  List<PendingMovement>? _items;
  final _drafts = <String, PendingDraft>{};
  List<Account> _accounts = [];
  List<Category> _categories = [];
  Set<String> _frequent = {};
  CategoryGuess? _guess;
  String? _error;
  bool _hasKeys = true;

  /// Avisos que se están guardando o descartando ahora.
  final _busy = <String>{};
  bool _confirmingAll = false;

  DateTime get _now => widget.now?.call() ?? DateTime.now();
  String get _ws => widget.workspace.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    Future<List<Movement>> history() async {
      final movements = widget.movements;
      if (movements == null) return [];
      try {
        return (await movements.movements(_ws, {
          'limit': '100',
          'offset': '0',
        })).items;
      } catch (_) {
        return [];
      }
    }

    Future<bool> keys() async {
      try {
        return (await widget.inbox.keys(_ws)).isNotEmpty;
      } catch (_) {
        return true; // Sin saberlo no se insiste en conectar.
      }
    }

    final recent = history();
    final hasKeys = keys();
    try {
      final results = await Future.wait<Object>([
        widget.inbox.pending(_ws),
        widget.finance.accounts(_ws),
        widget.finance.categories(_ws),
      ]);
      final items = results[0] as List<PendingMovement>;
      final accounts = (results[1] as List<Account>)
          .where((a) => !a.archived)
          .toList();
      final categories = (results[2] as List<Category>)
          .where((c) => !c.archived)
          .toList();
      final movements = await recent;
      final connected = await hasKeys;
      if (!mounted) return;
      final guess = CategoryGuess(categories: categories, history: movements);
      setState(() {
        _accounts = accounts;
        _categories = categories;
        _guess = guess;
        _hasKeys = connected;
        _frequent = {
          for (final m in movements)
            if (m.data['category_id'] case final String id) id,
        };
        _items = items;
        for (final item in items) {
          _drafts.putIfAbsent(item.id, () => _draftFor(item, guess));
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error is ApiException
            ? error.message
            : 'No pudimos cargar los avisos. Revisa tu conexión.',
      );
    }
  }

  PendingDraft _draftFor(PendingMovement item, CategoryGuess guess) {
    final account = _accounts.any((a) => a.id == item.suggestedAccountId)
        ? item.suggestedAccountId
        : null;
    final category = item.kind == 'transfer'
        ? null
        : guess.guess(item.description, kind: item.kind);
    return PendingDraft(
      kind: item.kind,
      amountMinor: item.amountMinor,
      occurred: item.occurred,
      note: item.description,
      accountId: account,
      categoryId: category,
      guessed: category != null,
    );
  }

  List<Account> _accountsFor(PendingMovement item) =>
      _accounts.where((a) => a.currency == item.currency).toList();

  /// Listos para confirmar de una vez: con cuenta y categoría, y sin parecerse
  /// a algo ya anotado.
  List<PendingMovement> get _ready => [
    for (final item in _items ?? const <PendingMovement>[])
      if (_drafts[item.id]!.ready &&
          item.duplicate == null &&
          item.relatedId == null &&
          !_busy.contains(item.id))
        item,
  ];

  Future<bool> _confirm(PendingMovement item, {bool quiet = false}) async {
    final draft = _drafts[item.id]!;
    if (!draft.ready || _busy.contains(item.id)) return false;
    setState(() => _busy.add(item.id));
    try {
      await widget.inbox.confirm(_ws, item.id, draft.toJson());
      if (!mounted) return true;
      if (draft.categoryId case final category?) {
        _guess?.learn(draft.kind, draft.note, category);
      }
      setState(() {
        _items = [..._items!]..remove(item);
        _drafts.remove(item.id);
      });
      if (!quiet) Haptics.saved();
      return true;
    } catch (error) {
      if (mounted && !quiet) _toast(_failure(error, 'confirmar'));
      return false;
    } finally {
      widget.onChanged?.call();
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  Future<void> _confirmReady() async {
    final ready = _ready;
    if (ready.isEmpty || _confirmingAll) return;
    setState(() => _confirmingAll = true);
    var saved = 0;
    for (final item in ready) {
      if (!mounted) return;
      if (await _confirm(item, quiet: true)) {
        saved++;
      } else {
        break;
      }
    }
    if (!mounted) return;
    setState(() => _confirmingAll = false);
    Haptics.saved();
    _toast(
      saved == ready.length
          ? (saved == 1
                ? '1 movimiento guardado'
                : '$saved movimientos guardados')
          : 'Se guardaron $saved de ${ready.length}. Inténtalo de nuevo con los demás.',
    );
  }

  Future<void> _discard(PendingMovement item) async {
    if (_busy.contains(item.id)) return;
    setState(() => _busy.add(item.id));
    final index = _items!.indexOf(item);
    try {
      await widget.inbox.discard(_ws, item.id);
      if (!mounted) return;
      setState(() => _items = [..._items!]..remove(item));
      Haptics.selection();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Descartaste «${item.description}».'),
            action: SnackBarAction(
              label: 'Deshacer',
              onPressed: () => _restore(item, index),
            ),
          ),
        );
    } catch (error) {
      if (mounted) _toast(_failure(error, 'descartar'));
    } finally {
      widget.onChanged?.call();
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  Future<void> _restore(PendingMovement item, int index) async {
    try {
      await widget.inbox.restore(_ws, item.id);
      if (!mounted) return;
      setState(() {
        final items = [..._items!];
        items.insert(index.clamp(0, items.length), item);
        _items = items;
      });
    } catch (error) {
      if (mounted) _toast(_failure(error, 'recuperar'));
    } finally {
      widget.onChanged?.call();
    }
  }

  String _failure(Object error, String verb) => error is ApiException
      ? 'No pudimos $verb el aviso. ${error.message.replaceFirst(RegExp(r'\.*$'), '')}.'
      : 'No pudimos $verb el aviso. Revisa tu conexión.';

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _edit(PendingMovement item) async {
    final draft = _drafts[item.id]!;
    final result = await showPistoSheet<_EditAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PendingEditor(
        item: item,
        draft: draft,
        accounts: _accountsFor(item),
        categories: _categories,
        frequent: _frequent,
        now: _now,
      ),
    );
    if (!mounted || result == null) return;
    if (result.discard) {
      await _discard(item);
      return;
    }
    final edited = result.draft!;
    setState(() {
      _drafts[item.id] = edited;
      _share(item, edited, previous: draft);
    });
    if (result.confirm) await _confirm(item);
  }

  /// Lo que se eligió en un aviso sirve para los demás que lo esperan: la cuenta
  /// de la misma tarjeta y la categoría de la misma nota.
  void _share(
    PendingMovement item,
    PendingDraft edited, {
    required PendingDraft previous,
  }) {
    final changedCategory =
        edited.categoryId != null && edited.categoryId != previous.categoryId;
    if (changedCategory) {
      _guess?.learn(edited.kind, edited.note, edited.categoryId!);
    }
    for (final other in _items!) {
      if (other.id == item.id) continue;
      final draft = _drafts[other.id]!;
      if (edited.accountId != null &&
          draft.accountId == null &&
          item.instrument != null &&
          other.provider == item.provider &&
          other.instrument == item.instrument &&
          other.currency == item.currency) {
        draft.accountId = edited.accountId;
      }
      if (changedCategory &&
          draft.kind == edited.kind &&
          (draft.categoryId == null || draft.guessed) &&
          _sameNote(draft.note, edited.note)) {
        draft.categoryId = edited.categoryId;
        draft.guessed = true;
      }
    }
  }

  static bool _sameNote(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  Future<void> _openKeys() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            NoticeKeysScreen(workspace: widget.workspace, inbox: widget.inbox),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _items;
    final ready = _ready;
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                ScreenTitle(
                  'Por confirmar',
                  subtitle: 'Lo que avisaron tus bancos por correo',
                  trailing: IconButton.filledTonal(
                    tooltip: 'Avisos del banco',
                    onPressed: _openKeys,
                    icon: const Icon(LucideIcons.mailCheck),
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  ErrorPanel(message: _error!, retry: _load)
                else if (items == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 80),
                    child: Center(child: PistoLoader(label: 'Cargando')),
                  )
                else if (items.isEmpty)
                  EmptyState(
                    title: _hasKeys
                        ? 'Nada por confirmar'
                        : 'Conecta los avisos de tu banco',
                    message: _hasKeys
                        ? 'Cuando llegue un aviso de tu banco aparecerá aquí para que lo confirmes.'
                        : 'Tus compras y transferencias llegarán aquí solas, listas para confirmar con un toque.',
                    actionLabel: _hasKeys ? null : 'Conectar avisos',
                    onAction: _hasKeys ? null : _openKeys,
                  )
                else
                  ..._list(theme, items),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: motionDuration(context, PistoMotion.standard),
          curve: Curves.easeOutCubic,
          child: ready.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _confirmingAll ? null : _confirmReady,
                      icon: _confirmingAll
                          ? const PistoLoader(size: 16, label: 'Guardando')
                          : const Icon(LucideIcons.checkCheck),
                      label: Text(
                        ready.length == 1
                            ? 'Confirmar 1 listo'
                            : 'Confirmar ${ready.length} listos',
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  List<Widget> _list(ThemeData theme, List<PendingMovement> items) {
    final scheme = theme.colorScheme;
    final days = <DateTime, List<PendingMovement>>{};
    for (final item in items) {
      final d = _drafts[item.id]!.occurred;
      days.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(item);
    }
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    final waiting = items.where((i) => !_drafts[i.id]!.ready).length;
    var index = 0;
    return [
      AnimatedSwitcher(
        duration: motionDuration(context, PistoMotion.fast),
        child: Text(
          key: ValueKey(waiting),
          waiting == 0
              ? 'Toca uno para corregirlo.'
              : 'A $waiting les falta la cuenta o la categoría. Tócalos para elegirla.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: waiting == 0
                ? scheme.onSurfaceVariant
                : PistoColors.of(context).actionText,
            fontWeight: waiting == 0 ? null : FontWeight.w700,
          ),
        ),
      ),
      for (final day in keys) ...[
        DayCard(
          top: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            child: Text(
              dayLabel(day, now: _now),
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        for (final (i, item) in days[day]!.indexed)
          DayCard(
            divider: i > 0,
            bottom: i == days[day]!.length - 1,
            child: StaggeredEntry(
              index: index++,
              child: Dismissible(
                key: ValueKey('pending-${item.id}'),
                direction: _busy.contains(item.id)
                    ? DismissDirection.none
                    : DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: scheme.errorContainer,
                  child: Icon(
                    LucideIcons.trash2,
                    color: scheme.onErrorContainer,
                  ),
                ),
                confirmDismiss: (_) async {
                  await _discard(item);
                  return false; // La lista ya se actualizó (o falló y queda).
                },
                child: PendingRow(
                  item: item,
                  draft: _drafts[item.id]!,
                  account: _accounts
                      .where((a) => a.id == _drafts[item.id]!.accountId)
                      .firstOrNull,
                  category: _categories
                      .where((c) => c.id == _drafts[item.id]!.categoryId)
                      .firstOrNull,
                  busy: _busy.contains(item.id),
                  onTap: _busy.contains(item.id) ? null : () => _edit(item),
                ),
              ),
            ),
          ),
      ],
      const SizedBox(height: 12),
      Text(
        'Desliza a la izquierda para descartar un aviso.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    ];
  }
}

/// Una fila de «Por confirmar»: qué pasó, de dónde vino y lo que falta.
class PendingRow extends StatelessWidget {
  const PendingRow({
    super.key,
    required this.item,
    required this.draft,
    required this.account,
    required this.category,
    required this.busy,
    required this.onTap,
  });
  final PendingMovement item;
  final PendingDraft draft;
  final Account? account;
  final Category? category;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = PistoColors.of(context);
    final privacy = PrivacyScope.of(context);
    final transfer = draft.kind == 'transfer';
    final income = draft.kind == 'income';
    final amount = privacy.amount(
      transfer || income ? draft.amountMinor : -draft.amountMinor,
      item.currency,
      signed: !transfer,
    );
    final missing = account == null
        ? 'Elige la cuenta'
        : transfer
        ? (draft.destinationId == null ? 'Elige a qué cuenta va' : null)
        : (category == null ? 'Elige la categoría' : null);
    final detail = [
      item.source,
      if (missing == null && !transfer)
        '${category!.name}${draft.guessed ? ' · sugerida' : ''}',
      if (missing == null && transfer) 'Transferencia',
    ].join(' · ');
    final warning = item.duplicate != null
        ? '¿Ya lo anotaste? Se parece a ${_similar(item.duplicate!)}'
        : item.relatedId != null
        ? 'Otro aviso tiene el mismo importe. Puede ser el mismo pago'
        : null;
    return Semantics(
      button: onTap != null,
      label:
          '${draft.note}, $amount, $detail${missing == null ? '' : ', $missing'}'
          '${warning == null ? '' : ', $warning'}',
      excludeSemantics: true,
      child: Sinks(
        scale: .97,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: motionDuration(context, PistoMotion.standard),
                  child: busy
                      ? SizedBox(
                          key: const ValueKey('busy'),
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
                      : missing != null || transfer
                      ? Container(
                          key: ValueKey(missing ?? 'transfer'),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: missing == null
                                ? scheme.surfaceContainerHighest
                                : null,
                            border: missing == null
                                ? null
                                : Border.all(
                                    color: colors.actionText,
                                    width: 2,
                                  ),
                          ),
                          child: Icon(
                            transfer
                                ? LucideIcons.arrowLeftRight
                                : account == null
                                ? LucideIcons.wallet
                                : LucideIcons.shapes,
                            size: 18,
                            color: missing == null
                                ? scheme.onSurface
                                : colors.actionText,
                          ),
                        )
                      : NoteDot(
                          key: ValueKey(category!.id),
                          note: draft.note,
                          category: movementCategoryPresentation(category!),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        draft.note.isEmpty ? item.providerName : draft.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        missing == null ? detail : '${item.source} · $missing',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: missing == null
                              ? scheme.onSurfaceVariant
                              : colors.actionText,
                          fontWeight: missing == null ? null : FontWeight.w700,
                        ),
                      ),
                      if (warning != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.copy,
                                size: 13,
                                color: colors.actionText,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  warning,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.actionText,
                                  ),
                                ),
                              ),
                            ],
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

/// «“Café” del sáb 12 dic», el movimiento ya anotado que se parece al aviso.
String _similar(Map<String, dynamic> duplicate) {
  final note = (duplicate['note'] as String? ?? '').trim();
  final when = DateTime.tryParse(duplicate['occurred_at'] as String? ?? '');
  final day = when == null ? '' : ' del ${formatWeekday(when.toLocal())}';
  return note.isEmpty ? 'un movimiento$day' : '«$note»$day';
}

class _EditAction {
  const _EditAction.save(this.draft, {this.confirm = false}) : discard = false;
  const _EditAction.discard() : draft = null, confirm = false, discard = true;
  final PendingDraft? draft;
  final bool confirm, discard;
}

/// Revisar un aviso: tipo, cuenta, categoría, nota, importe y fecha.
class _PendingEditor extends StatefulWidget {
  const _PendingEditor({
    required this.item,
    required this.draft,
    required this.accounts,
    required this.categories,
    required this.frequent,
    required this.now,
  });
  final PendingMovement item;
  final PendingDraft draft;
  final List<Account> accounts;
  final List<Category> categories;
  final Set<String> frequent;
  final DateTime now;

  @override
  State<_PendingEditor> createState() => _PendingEditorState();
}

class _PendingEditorState extends State<_PendingEditor> {
  late String _kind = widget.draft.kind;
  late String? _account = widget.draft.accountId;
  late String? _destination = widget.draft.destinationId;
  late String? _category = widget.draft.categoryId;
  late bool _guessed = widget.draft.guessed;
  late DateTime _occurred = widget.draft.occurred;
  late final _amount = TextEditingController(
    text: _typed(widget.draft.amountMinor),
  );
  late final _note = TextEditingController(text: widget.draft.note);

  static String _typed(BigInt minor) {
    final units = minor ~/ BigInt.from(100);
    final cents = (minor % BigInt.from(100)).toInt();
    return cents == 0 ? '$units' : '$units.${cents.toString().padLeft(2, '0')}';
  }

  BigInt? get _minor => parseBatch(
    _amount.text.trim(),
    now: widget.now,
  ).understood.firstOrNull?.amountMinor;

  PendingDraft? get _result {
    final minor = _minor;
    if (minor == null) return null;
    return PendingDraft(
      kind: _kind,
      amountMinor: minor,
      occurred: _occurred,
      note: _note.text.trim(),
      accountId: _account,
      destinationId: _kind == 'transfer' ? _destination : null,
      categoryId: _kind == 'transfer' ? null : _category,
      guessed: _kind != 'transfer' && _guessed,
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _occurred,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null) return;
    setState(
      () => _occurred = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurred.hour,
        _occurred.minute,
        _occurred.second,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = _result;
    final ready = result?.ready ?? false;
    final duplicate = widget.item.duplicate;
    final label = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .9,
        minChildSize: .5,
        maxChildSize: .95,
        builder: (context, scroll) => Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  Text(
                    'Aviso de ${widget.item.source}',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    '${dayLabel(DateTime(_occurred.year, _occurred.month, _occurred.day), now: widget.now)} · ${formatTime(_occurred)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (duplicate != null) ...[
                    const SizedBox(height: 12),
                    Material(
                      color: PistoColors.of(context).actionText
                          .withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          '¿Ya lo anotaste? Se parece a ${_similar(duplicate)}. Si es el mismo, descártalo.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Gasto')),
                      ButtonSegment(value: 'income', label: Text('Ingreso')),
                      ButtonSegment(
                        value: 'transfer',
                        label: Text('Transferencia'),
                      ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (v) => setState(() {
                      _kind = v.first;
                      if (!widget.categories.any(
                        (c) => c.id == _category && c.kind == _kind,
                      )) {
                        _category = null;
                        _guessed = false;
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
                            prefixText:
                                '${currencySymbol(widget.item.currency)} ',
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
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _pickDay,
                      icon: const Icon(LucideIcons.calendar, size: 16),
                      label: const Text('Cambiar el día'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _kind == 'income'
                        ? '¿A qué cuenta entró?'
                        : '¿De qué cuenta salió?',
                    style: label,
                  ),
                  const SizedBox(height: 8),
                  if (widget.accounts.isEmpty)
                    Text(
                      'No tienes cuentas en ${widget.item.currency}. Crea una en Cuentas.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else
                    AccountMiniCardRow(
                      accounts: widget.accounts,
                      selected: _account,
                      onSelected: (id) => setState(() => _account = id),
                    ),
                  if (widget.item.instrument != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Pisto recordará esta cuenta para ${widget.item.source}.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (_kind == 'transfer') ...[
                    Text('¿A qué cuenta fue?', style: label),
                    const SizedBox(height: 8),
                    AccountMiniCardRow(
                      accounts: [
                        for (final a in widget.accounts)
                          if (a.id != _account) a,
                      ],
                      selected: _destination,
                      onSelected: (id) => setState(() => _destination = id),
                    ),
                  ] else
                    MovementCategoryPicker(
                      categories: [
                        for (final c in widget.categories)
                          if (c.kind == _kind) c,
                      ],
                      frequentIds: widget.frequent,
                      selected: _category,
                      onSelected: (id) {
                        Haptics.selection();
                        setState(() {
                          _category = id;
                          _guessed = false;
                        });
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
                          Navigator.pop(context, const _EditAction.discard()),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      label: const Text('Descartar'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: ready
                            ? () => Navigator.pop(
                                context,
                                _EditAction.save(result!, confirm: true),
                              )
                            : result == null
                            ? null
                            : () => Navigator.pop(
                                context,
                                _EditAction.save(result),
                              ),
                        child: Text(ready ? 'Confirmar' : 'Guardar cambios'),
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

/// Aviso en Inicio cuando hay movimientos por confirmar. No ocupa lugar si no
/// hay ninguno o si no se pudo saber.
class PendingBanner extends StatefulWidget {
  const PendingBanner({
    super.key,
    required this.load,
    required this.onTap,
    this.refresh,
  });
  final Future<List<PendingMovement>> Function() load;
  final VoidCallback onTap;
  final Listenable? refresh;

  @override
  State<PendingBanner> createState() => _PendingBannerState();
}

class _PendingBannerState extends State<PendingBanner> {
  int _count = 0;
  BigInt _total = BigInt.zero;
  String? _currency;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_fetch);
    _fetch();
  }

  @override
  void didUpdateWidget(PendingBanner old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) {
      old.refresh?.removeListener(_fetch);
      widget.refresh?.addListener(_fetch);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_fetch);
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final items = await widget.load();
      if (!mounted) return;
      final expenses = items.where((i) => i.kind == 'expense').toList();
      setState(() {
        _count = items.length;
        _currency = expenses.firstOrNull?.currency;
        _total = expenses
            .where((i) => i.currency == _currency)
            .fold(BigInt.zero, (sum, i) => sum + i.amountMinor);
      });
    } catch (_) {
      // Sin respuesta no se avisa nada; la bandeja sigue en Más.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final scheme = theme.colorScheme;
    return AnimatedSize(
      duration: motionDuration(context, PistoMotion.standard),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _count == 0
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Sinks(
                scale: .97,
                child: Material(
                  // Opaco: la escena de la temporada asoma por detrás.
                  color: Color.alphaBlend(
                    scheme.secondaryContainer.withValues(alpha: .6),
                    theme.scaffoldBackgroundColor,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: widget.onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.mailCheck,
                            color: scheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _count == 1
                                      ? '1 movimiento por confirmar'
                                      : '$_count movimientos por confirmar',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _currency == null
                                      ? 'Llegaron de tus avisos del banco'
                                      : '${privacy.summary(_total, _currency!)} en gastos, de tus avisos del banco',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronRight,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
