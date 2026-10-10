import 'package:flutter/material.dart';

import '../../core/widgets/tinted_dot.dart';
import '../../core/text.dart';

/// Tipos de cuenta que acepta la API, con el aspecto con que se muestran.
class AccountKindStyle {
  const AccountKindStyle(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

const accountKindStyles = <String, AccountKindStyle>{
  'cash': AccountKindStyle(
    'Efectivo',
    Icons.payments_outlined,
    Color(0xFF1D7A50),
  ),
  'bank': AccountKindStyle(
    'Cuenta bancaria',
    Icons.account_balance_outlined,
    Color(0xFF2F6FB3),
  ),
  'credit': AccountKindStyle(
    'Tarjeta de crédito',
    Icons.credit_card_outlined,
    Color(0xFF8A5A9B),
  ),
  'other': AccountKindStyle(
    'Otra',
    Icons.account_balance_wallet_outlined,
    Color(0xFF6B6B6B),
  ),
};

AccountKindStyle accountKindStyle(String? kind) =>
    accountKindStyles[kind] ?? accountKindStyles['other']!;

/// Círculo de una cuenta, con el icono y el color de su tipo.
class AccountDot extends StatelessWidget {
  const AccountDot({super.key, required this.kind, this.size = 40});
  final String? kind;
  final double size;
  @override
  Widget build(BuildContext context) {
    final style = accountKindStyle(kind);
    return TintedDot(color: style.color, icon: style.icon, size: size);
  }
}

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
  'cooperativa',
  'coope',
  'paypal',
  'cuscatlan',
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
  if (_hasWord(text, _bankWords)) return 'bank';
  return null;
}
