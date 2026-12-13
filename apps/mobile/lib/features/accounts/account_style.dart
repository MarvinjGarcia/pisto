import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/tinted_dot.dart';
import '../../core/text.dart';
import '../categories/category.dart';
import '../categories/category_icons.dart';

/// Tipos de cuenta que acepta la API, con el aspecto con que se muestran.
class AccountKindStyle {
  const AccountKindStyle(
    this.label,
    this.icon,
    this.color,
    this.iconId,
    this.colorHex,
  );
  final String label;
  final IconData icon;
  final Color color;
  final String iconId, colorHex;
}

const accountKindStyles = <String, AccountKindStyle>{
  'cash': AccountKindStyle(
    'Efectivo',
    LucideIcons.banknote,
    Color(0xFF2E7D4F),
    'banknote',
    '#2e7d4f',
  ),
  'bank': AccountKindStyle(
    'Cuenta bancaria',
    LucideIcons.landmark,
    Color(0xFF1F3FA0),
    'landmark',
    '#1f3fa0',
  ),
  'cooperative': AccountKindStyle(
    'Cooperativa',
    LucideIcons.users,
    Color(0xFF0F6E73),
    'users',
    '#0f6e73',
  ),
  'credit': AccountKindStyle(
    'Tarjeta de crédito',
    LucideIcons.creditCard,
    Color(0xFF2E3038),
    'credit-card',
    '#2e3038',
  ),
  'other': AccountKindStyle(
    'Otra',
    LucideIcons.wallet,
    Color(0xFF6A3FC4),
    'wallet',
    '#6a3fc4',
  ),
};

AccountKindStyle accountKindStyle(String? kind) =>
    accountKindStyles[kind] ?? accountKindStyles['other']!;

Color accountDisplayColor(String? kind, String? color) =>
    color != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
    ? categoryColor(color)
    : accountKindStyle(kind).color;

IconData accountDisplayIcon(String? kind, String? icon) =>
    categoryIconIndex[icon]?.icon ?? accountKindStyle(kind).icon;

/// Círculo de una cuenta, con el icono y el color de su tipo.
class AccountDot extends StatelessWidget {
  const AccountDot({
    super.key,
    required this.kind,
    this.icon,
    this.color,
    this.size = 40,
  });
  final String? kind, icon, color;
  final double size;
  @override
  Widget build(BuildContext context) {
    return TintedDot(
      color: accountDisplayColor(kind, color),
      icon: accountDisplayIcon(kind, icon),
      size: size,
    );
  }
}

String accountDefaultIcon(String? kind) => accountKindStyle(kind).iconId;
String accountDefaultColor(String? kind) => accountKindStyle(kind).colorHex;

final _creditWords = [
  'tarjeta',
  'visa',
  'mastercard',
  'master card',
  'amex',
  'american express',
  'credito',
  'credit',
];
final _cashWords = [
  'efectivo',
  'caja',
  'billetera',
  'cartera',
  'cash',
  'bolsillo',
  'monedero',
];
final _bankWords = [
  'banco',
  'bank',
  'bac',
  'ficohsa',
  'atlantida',
  'occidente',
  'banpais',
  'davivienda',
  'lafise',
  'promerica',
  'bancolombia',
  'banrural',
  'cuenta',
  'ahorro',
  'corriente',
  'nomina',
  'paypal',
  'cuscatlan',
];

final _cooperativeWords = [
  'cooperativa',
  'cooperativa de ahorro',
  'coope',
  'credit union',
];

bool _hasWord(String text, List<String> words) => words.any(
  (word) => RegExp('(^|[^a-z0-9])${RegExp.escape(word)}').hasMatch(text),
);

/// Tipo de cuenta que sugiere su nombre, o nulo si no se reconoce.
String? suggestAccountKind(String name) {
  final text = normalizeText(name.trim());
  if (text.isEmpty) return null;
  if (_hasWord(text, _creditWords)) return 'credit';
  if (_hasWord(text, _cashWords)) return 'cash';
  if (_hasWord(text, _cooperativeWords)) return 'cooperative';
  if (_hasWord(text, _bankWords)) return 'bank';
  return null;
}
