import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/motion.dart';
import '../../core/privacy.dart';
import '../workspaces/finance_repository.dart';
import 'account_style.dart';

const accountCardDesigns = {
  'plain': 'Liso',
  'gradient': 'Degradado',
  'rings': 'Anillos',
};

/// Shared presentation in Accounts, Movements and the appearance preview.
class AccountWalletCard extends StatelessWidget {
  const AccountWalletCard({
    super.key,
    this.account,
    this.accountCount = 0,
    this.onTap,
    this.selected = true,
    this.compact = false,
  });
  final Account? account;
  final int accountCount;
  final VoidCallback? onTap;
  final bool selected, compact;

  @override
  Widget build(BuildContext context) {
    final value = account;
    final base = value == null
        ? Theme.of(context).colorScheme.inverseSurface
        : accountDisplayColor(value.kind, value.color);
    final design = value?.cardDesign ?? 'plain';
    final end = design == 'gradient'
        ? Color.lerp(base, Colors.black, .2)!
        : base;
    final whiteContrast = 1.05 / (base.computeLuminance() + .05);
    final blackContrast = (end.computeLuminance() + .05) / .05;
    final ink = whiteContrast >= blackContrast ? Colors.white : Colors.black;
    final name = value?.name ?? 'Todas las cuentas';
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: selected ? null : name,
      excludeSemantics: !selected,
      child: Material(
        color: base,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              gradient: design == 'gradient'
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [base, end],
                    )
                  : null,
            ),
            child: CustomPaint(
              painter: design == 'rings' ? _Rings(ink) : null,
              child: Padding(
                padding: EdgeInsets.all(compact ? 16 : 20),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: ink),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            value == null
                                ? Icons.layers_outlined
                                : accountDisplayIcon(value.kind, value.icon),
                            color: ink,
                            size: 22,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        value == null
                            ? 'Vista general'
                            : accountKindStyle(value.kind).label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const Spacer(),
                      Text(
                        value == null ? 'Movimientos de' : 'Saldo actual',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                value == null
                                    ? '$accountCount cuentas'
                                    : PrivacyScope.of(context)
                                          .total(value.balance, value.currency),
                                style: TextStyle(
                                  fontSize: compact ? 24 : 30,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.8,
                                ),
                              ),
                            ),
                          ),
                          if (value != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              value.currency,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Rings extends CustomPainter {
  const _Rings(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink.withValues(alpha: .10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        Offset(size.width + 30 - i * 22, size.height + 10),
        110 + i * 14,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => ink != oldDelegate.ink;
}

class AccountWalletStack extends StatefulWidget {
  const AccountWalletStack({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });
  final List<Account> accounts;
  final String selected;
  final ValueChanged<String> onSelected;
  final bool enabled;
  @override
  State<AccountWalletStack> createState() => _AccountWalletStackState();
}

class _AccountWalletStackState extends State<AccountWalletStack> {
  double _drag = 0;
  void _step(int delta) {
    if (!widget.enabled || widget.accounts.length < 2) return;
    final index = widget.accounts.indexWhere((a) => a.id == widget.selected);
    widget.onSelected(
      widget.accounts[(index + delta) % widget.accounts.length].id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    if (accounts.isEmpty) return const SizedBox.shrink();
    final selected =
        accounts.where((a) => a.id == widget.selected).firstOrNull ??
        accounts.first;
    final index = accounts.indexOf(selected);
    final others = List.generate(
      math.min(3, accounts.length - 1),
      (i) => accounts[(index + i + 1) % accounts.length],
    );
    final order = [...others, selected];
    final height =
        206.0 +
        math.max(0, MediaQuery.textScalerOf(context).scale(16) - 16) * 6;
    return Column(
      children: [
        GestureDetector(
          onHorizontalDragStart: widget.enabled ? (_) => _drag = 0 : null,
          onHorizontalDragUpdate: widget.enabled
              ? (event) => _drag += event.delta.dx
              : null,
          onHorizontalDragEnd: widget.enabled
              ? (event) {
                  final velocity = event.primaryVelocity ?? 0;
                  if (_drag.abs() > 40 || velocity.abs() > 250) {
                    final direction = velocity.abs() > 250 ? velocity : _drag;
                    _step(direction < 0 ? 1 : -1);
                  }
                  _drag = 0;
                }
              : null,
          child: SizedBox(
            height: height + (order.length - 1) * 48,
            child: Stack(
              children: [
                for (final (position, account) in order.indexed)
                  AnimatedPositioned(
                    key: ValueKey(account.id),
                    duration: motionDuration(
                      context,
                      const Duration(milliseconds: 360),
                    ),
                    curve: Curves.easeOutCubic,
                    top: position * 48,
                    left: (order.length - 1 - position) * 5,
                    right: (order.length - 1 - position) * 5,
                    height: height,
                    child: AccountWalletCard(
                      account: account,
                      selected: account.id == selected.id,
                      onTap: widget.enabled
                          ? () => widget.onSelected(account.id)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (accounts.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Cuenta anterior',
                onPressed: widget.enabled ? () => _step(-1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Flexible(
                child: Text(
                  'Cuenta ${index + 1} de ${accounts.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              IconButton(
                tooltip: 'Cuenta siguiente',
                onPressed: widget.enabled ? () => _step(1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    );
  }
}

class AccountWalletCarousel extends StatefulWidget {
  const AccountWalletCarousel({
    super.key,
    required this.accounts,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });
  final List<Account> accounts;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool enabled;
  @override
  State<AccountWalletCarousel> createState() => _AccountWalletCarouselState();
}

class _AccountWalletCarouselState extends State<AccountWalletCarousel> {
  late final PageController _pages = PageController(
    viewportFraction: .9,
    initialPage: _index,
  );
  int get _index => widget.selected == null
      ? 0
      : math.max(
          0,
          widget.accounts.indexWhere((a) => a.id == widget.selected) + 1,
        );
  @override
  void didUpdateWidget(covariant AccountWalletCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.accounts.map((a) => a.id).join(',') !=
            widget.accounts.map((a) => a.id).join(',')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _pages.hasClients &&
            (_pages.page! - _index).abs() > .01) {
          _pages.jumpToPage(_index);
        }
      });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height =
        150.0 +
        math.max(0, MediaQuery.textScalerOf(context).scale(16) - 16) * 6;
    return SizedBox(
      height: height,
      child: PageView.builder(
        controller: _pages,
        padEnds: false,
        physics: widget.enabled
            ? const PageScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        itemCount: widget.accounts.length + 1,
        onPageChanged: (index) {
          if (widget.enabled) {
            widget.onSelected(
              index == 0 ? null : widget.accounts[index - 1].id,
            );
          }
        },
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.only(right: 10),
          child: AccountWalletCard(
            account: index == 0 ? null : widget.accounts[index - 1],
            accountCount: widget.accounts.length,
            compact: true,
            selected: index == _index,
            onTap: !widget.enabled
                ? null
                : () => widget.onSelected(
                    index == 0 ? null : widget.accounts[index - 1].id,
                  ),
          ),
        ),
      ),
    );
  }
}
