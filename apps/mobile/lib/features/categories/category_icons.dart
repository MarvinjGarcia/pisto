import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/text.dart';

/// Un icono del catálogo de categorías. [id] es el identificador que guarda la
/// API (nombres de lucide, para que la web dibuje los mismos); [keywords] solo
/// sirve para buscar y sugerir.
class CategoryIconInfo {
  const CategoryIconInfo(
    this.id,
    this.label,
    this.group,
    this.icon, [
    this.keywords = '',
  ]);
  final String id, label, group, keywords;
  final IconData icon;
}

/// Icono que se usa cuando una categoría no tiene o no se reconoce el suyo.
const genericCategoryIcon = 'tag';

/// Los 77 iconos permitidos. Un test compara estos identificadores con
/// `apps/api/src/categories/icon-catalog.ts`: si se añade uno aquí, hay que
/// añadirlo allí (y al revés).
const categoryIconCatalog = <CategoryIconInfo>[
  CategoryIconInfo('tag', 'General', 'General', LucideIcons.tag, 'sin clasificar otro'),
  CategoryIconInfo('star', 'Favorito', 'General', LucideIcons.star, 'especial destacado'),
  CategoryIconInfo('ellipsis', 'Otros', 'General', LucideIcons.ellipsis, 'varios diversos misceláneo'),
  CategoryIconInfo('utensils', 'Comida', 'Comida y bebida', LucideIcons.utensils, 'restaurante almuerzo cena desayuno alimentos'),
  CategoryIconInfo('coffee', 'Café', 'Comida y bebida', LucideIcons.coffee, 'cafetería té desayuno'),
  CategoryIconInfo('hamburger', 'Comida rápida', 'Comida y bebida', LucideIcons.hamburger, 'hamburguesa delivery'),
  CategoryIconInfo('pizza', 'Pizza', 'Comida y bebida', LucideIcons.pizza, 'pizzería comida rápida delivery'),
  CategoryIconInfo('drumstick', 'Pollo', 'Comida y bebida', LucideIcons.drumstick, 'pollo frito alitas comida rápida'),
  CategoryIconInfo('sandwich', 'Sándwich', 'Comida y bebida', LucideIcons.sandwich, 'torta pan comida rápida'),
  CategoryIconInfo('beer', 'Bar y bebidas', 'Comida y bebida', LucideIcons.beer, 'cerveza licor trago salida'),
  CategoryIconInfo('apple', 'Mercado', 'Comida y bebida', LucideIcons.apple, 'supermercado pulpería despensa frutas verduras'),
  CategoryIconInfo('cake', 'Postres', 'Comida y bebida', LucideIcons.cake, 'pastel panadería cumpleaños dulces'),
  CategoryIconInfo('donut', 'Donas', 'Comida y bebida', LucideIcons.donut, 'rosquillas dulces postre'),
  CategoryIconInfo('ice-cream-cone', 'Helados', 'Comida y bebida', LucideIcons.iceCreamCone, 'cono nieve sorbete postre'),
  CategoryIconInfo('shopping-cart', 'Compras', 'Compras', LucideIcons.shoppingCart, 'carrito tienda'),
  CategoryIconInfo('shopping-bag', 'Tiendas', 'Compras', LucideIcons.shoppingBag, 'bolsa centro comercial'),
  CategoryIconInfo('shirt', 'Ropa', 'Compras', LucideIcons.shirt, 'vestimenta calzado zapatos'),
  CategoryIconInfo('smartphone', 'Celular', 'Compras', LucideIcons.smartphone, 'teléfono móvil plan recarga'),
  CategoryIconInfo('laptop', 'Laptop', 'Compras', LucideIcons.laptop, 'computadora tecnología electrónica equipo'),
  CategoryIconInfo('tv', 'Televisión', 'Compras', LucideIcons.tv, 'cable streaming suscripción'),
  CategoryIconInfo('bot', 'Inteligencia artificial', 'Compras', LucideIcons.bot, 'ia chatgpt claude asistente'),
  CategoryIconInfo('gem', 'Joyas', 'Compras', LucideIcons.gem, 'accesorios lujo'),
  CategoryIconInfo('package', 'Paquetes', 'Compras', LucideIcons.package, 'envío paquetería courier encomienda'),
  CategoryIconInfo('car', 'Transporte', 'Transporte', LucideIcons.car, 'vehículo auto carro'),
  CategoryIconInfo('fuel', 'Combustible', 'Transporte', LucideIcons.fuel, 'gasolina diesel gasolinera'),
  CategoryIconInfo('bus', 'Bus', 'Transporte', LucideIcons.bus, 'autobús pasaje colectivo'),
  CategoryIconInfo('train-front', 'Tren', 'Transporte', LucideIcons.trainFront, 'metro ferrocarril'),
  CategoryIconInfo('plane', 'Avión', 'Transporte', LucideIcons.plane, 'vuelo viaje aerolínea'),
  CategoryIconInfo('bike', 'Bicicleta', 'Transporte', LucideIcons.bike, 'moto motocicleta'),
  CategoryIconInfo('car-taxi-front', 'Taxi', 'Transporte', LucideIcons.carTaxiFront, 'uber transporte privado'),
  CategoryIconInfo('square-parking', 'Estacionamiento', 'Transporte', LucideIcons.squareParking, 'parqueo peaje'),
  CategoryIconInfo('house', 'Hogar', 'Hogar y servicios', LucideIcons.house, 'casa vivienda alquiler renta hipoteca'),
  CategoryIconInfo('sofa', 'Muebles', 'Hogar y servicios', LucideIcons.sofa, 'decoración sala'),
  CategoryIconInfo('bed', 'Dormitorio', 'Hogar y servicios', LucideIcons.bed, 'cama colchón'),
  CategoryIconInfo('lightbulb', 'Luz', 'Hogar y servicios', LucideIcons.lightbulb, 'electricidad energía eléctrica'),
  CategoryIconInfo('droplets', 'Agua', 'Hogar y servicios', LucideIcons.droplets, 'servicio de agua potable'),
  CategoryIconInfo('zap', 'Energía', 'Hogar y servicios', LucideIcons.zap, 'electricidad recibo de luz'),
  CategoryIconInfo('wifi', 'Internet', 'Hogar y servicios', LucideIcons.wifi, 'wifi telecomunicaciones cable'),
  CategoryIconInfo('wrench', 'Reparaciones', 'Hogar y servicios', LucideIcons.wrench, 'mantenimiento taller mecánico'),
  CategoryIconInfo('hammer', 'Construcción', 'Hogar y servicios', LucideIcons.hammer, 'obra herramientas ferretería'),
  CategoryIconInfo('spray-can', 'Limpieza', 'Hogar y servicios', LucideIcons.sprayCan, 'aseo detergente lavandería'),
  CategoryIconInfo('flame', 'Gas', 'Hogar y servicios', LucideIcons.flame, 'cocina cilindro propano'),
  CategoryIconInfo('heart', 'Salud', 'Salud y bienestar', LucideIcons.heart, 'bienestar cuidado'),
  CategoryIconInfo('pill', 'Farmacia', 'Salud y bienestar', LucideIcons.pill, 'medicina medicamentos'),
  CategoryIconInfo('stethoscope', 'Médico', 'Salud y bienestar', LucideIcons.stethoscope, 'doctor consulta clínica hospital'),
  CategoryIconInfo('toothbrush', 'Dental', 'Salud y bienestar', LucideIcons.toothbrush, 'dentista dientes ortodoncia brackets'),
  CategoryIconInfo('dumbbell', 'Ejercicio', 'Salud y bienestar', LucideIcons.dumbbell, 'gimnasio deporte'),
  CategoryIconInfo('sparkles', 'Belleza', 'Salud y bienestar', LucideIcons.sparkles, 'cosméticos spa cuidado personal'),
  CategoryIconInfo('scissors', 'Peluquería', 'Salud y bienestar', LucideIcons.scissors, 'barbería corte'),
  CategoryIconInfo('baby', 'Bebé', 'Familia y educación', LucideIcons.baby, 'niños pañales guardería hijos'),
  CategoryIconInfo('paw-print', 'Mascotas', 'Familia y educación', LucideIcons.pawPrint, 'perro gato veterinario'),
  CategoryIconInfo('graduation-cap', 'Educación', 'Familia y educación', LucideIcons.graduationCap, 'colegio universidad matrícula cursos'),
  CategoryIconInfo('book-open', 'Libros', 'Familia y educación', LucideIcons.bookOpen, 'lectura papelería útiles'),
  CategoryIconInfo('users', 'Familia', 'Familia y educación', LucideIcons.users, 'personas amigos padres'),
  CategoryIconInfo('gamepad-2', 'Juegos', 'Ocio', LucideIcons.gamepad2, 'videojuegos entretenimiento'),
  CategoryIconInfo('film', 'Cine', 'Ocio', LucideIcons.film, 'películas teatro'),
  CategoryIconInfo('music', 'Música', 'Ocio', LucideIcons.music, 'conciertos spotify'),
  CategoryIconInfo('party-popper', 'Fiestas', 'Ocio', LucideIcons.partyPopper, 'celebración evento'),
  CategoryIconInfo('gift', 'Regalos', 'Ocio', LucideIcons.gift, 'obsequio presente'),
  CategoryIconInfo('tree-palm', 'Vacaciones', 'Ocio', LucideIcons.treePalm, 'playa turismo paseo'),
  CategoryIconInfo('camera', 'Fotografía', 'Ocio', LucideIcons.camera, 'fotos'),
  CategoryIconInfo('ticket', 'Eventos', 'Ocio', LucideIcons.ticket, 'entradas boletos'),
  CategoryIconInfo('hotel', 'Hospedaje', 'Ocio', LucideIcons.hotel, 'hotel hostal alojamiento'),
  CategoryIconInfo('briefcase-business', 'Trabajo', 'Trabajo y dinero', LucideIcons.briefcaseBusiness, 'empleo salario sueldo nómina'),
  CategoryIconInfo('banknote', 'Dinero', 'Trabajo y dinero', LucideIcons.banknote, 'efectivo billetes'),
  CategoryIconInfo('wallet', 'Cartera', 'Trabajo y dinero', LucideIcons.wallet, 'billetera'),
  CategoryIconInfo('credit-card', 'Tarjeta', 'Trabajo y dinero', LucideIcons.creditCard, 'crédito débito pago de tarjeta'),
  CategoryIconInfo('piggy-bank', 'Ahorro', 'Trabajo y dinero', LucideIcons.piggyBank, 'alcancía reserva'),
  CategoryIconInfo('landmark', 'Banco', 'Trabajo y dinero', LucideIcons.landmark, 'comisión préstamo cuenta'),
  CategoryIconInfo('receipt', 'Recibos', 'Trabajo y dinero', LucideIcons.receipt, 'facturas servicios cuentas por pagar'),
  CategoryIconInfo('trending-up', 'Inversión', 'Trabajo y dinero', LucideIcons.trendingUp, 'intereses rendimientos bolsa'),
  CategoryIconInfo('hand-heart', 'Donaciones', 'Trabajo y dinero', LucideIcons.handHeart, 'caridad ayuda ofrenda'),
  CategoryIconInfo('percent', 'Impuestos', 'Trabajo y dinero', LucideIcons.percent, 'tributos impuesto sobre la renta'),
  CategoryIconInfo('shield-check', 'Seguros', 'Trabajo y dinero', LucideIcons.shieldCheck, 'póliza protección'),
  CategoryIconInfo('building-2', 'Oficina', 'Trabajo y dinero', LucideIcons.building2, 'empresa negocio'),
  CategoryIconInfo('handshake', 'Servicios', 'Trabajo y dinero', LucideIcons.handshake, 'freelance honorarios acuerdo'),
  CategoryIconInfo('church', 'Iglesia', 'Trabajo y dinero', LucideIcons.church, 'diezmo ofrenda religión'),
];

/// Búsqueda por identificador.
final categoryIconIndex = {
  for (final entry in categoryIconCatalog) entry.id: entry,
};

/// El icono a dibujar para un identificador; el genérico si no se conoce.
CategoryIconInfo categoryIconFor(String? id) =>
    categoryIconIndex[id] ?? categoryIconIndex[genericCategoryIcon]!;

/// Grupos en el orden del catálogo.
final categoryIconGroups = <String>[
  for (final group in {for (final e in categoryIconCatalog) e.group}) group,
];

/// Iconos que coinciden con [query] en su nombre, sinónimos o identificador.
List<CategoryIconInfo> searchCategoryIcons(String query) {
  final words = normalizeText(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return categoryIconCatalog;
  return [
    for (final entry in categoryIconCatalog)
      if (words.every(
        (word) => normalizeText('${entry.label} ${entry.keywords} ${entry.id}').contains(word),
      ))
        entry,
  ];
}
