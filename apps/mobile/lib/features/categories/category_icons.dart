import 'package:flutter/material.dart';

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

/// Los 69 iconos permitidos. Un test compara estos identificadores con
/// `apps/api/src/categories/icon-catalog.ts`: si se añade uno aquí, hay que
/// añadirlo allí (y al revés).
const categoryIconCatalog = <CategoryIconInfo>[
  CategoryIconInfo('tag', 'General', 'General', Icons.label_outline, 'sin clasificar otro'),
  CategoryIconInfo('star', 'Favorito', 'General', Icons.star_outline, 'especial destacado'),
  CategoryIconInfo('ellipsis', 'Otros', 'General', Icons.more_horiz, 'varios diversos misceláneo'),
  CategoryIconInfo('utensils', 'Comida', 'Comida y bebida', Icons.restaurant_outlined, 'restaurante almuerzo cena desayuno alimentos'),
  CategoryIconInfo('coffee', 'Café', 'Comida y bebida', Icons.local_cafe_outlined, 'cafetería té desayuno'),
  CategoryIconInfo('pizza', 'Comida rápida', 'Comida y bebida', Icons.local_pizza_outlined, 'pizza hamburguesa delivery'),
  CategoryIconInfo('beer', 'Bar y bebidas', 'Comida y bebida', Icons.sports_bar_outlined, 'cerveza licor trago salida'),
  CategoryIconInfo('apple', 'Mercado', 'Comida y bebida', Icons.local_grocery_store_outlined, 'supermercado pulpería despensa frutas verduras'),
  CategoryIconInfo('cake', 'Postres', 'Comida y bebida', Icons.cake_outlined, 'pastel panadería cumpleaños dulces'),
  CategoryIconInfo('shopping-cart', 'Compras', 'Compras', Icons.shopping_cart_outlined, 'carrito tienda'),
  CategoryIconInfo('shopping-bag', 'Tiendas', 'Compras', Icons.shopping_bag_outlined, 'bolsa centro comercial'),
  CategoryIconInfo('shirt', 'Ropa', 'Compras', Icons.checkroom_outlined, 'vestimenta calzado zapatos'),
  CategoryIconInfo('smartphone', 'Celular', 'Compras', Icons.smartphone_outlined, 'teléfono móvil plan recarga'),
  CategoryIconInfo('laptop', 'Laptop', 'Compras', Icons.laptop_outlined, 'computadora tecnología electrónica equipo'),
  CategoryIconInfo('tv', 'Televisión', 'Compras', Icons.tv_outlined, 'cable streaming suscripción'),
  CategoryIconInfo('gem', 'Joyas', 'Compras', Icons.diamond_outlined, 'accesorios lujo'),
  CategoryIconInfo('car', 'Transporte', 'Transporte', Icons.directions_car_outlined, 'vehículo auto carro'),
  CategoryIconInfo('fuel', 'Combustible', 'Transporte', Icons.local_gas_station_outlined, 'gasolina diesel gasolinera'),
  CategoryIconInfo('bus', 'Bus', 'Transporte', Icons.directions_bus_outlined, 'autobús pasaje colectivo'),
  CategoryIconInfo('train-front', 'Tren', 'Transporte', Icons.train_outlined, 'metro ferrocarril'),
  CategoryIconInfo('plane', 'Avión', 'Transporte', Icons.flight_outlined, 'vuelo viaje aerolínea'),
  CategoryIconInfo('bike', 'Bicicleta', 'Transporte', Icons.pedal_bike_outlined, 'moto motocicleta'),
  CategoryIconInfo('car-taxi-front', 'Taxi', 'Transporte', Icons.local_taxi_outlined, 'uber transporte privado'),
  CategoryIconInfo('square-parking', 'Estacionamiento', 'Transporte', Icons.local_parking_outlined, 'parqueo peaje'),
  CategoryIconInfo('house', 'Hogar', 'Hogar y servicios', Icons.home_outlined, 'casa vivienda alquiler renta hipoteca'),
  CategoryIconInfo('sofa', 'Muebles', 'Hogar y servicios', Icons.weekend_outlined, 'decoración sala'),
  CategoryIconInfo('bed', 'Dormitorio', 'Hogar y servicios', Icons.bed_outlined, 'cama colchón'),
  CategoryIconInfo('lightbulb', 'Luz', 'Hogar y servicios', Icons.lightbulb_outline, 'electricidad energía eléctrica'),
  CategoryIconInfo('droplets', 'Agua', 'Hogar y servicios', Icons.water_drop_outlined, 'servicio de agua potable'),
  CategoryIconInfo('zap', 'Energía', 'Hogar y servicios', Icons.bolt_outlined, 'electricidad recibo de luz'),
  CategoryIconInfo('wifi', 'Internet', 'Hogar y servicios', Icons.wifi, 'wifi telecomunicaciones cable'),
  CategoryIconInfo('wrench', 'Reparaciones', 'Hogar y servicios', Icons.build_outlined, 'mantenimiento taller mecánico'),
  CategoryIconInfo('hammer', 'Construcción', 'Hogar y servicios', Icons.hardware_outlined, 'obra herramientas ferretería'),
  CategoryIconInfo('spray-can', 'Limpieza', 'Hogar y servicios', Icons.cleaning_services_outlined, 'aseo detergente lavandería'),
  CategoryIconInfo('flame', 'Gas', 'Hogar y servicios', Icons.local_fire_department_outlined, 'cocina cilindro propano'),
  CategoryIconInfo('heart', 'Salud', 'Salud y bienestar', Icons.favorite_border, 'bienestar cuidado'),
  CategoryIconInfo('pill', 'Farmacia', 'Salud y bienestar', Icons.medication_outlined, 'medicina medicamentos'),
  CategoryIconInfo('stethoscope', 'Médico', 'Salud y bienestar', Icons.medical_services_outlined, 'doctor consulta clínica hospital dentista'),
  CategoryIconInfo('dumbbell', 'Ejercicio', 'Salud y bienestar', Icons.fitness_center, 'gimnasio deporte'),
  CategoryIconInfo('sparkles', 'Belleza', 'Salud y bienestar', Icons.spa_outlined, 'cosméticos spa cuidado personal'),
  CategoryIconInfo('scissors', 'Peluquería', 'Salud y bienestar', Icons.content_cut, 'barbería corte'),
  CategoryIconInfo('baby', 'Bebé', 'Familia y educación', Icons.child_care, 'niños pañales guardería hijos'),
  CategoryIconInfo('paw-print', 'Mascotas', 'Familia y educación', Icons.pets_outlined, 'perro gato veterinario'),
  CategoryIconInfo('graduation-cap', 'Educación', 'Familia y educación', Icons.school_outlined, 'colegio universidad matrícula cursos'),
  CategoryIconInfo('book-open', 'Libros', 'Familia y educación', Icons.menu_book_outlined, 'lectura papelería útiles'),
  CategoryIconInfo('users', 'Familia', 'Familia y educación', Icons.groups_outlined, 'personas amigos padres'),
  CategoryIconInfo('gamepad-2', 'Juegos', 'Ocio', Icons.sports_esports_outlined, 'videojuegos entretenimiento'),
  CategoryIconInfo('film', 'Cine', 'Ocio', Icons.movie_outlined, 'películas teatro'),
  CategoryIconInfo('music', 'Música', 'Ocio', Icons.music_note_outlined, 'conciertos spotify'),
  CategoryIconInfo('party-popper', 'Fiestas', 'Ocio', Icons.celebration_outlined, 'celebración evento'),
  CategoryIconInfo('gift', 'Regalos', 'Ocio', Icons.card_giftcard, 'obsequio presente'),
  CategoryIconInfo('tree-palm', 'Vacaciones', 'Ocio', Icons.beach_access_outlined, 'playa turismo paseo'),
  CategoryIconInfo('camera', 'Fotografía', 'Ocio', Icons.camera_alt_outlined, 'fotos'),
  CategoryIconInfo('ticket', 'Eventos', 'Ocio', Icons.confirmation_number_outlined, 'entradas boletos'),
  CategoryIconInfo('hotel', 'Hospedaje', 'Ocio', Icons.hotel_outlined, 'hotel hostal alojamiento'),
  CategoryIconInfo('briefcase-business', 'Trabajo', 'Trabajo y dinero', Icons.work_outline, 'empleo salario sueldo nómina'),
  CategoryIconInfo('banknote', 'Dinero', 'Trabajo y dinero', Icons.payments_outlined, 'efectivo billetes'),
  CategoryIconInfo('wallet', 'Cartera', 'Trabajo y dinero', Icons.account_balance_wallet_outlined, 'billetera'),
  CategoryIconInfo('credit-card', 'Tarjeta', 'Trabajo y dinero', Icons.credit_card_outlined, 'crédito débito pago de tarjeta'),
  CategoryIconInfo('piggy-bank', 'Ahorro', 'Trabajo y dinero', Icons.savings_outlined, 'alcancía reserva'),
  CategoryIconInfo('landmark', 'Banco', 'Trabajo y dinero', Icons.account_balance_outlined, 'comisión préstamo cuenta'),
  CategoryIconInfo('receipt', 'Recibos', 'Trabajo y dinero', Icons.receipt_long_outlined, 'facturas servicios cuentas por pagar'),
  CategoryIconInfo('trending-up', 'Inversión', 'Trabajo y dinero', Icons.trending_up, 'intereses rendimientos bolsa'),
  CategoryIconInfo('hand-heart', 'Donaciones', 'Trabajo y dinero', Icons.volunteer_activism_outlined, 'caridad ayuda ofrenda'),
  CategoryIconInfo('percent', 'Impuestos', 'Trabajo y dinero', Icons.percent, 'tributos impuesto sobre la renta'),
  CategoryIconInfo('shield-check', 'Seguros', 'Trabajo y dinero', Icons.verified_user_outlined, 'póliza protección'),
  CategoryIconInfo('building-2', 'Oficina', 'Trabajo y dinero', Icons.business_outlined, 'empresa negocio'),
  CategoryIconInfo('handshake', 'Servicios', 'Trabajo y dinero', Icons.handshake_outlined, 'freelance honorarios acuerdo'),
  CategoryIconInfo('church', 'Iglesia', 'Trabajo y dinero', Icons.church_outlined, 'diezmo ofrenda religión'),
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
