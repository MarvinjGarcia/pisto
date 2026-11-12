import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/motion/staggered_entry.dart';
import '../workspaces/finance_repository.dart';
import 'account_wallet.dart';
import 'account_style.dart';

// A null result dismisses the sheet; a selection with a null id means all accounts.
class _Selection {
  const _Selection(this.id);
  final String? id;
}

class AccountWalletSelector extends StatefulWidget {
  const AccountWalletSelector({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    this.hint = false,
    this.onHintPlayed,
  });

  final List<Account> accounts;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool enabled;

  /// Muestra, una sola vez, cómo se cambia de cuenta: la tarjeta se empuja a la
  /// izquierda, deja ver la siguiente y vuelve. Se detiene en cuanto la persona
  /// toca o desliza, y no se muestra con «Quitar animaciones».
  final bool hint;

  /// Se avisa cuando la pista empieza a verse, para que quien la ofrece lleve la
  /// cuenta y no insista siempre.
  final VoidCallback? onHintPlayed;

  @override
  State<AccountWalletSelector> createState() => _AccountWalletSelectorState();
}

class _AccountWalletSelectorState extends State<AccountWalletSelector>
    with SingleTickerProviderStateMixin {
  bool _open = false;
  double _drag = 0;
  int _direction = 1;

  /// El empujón de la pista: 0 = reposo, -1 = tarjeta toda a la izquierda.
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  Timer? _hintTimer;
  bool _hinted = false, _reduce = false;

  /// Cuánto se corre la tarjeta (px) y se inclina (rad) con el empujón a tope.
  static const _nudgeShift = 34.0, _nudgeTilt = .04;

  @override
  void initState() {
    super.initState();
    if (widget.hint) _scheduleHint();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = reduceMotion(context);
  }

  @override
  void didUpdateWidget(covariant AccountWalletSelector old) {
    super.didUpdateWidget(old);
    if (widget.hint && !old.hint) _scheduleHint();
    // Si ya cambió de cuenta (o no puede), no hace falta enseñarle nada.
    if (widget.selected != old.selected || !widget.enabled) _stopHint();
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _nudge.dispose();
    super.dispose();
  }

  // Una pausa para que primero se asiente la pantalla y luego se vea el gesto.
  void _scheduleHint() {
    if (_hinted) return;
    _hintTimer?.cancel();
    _hintTimer = Timer(const Duration(milliseconds: 900), _playHint);
  }

  Future<void> _playHint() async {
    if (!mounted ||
        _hinted ||
        _reduce ||
        _open ||
        _drag != 0 ||
        !widget.enabled ||
        widget.accounts.isEmpty) {
      return;
    }
    _hinted = true;
    widget.onHintPlayed?.call();
    try {
      // Empuja, se detiene un instante y vuelve con un pequeño rebote.
      await _nudge
          .animateTo(
            -1,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
      await _nudge
          .animateTo(-.9, duration: const Duration(milliseconds: 180))
          .orCancel;
      await _nudge
          .animateTo(
            0,
            duration: const Duration(milliseconds: 620),
            curve: Curves.easeOutBack,
          )
          .orCancel;
    } on TickerCanceled {
      // La persona tomó el control o la pantalla se fue: no hay nada que acabar.
    }
  }

  /// Corta la pista (si está en marcha, la tarjeta vuelve a su sitio) y evita
  /// que se repita en esta pantalla.
  void _stopHint() {
    _hintTimer?.cancel();
    _hinted = true;
    if (_nudge.value != 0) {
      _nudge.animateTo(
        0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      );
    }
  }

  int get _index => widget.selected == null
      ? 0
      : math.max(
          0,
          widget.accounts.indexWhere((a) => a.id == widget.selected) + 1,
        );

  void _finishDrag(DragEndDetails details) {
    final distance = _drag;
    final velocity = details.primaryVelocity ?? 0;
    setState(() => _drag = 0);
    if (!widget.enabled || _open || widget.accounts.isEmpty) return;
    if (distance.abs() < 48 && velocity.abs() < 450) return;
    _direction = (velocity.abs() >= 450 ? velocity : distance) < 0 ? 1 : -1;
    final next = (_index + _direction) % (widget.accounts.length + 1);
    widget.onSelected(next == 0 ? null : widget.accounts[next - 1].id);
  }

  Future<void> _choose() async {
    if (_open || !widget.enabled) return;
    _stopHint();
    _open = true;
    try {
      final result = await showModalBottomSheet<_Selection>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 640),
        sheetAnimationStyle: AnimationStyle(
          duration: motionDuration(context, const Duration(milliseconds: 360)),
          reverseDuration: motionDuration(
            context,
            const Duration(milliseconds: 260),
          ),
        ),
        builder: (_) =>
            _WalletSheet(accounts: widget.accounts, selected: widget.selected),
      );
      if (mounted &&
          widget.enabled &&
          result != null &&
          result.id != widget.selected) {
        widget.onSelected(result.id);
      }
    } finally {
      _open = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.accounts
        .where((a) => a.id == widget.selected)
        .firstOrNull;
    final height =
        142.0 +
        math.max(0, MediaQuery.textScalerOf(context).scale(16) - 16) * 8;
    final depth = math.min(2, widget.accounts.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const ValueKey('movement-wallet-stack'),
          onHorizontalDragStart: widget.enabled ? (_) => _stopHint() : null,
          onHorizontalDragUpdate: widget.enabled
              ? (details) => setState(() => _drag += details.delta.dx)
              : null,
          onHorizontalDragEnd: widget.enabled ? _finishDrag : null,
          onHorizontalDragCancel: () => setState(() => _drag = 0),
          child: SizedBox(
            height: height + depth * 10,
            child: Stack(
              children: [
                for (var layer = depth; layer > 0; layer--)
                  Positioned(
                    top: (depth - layer) * 10,
                    left: layer * 9,
                    right: layer * 9,
                    height: height,
                    // Mientras la de delante se empuja, la que sigue asoma y sube
                    // un poco: «ésta es la siguiente».
                    child: AnimatedBuilder(
                      animation: _nudge,
                      builder: (context, child) => Transform.translate(
                        offset:
                            Offset(-_nudge.value * 8, _nudge.value * 4) /
                            layer.toDouble(),
                        child: child,
                      ),
                      child: _WalletBack(
                        account: switch ((_index + layer) %
                            (widget.accounts.length + 1)) {
                          0 => null,
                          final index => widget.accounts[index - 1],
                        },
                      ),
                    ),
                  ),
                Positioned(
                  top: depth * 10,
                  left: 0,
                  right: 0,
                  height: height,
                  child: AnimatedBuilder(
                    animation: _nudge,
                    builder: (context, child) => Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.rotationZ(_nudge.value * _nudgeTilt)
                        ..setTranslationRaw(_nudge.value * _nudgeShift, 0, 0),
                      child: child,
                    ),
                    child: AnimatedContainer(
                      duration: motionDuration(
                        context,
                        Duration(milliseconds: _drag == 0 ? 260 : 40),
                      ),
                      curve: Curves.easeOutCubic,
                      transformAlignment: Alignment.center,
                      transform: reduceMotion(context)
                          ? Matrix4.identity()
                          : (Matrix4.rotationZ((_drag * .0004).clamp(-.05, .05))
                              ..setTranslationRaw(
                                (_drag * .2).clamp(-36, 36),
                                0,
                                0,
                              )),
                      child: AnimatedSwitcher(
                        duration: motionDuration(
                          context,
                          const Duration(milliseconds: 280),
                        ),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position:
                                Tween<Offset>(
                                  begin: Offset(
                                    reduceMotion(context)
                                        ? 0
                                        : _direction * .10,
                                    0,
                                  ),
                                  end: Offset.zero,
                                ).animate(
                                  CurvedAnimation(
                                    parent: animation,
                                    curve: Curves.easeOutCubic,
                                  ),
                                ),
                            child: child,
                          ),
                        ),
                        child: AccountWalletCard(
                          key: ValueKey(widget.selected),
                          account: account,
                          accountCount: widget.accounts.length,
                          compact: true,
                          onTap: widget.enabled ? _choose : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          children: [
            if (widget.accounts.isNotEmpty &&
                MediaQuery.textScalerOf(context).scale(16) <= 21)
              Expanded(
                child: Text(
                  '${_index + 1} de ${widget.accounts.length + 1} · Desliza',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: widget.enabled ? _choose : null,
                  icon: const Icon(Icons.unfold_more_rounded, size: 18),
                  label: const Text('Cambiar cuenta'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// The exposed edges echo the next accounts without duplicating their content
// or exposing balances to semantics while another card is active.
class _WalletBack extends StatelessWidget {
  const _WalletBack({required this.account});
  final Account? account;

  @override
  Widget build(BuildContext context) {
    final color = account == null
        ? Theme.of(context).colorScheme.inverseSurface
        : accountDisplayColor(account!.kind, account!.color);
    return AnimatedContainer(
      duration: motionDuration(context, const Duration(milliseconds: 280)),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .3),
        ),
        gradient: account?.cardDesign == 'gradient'
            ? LinearGradient(
                colors: [color, Color.lerp(color, Colors.black, .26)!],
              )
            : null,
      ),
    );
  }
}

class _WalletSheet extends StatefulWidget {
  const _WalletSheet({required this.accounts, required this.selected});
  final List<Account> accounts;
  final String? selected;

  @override
  State<_WalletSheet> createState() => _WalletSheetState();
}

class _WalletSheetState extends State<_WalletSheet> {
  String _query = '';
  _Selection? _choice;

  void _select(String? id) {
    if (_choice != null) return;
    final result = _Selection(id);
    setState(() => _choice = result);
    // Start the request as the sheet closes, without delaying it for animation.
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final choices = <Account?>[
      if (query.isEmpty || 'todas las cuentas'.contains(query)) null,
      ...widget.accounts.where((a) => a.name.toLowerCase().contains(query)),
    ];
    final height =
        140.0 +
        math.max(0, MediaQuery.textScalerOf(context).scale(16) - 16) * 8;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Elige una cuenta',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar selector',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Buscar cuenta',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: choices.isEmpty
                  ? const Center(child: Text('No se encontraron cuentas'))
                  : ListView.separated(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        24,
                        4,
                        24,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: choices.length,
                      separatorBuilder: (_, index) =>
                          const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final account = choices[index];
                        final active = account?.id == widget.selected;
                        final choosing =
                            _choice != null && _choice!.id == account?.id;
                        return StaggeredEntry(
                          key: ValueKey(account?.id ?? 'all-accounts'),
                          index: index,
                          enabled: query.isEmpty && index < 5,
                          maxSteps: 4,
                          child: AnimatedScale(
                            scale: choosing ? 1.025 : 1,
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 180),
                            ),
                            child: Stack(
                              children: [
                                SizedBox(
                                  height: height,
                                  child: AccountWalletCard(
                                    account: account,
                                    accountCount: widget.accounts.length,
                                    compact: true,
                                    selected: active || choosing,
                                    onTap: () => _select(account?.id),
                                  ),
                                ),
                                if (active || choosing)
                                  const Positioned(
                                    right: 14,
                                    bottom: 44,
                                    child: IgnorePointer(
                                      child: CircleAvatar(
                                        radius: 12,
                                        backgroundColor: Colors.white,
                                        child: Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Colors.black,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
