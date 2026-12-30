import 'package:flutter/material.dart';

import '../categories/category.dart';
import '../categories/category_dot.dart';
import 'merchant.dart';
import 'merchant_dot.dart';

/// Lo que identifica un ingreso o gasto: el logo del comercio que nombra su
/// nota o, si no se reconoce ninguno, la ficha de su categoría.
class NoteDot extends StatelessWidget {
  const NoteDot({
    super.key,
    required this.note,
    required this.category,
    this.size = 40,
  });
  final String note;
  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final merchant = merchantOf(note);
    final logo = merchant?.logo;
    return logo == null
        ? CategoryDot(category: category, icon: merchant?.icon, size: size)
        : MerchantDot(logo: logo, size: size);
  }
}
