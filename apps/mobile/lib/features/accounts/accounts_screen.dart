import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/catalog_controller.dart';
import '../../core/money_format.dart';
import '../../core/motion/motion.dart';
import '../../core/motion/skeleton.dart';
import '../../core/privacy.dart';
import '../../core/theme/semantic_colors.dart';
import '../../core/usage_store.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_panel.dart';
import '../../core/widgets/hint_banner.dart';
import '../../core/widgets/money_text.dart';
import '../../core/widgets/pisto_refresh.dart';
import '../../core/widgets/row_card.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/title_bar.dart';
import '../workspaces/finance_repository.dart';
import 'account_classifier.dart';
import 'account_detail_screen.dart';
import 'account_form.dart';
import 'account_front_card.dart';
import 'account_mini_card.dart';
import 'account_style.dart';
import '../../core/widgets/pressable.dart';
import '../../core/motion/staggered_entry.dart';

/// Todas las cuentas del espacio a la vez: el total que suman, las que van aparte
/// y, al final, las archivadas. Las tarjetas grandes son de la Billetera; aquí
/// cada cuenta es una fila, y tocarla la abre ([AccountDetailScreen]).
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({
    super.key,
    required this.repository,
    required this.workspace,
    this.usage,
    this.onChanged,
    this.detail,
  });
  final FinanceRepository repository;
  final Workspace workspace;
  final UsageStore? usage;

  /// Algo cambió aquí, o pudo cambiar.
  final VoidCallback? onChanged;

  /// La pantalla de una cuenta; debe llamar a `refresh` si algo cambia en ella,
  /// para que la lista que queda detrás se ponga al día. Sin él se abre una sin
  /// movimientos.
  final Widget Function(Account account, VoidCallback refresh)? detail;
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  /// La primera vez que hay datos, las partes de la lista llegan una tras otra.
  final _arrival = FirstArrival();

  late final CatalogController<Account> _catalog;
  bool _editing = false;

  /// Las archivadas a la vista; null hasta que se toque su línea: entonces solo se
  /// ven si no hay ninguna abierta.
  bool? _archived;

  /// Las que se dejaron como «Otra» a propósito: no se pide clasificarlas.
  Set<String> _others = const {};
  bool get _busy => _catalog.loading || _editing;

  @override
  void initState() {
    super.initState();
    _catalog = CatalogController(
      () => widget.repository.accounts(widget.workspace.id),
    );
    _catalog.load();
    _readOthers();
  }

  @override
  void dispose() {
    _catalog.dispose();
    super.dispose();
  }

  Future<void> _readOthers() async {
    final others = await widget.usage?.otherAccounts(widget.workspace.id);
    if (mounted && others != null) setState(() => _others = others);
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// Vuelve a pedir la lista; si falla se queda la que había, y se dice.
  Future<void> _reload() async {
    await _catalog.load();
    if (mounted && _catalog.failure != null) _toast(_catalog.failure!);
  }

  /// Algo cambió o pudo cambiar: se avisa a quien abrió la pantalla y se pone al
  /// día la lista.
  Future<void> _changed() async {
    widget.onChanged?.call();
    if (mounted) await _reload();
  }

  Future<void> _create() async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    final saved = await showAccountEditor(
      context,
      workspace: widget.workspace,
      repository: widget.repository,
      usage: widget.usage,
    );
    if (!mounted) return;
    setState(() => _editing = false);
    // Cerrarla sin guardar no cambia nada; si no se sabe, se mira.
    if (saved == false) return;
    await _readOthers();
    await _changed();
    if (mounted && saved == true && _catalog.failure == null) {
      _toast('Cuenta guardada.');
    }
  }

  Future<void> _open(Account account) async {
    // Ponerla al día en silencio: la pantalla de la cuenta está encima.
    void refresh() => _catalog.load();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PistoPage(
          child:
              widget.detail?.call(account, refresh) ??
              AccountDetailScreen(
                workspace: widget.workspace,
                finance: widget.repository,
                account: account,
                usage: widget.usage,
                onChanged: () {
                  widget.onChanged?.call();
                  refresh();
                },
              ),
        ),
      ),
    );
    if (!mounted) return;
    await _readOthers();
    if (mounted && _catalog.failure != null) await _reload();
  }

  Future<void> _classify() async {
    if (_busy || !widget.workspace.canWrite) return;
    setState(() => _editing = true);
    var attempted = false;
    final applied = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => AccountClassifierScreen(
          workspace: widget.workspace,
          repository: widget.repository,
          usage: widget.usage,
          onAttempt: () => attempted = true,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _editing = false);
    await _readOthers();
    // Mirar y salir no cambia nada.
    if (attempted) await _changed();
    if (mounted && applied != null && applied > 0) {
      _toast(
        applied == 1
            ? 'Se actualizó 1 cuenta.'
            : 'Se actualizaron $applied cuentas.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _catalog,
    builder: (context, _) {
      final canWrite = widget.workspace.canWrite;
      final all = _catalog.items;
      final ready = !_catalog.loading && _catalog.error == null;
      return PistoRefresh(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          children: _arrival.wrap(ready, [
            ScreenTitle(
              'Cuentas',
              subtitle:
                  '${widget.workspace.name}${canWrite ? '' : ' · Solo lectura'}',
              trailing: canWrite
                  ? IconButton.filled(
                      tooltip: 'Nueva cuenta',
                      onPressed: _busy || !ready ? null : _create,
                      icon: const Icon(LucideIcons.plus),
                    )
                  : null,
            ),
            if (_catalog.loading)
              const _AccountsSkeleton()
            else if (_catalog.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ErrorPanel(message: _catalog.error!, retry: _reload),
              )
            else if (all.isEmpty)
              EmptyState(
                mascot: MascotPose.card,
                title: 'Crea tu primera cuenta',
                message: 'Una cuenta es donde está tu dinero: efectivo, una cuenta de banco o una tarjeta. Con ella ya puedes registrar movimientos.',
                actionLabel: canWrite ? 'Crear mi primera cuenta' : null,
                onAction: canWrite ? _create : null,
              )
            else
              ..._accounts(all),
          ]),
        ),
      );
    },
  );

  List<Widget> _accounts(List<Account> all) {
    final open = all.where((a) => !a.archived).toList();
    final archived = all.where((a) => a.archived).toList();
    final counted = open.where((a) => a.included).toList();
    final apart = open.where((a) => !a.included).toList();
    final unclassified = open
        .where((a) => a.kind == 'other' && !_others.contains(a.id))
        .length;
    final showArchived = _archived ?? open.isEmpty;
    Widget row(Account account) =>
        _AccountRow(account: account, onTap: () => _open(account));
    return [
      _Total(accounts: all, currency: widget.workspace.currency),
      if (widget.workspace.canWrite && unclassified > 0) ...[
        const SizedBox(height: 16),
        HintBanner(
          icon: LucideIcons.shapes,
          title: unclassified == 1
              ? '1 cuenta sin tipo'
              : '$unclassified cuentas sin tipo',
          message: 'Di si es efectivo, banco, cooperativa o tarjeta.',
          onTap: _busy ? null : _classify,
        ),
      ],
      if (open.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 20),
          child: Text('No tienes cuentas abiertas: todas están archivadas.'),
        ),
      if (counted.isNotEmpty) ...[
        const _GroupTitle('Suman a tu total'),
        for (final account in counted) row(account),
      ],
      if (apart.isNotEmpty) ...[
        const _GroupTitle('Aparte de tu total'),
        for (final account in apart) row(account),
      ],
      if (archived.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Divider(height: 1),
        _ArchivedLine(
          accounts: archived,
          open: showArchived,
          onTap: () => setState(() => _archived = !showArchived),
        ),
        AnimatedSize(
          duration: motionDuration(context, PistoMotion.standard),
          curve: PistoMotion.curve,
          alignment: Alignment.topCenter,
          child: showArchived
              ? Column(children: [for (final account in archived) row(account)])
              : const SizedBox(width: double.infinity),
        ),
      ],
    ];
  }
}

/// Cuánto suman las cuentas (también las archivadas que siguen sumando, como en la
/// Billetera), y de ahí cuánto se tiene y cuánto se debe. Las demás monedas van
/// debajo: no se suman lempiras con dólares.
class _Total extends StatelessWidget {
  const _Total({required this.accounts, required this.currency});
  final List<Account> accounts;

  /// La moneda del espacio: es la que va en grande, si hay cuentas en ella.
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = accountTotals(accounts);
    if (totals.isEmpty) return const SizedBox.shrink();
    final codes = totals.keys.toList()..sort();
    final main = totals.containsKey(currency) ? currency : codes.first;
    final soft = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: soft,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final hidden = PrivacyScope.of(context).hideTotals;
    BigInt sum(bool Function(BigInt) which) => accounts
        .where((a) => a.included && a.currency == main && which(a.balance))
        .fold(BigInt.zero, (sum, a) => sum + a.balance);
    final have = sum((balance) => balance > BigInt.zero);
    final owe = sum((balance) => balance.isNegative);
    final others = [
      for (final code in codes)
        if (code != main && totals[code] != BigInt.zero)
          formatAmount(totals[code]!, code),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text('Tu total', style: style)),
          const SizedBox(height: 2),
          MoneyText(
            totals[main]!,
            main,
            size: 34,
            weight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
            softColor: soft,
            negativeColor: PistoColors.of(context).negative,
            hidden: hidden,
            semanticsPrefix: 'Tu total',
            spacedSymbol: true,
          ),
          // Ocultos, tampoco se dice que hay una deuda ni otras monedas.
          if (!hidden && owe.isNegative) ...[
            const SizedBox(height: 2),
            // Cada cifra entera en su renglón si no caben las dos.
            Wrap(
              children: [
                Text('Tienes ${formatAmount(have, main)} · ', style: style),
                Text('Debes ${formatAmount(-owe, main)}', style: style),
              ],
            ),
          ],
          if (!hidden && others.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('Además, ${others.join(' y ')}', style: style),
          ],
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
  );
}

/// Una cuenta: su tarjeta en miniatura, su nombre y su saldo. Con letra grande el
/// saldo baja bajo el nombre, para que ninguno de los dos se corte.
class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.onTap});
  final Account account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final privacy = PrivacyScope.of(context);
    final large = largeText(context);
    final kind = accountKindStyle(account.kind).short;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // Con los saldos ocultos tampoco se delata que hay una deuda.
    final debt =
        account.kind == 'credit' &&
        account.balance.isNegative &&
        !privacy.hideTotals;
    final amount = accountBalance(account, hidden: privacy.hideTotals).amount;
    final balance = Column(
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        if (debt) Text('Debes', style: muted),
        Text(
          privacy.total(amount, account.currency),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: amount.isNegative && !privacy.hideTotals
                ? PistoColors.of(context).negative
                : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Sinks(
          scale: .97,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Opacity(
                      opacity: account.archived ? .5 : 1,
                      child: AccountThumb(account),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            account.name,
                            maxLines: large ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          // «Efectivo» en una cuenta «Efectivo» no añade nada.
                          if (kind.toLowerCase() !=
                              account.name.trim().toLowerCase())
                            Text(kind, style: muted),
                          if (large) balance,
                        ],
                      ),
                    ),
                    if (!large) ...[const SizedBox(width: 12), balance],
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

/// Las archivadas, en una sola línea que las abre; dice cuánto suman todavía al
/// total, para que cuadre con las de arriba.
class _ArchivedLine extends StatelessWidget {
  const _ArchivedLine({
    required this.accounts,
    required this.open,
    required this.onTap,
  });
  final List<Account> accounts;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final privacy = PrivacyScope.of(context);
    final adding = accountTotals(accounts)
      ..removeWhere((_, sum) => sum == BigInt.zero);
    final count = accounts.length;
    final name = count == 1 ? '1 archivada' : '$count archivadas';
    final sum = [
      for (final MapEntry(:key, :value) in adding.entries)
        privacy.total(value, key),
    ].join(' y ');
    return Semantics(
      button: true,
      expanded: open,
      child: Sinks(
        scale: .97,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Icon(LucideIcons.archive, size: 17, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    adding.isEmpty
                        ? name
                        : '$name, aún ${count == 1 ? 'suma' : 'suman'} $sum',
                    style: theme.textTheme.bodyMedium?.copyWith(color: color),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: motionDuration(context, PistoMotion.standard),
                  child: Icon(LucideIcons.chevronDown, size: 18, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La forma de la lista mientras llega: el total y unas filas.
class _AccountsSkeleton extends StatelessWidget {
  const _AccountsSkeleton();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando cuentas',
    liveRegion: true,
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          const Skeleton(width: 60, height: 12),
          const SizedBox(height: 10),
          const Skeleton(width: 210, height: 34),
          const SizedBox(height: 32),
          for (var i = 0; i < 5; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 26),
              child: Row(
                children: [
                  Skeleton(width: 46, height: 31, radius: 8),
                  SizedBox(width: 14),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Skeleton(width: 130, height: 14),
                    ),
                  ),
                  Skeleton(width: 80, height: 14),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
