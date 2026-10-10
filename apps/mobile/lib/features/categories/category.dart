import 'package:flutter/material.dart';

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    required this.color,
    required this.icon,
    required this.archived,
  });
  final String id, name, kind;
  final String? color, icon;
  final bool archived;
  factory Category.fromJson(Map<String, dynamic> data) => Category(
    id: data['id'] as String,
    name: data['name'] as String,
    kind: data['kind'] as String,
    color: data['color'] as String?,
    icon: data['icon'] as String?,
    archived: data['archived_at'] != null,
  );
}

const categoryIcons = <String, (String, IconData)>{
  'tag': ('General', Icons.label_outline),
  'shopping-cart': ('Compras', Icons.shopping_cart_outlined),
  'utensils': ('Comida', Icons.restaurant_outlined),
  'car': ('Transporte', Icons.directions_car_outlined),
  'house': ('Hogar', Icons.home_outlined),
  'heart': ('Salud', Icons.favorite_border),
  'briefcase-business': ('Trabajo', Icons.work_outline),
  'banknote': ('Dinero', Icons.payments_outlined),
  'gift': ('Regalos', Icons.card_giftcard),
  'wallet': ('Cartera', Icons.account_balance_wallet_outlined),
};
Color categoryColor(String? value) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value ?? '')
    ? Color(0xff000000 | int.parse(value!.substring(1), radix: 16))
    : const Color(0xff6366f1);
