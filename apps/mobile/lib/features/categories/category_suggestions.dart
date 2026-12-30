import '../../core/text.dart';
import 'category.dart';
import 'category_icons.dart';

/// Icono y color propuestos para una categoría a partir de su nombre.
class CategorySuggestion {
  const CategorySuggestion(this.icon, this.color);
  final String icon, color;
}

class _Rule {
  _Rule(List<String> words, this.icon, this.color, [this.kind])
    : patterns = [for (final word in words) _pattern(word)];
  final String icon, color;

  /// `expense`, `income` o nulo si vale para ambos.
  final String? kind;
  final List<RegExp> patterns;

  /// Una palabra con `$` al final debe coincidir completa («gas$» no casa con
  /// «gasolina»); sin él basta con que el nombre tenga una palabra que empiece así.
  static RegExp _pattern(String word) {
    final exact = word.endsWith(r'$');
    final body = RegExp.escape(exact ? word.substring(0, word.length - 1) : word);
    return RegExp('(^|[^a-z0-9])$body${exact ? r'($|[^a-z0-9])' : ''}');
  }

  bool matches(String name) => patterns.any((p) => p.hasMatch(name));
}

// El orden importa: gana la primera regla que coincide, así que las más
// específicas van antes (p. ej. «pizza» antes que «comida»).
const _orange = '#d9622b', _brown = '#8a5a32', _ochre = '#8a6a1f';
const _lime = '#6c8e23', _green = '#1d7a50', _teal = '#2b7c86';
const _blue = '#2f6fb3', _steel = '#4b6b8a', _indigo = '#6366f1';
const _violet = '#8a5a9b', _magenta = '#a9507f', _rose = '#c2456b';
const _slate = '#5b6e86', _grey = '#6b6b6b';

final _rules = <_Rule>[
  // Ingresos (solo aplican a categorías de ingreso).
  _Rule(['salario', 'sueldo', 'nomina', 'quincena', 'pago mensual', 'paga\$', 'trabajo', 'planilla', 'prestaciones'], 'briefcase-business', _green, 'income'),
  _Rule(['freelance', 'honorario', 'consultor', 'proyecto', 'comision', 'servicios prestados'], 'handshake', _teal, 'income'),
  _Rule(['interes', 'rendimiento', 'dividendo', 'ganancia', 'invers'], 'trending-up', _green, 'income'),
  _Rule(['venta', 'vendi'], 'shopping-bag', _indigo, 'income'),
  _Rule(['reembolso', 'devolucion', 'reintegro'], 'receipt', _slate, 'income'),
  _Rule(['bono', 'premio', 'incentivo', 'aguinaldo', 'decimo', 'catorceavo', 'bonificacion'], 'star', _ochre, 'income'),
  _Rule(['alquiler', 'renta\$', 'arrend'], 'house', _ochre, 'income'),
  _Rule(['prestamo'], 'landmark', _slate, 'income'),
  _Rule(['otro', 'varios', 'diverso', 'extra'], 'banknote', _green, 'income'),
  // Comida y bebida.
  _Rule(['pizza', 'little caesars', 'domino'], 'pizza', _orange),
  _Rule(['pollo frito', 'kfc\$', 'popeyes', 'campero'], 'drumstick', _orange),
  _Rule(['sandwich', 'subway'], 'sandwich', _orange),
  _Rule(['hamburgues', 'comida rapida', 'fast food', 'delivery', 'burger', 'mcdonald', 'wendy', 'taco bell'], 'hamburger', _orange),
  _Rule(['cafe', 'cafeteria', 'espresso americano', 'starbucks', 'dunkin'], 'coffee', _brown),
  _Rule(['cerveza', 'licor', 'trago', 'bar\$', 'bares', 'discoteca', 'bebida', 'antro'], 'beer', _brown),
  _Rule(['postre', 'pastel', 'panaderia', 'reposteria', 'dulce'], 'cake', _magenta),
  _Rule(['helado'], 'ice-cream-cone', _magenta),
  _Rule(['donas\$', 'donut'], 'donut', _magenta),
  _Rule(['super', 'mercado', 'pulperia', 'despensa', 'abarrote', 'verdura', 'fruta', 'carniceria', 'walmart', 'pricesmart'], 'apple', _lime),
  _Rule(['restaurante', 'comida', 'almuerzo', 'cena\$', 'desayuno', 'aliment', 'comer'], 'utensils', _orange),
  // Transporte.
  _Rule(['gasolina', 'combustible', 'diesel', 'gasolinera', 'texaco'], 'fuel', _blue),
  _Rule(['taxi', 'uber', 'indriver'], 'car-taxi-front', _blue),
  _Rule(['bus\$', 'buses', 'autobus', 'pasaje', 'colectivo'], 'bus', _blue),
  _Rule(['tren\$', 'metro\$'], 'train-front', _blue),
  _Rule(['avion', 'vuelo', 'aerolinea'], 'plane', _blue),
  _Rule(['bicicleta', 'moto\$', 'motocicleta'], 'bike', _blue),
  _Rule(['parqueo', 'estacionamiento', 'peaje'], 'square-parking', _blue),
  _Rule(['mecanic', 'taller', 'repuesto', 'llanta', 'mantenimiento del vehiculo'], 'wrench', _ochre),
  _Rule(['transporte', 'movilidad', 'carro', 'auto\$', 'vehiculo', 'coche'], 'car', _blue),
  // Hogar y servicios.
  _Rule(['mueble', 'decoracion'], 'sofa', _ochre),
  _Rule(['agua\$', 'acueducto', 'aguas'], 'droplets', _teal),
  _Rule(['luz\$', 'electric', 'energia', 'enee\$'], 'zap', _ochre),
  _Rule(['internet', 'wifi', 'telecom'], 'wifi', _indigo),
  _Rule(['telefono', 'celular', 'movil', 'recarga', 'plan de datos', 'tigo\$', 'claro\$'], 'smartphone', _indigo),
  _Rule(['dental', 'dentista', 'odontolog', 'ortodon', 'brackets'], 'toothbrush', _rose),
  _Rule(['limpieza', 'aseo', 'lavander', 'detergente'], 'spray-can', _teal),
  _Rule(['gas\$', 'cocina', 'propano'], 'flame', _orange),
  _Rule(['repara', 'manteni', 'plomer', 'electricista'], 'wrench', _ochre),
  _Rule(['construc', 'ferreter', 'herramient', 'obra\$', 'remodel'], 'hammer', _ochre),
  _Rule(['alquiler', 'renta\$', 'arrend', 'hipoteca', 'casa\$', 'hogar', 'vivienda', 'domestic'], 'house', _ochre),
  // Salud y bienestar.
  _Rule(['farmacia', 'medicina', 'medicament', 'kielsa'], 'pill', _rose),
  _Rule(['gimnasio', 'gym\$', 'ejercicio', 'deporte', 'fitness'], 'dumbbell', _green),
  _Rule(['peluquer', 'barber', 'corte de pelo'], 'scissors', _magenta),
  _Rule(['belleza', 'cosmetic', 'spa\$', 'maquillaje', 'estetica', 'cuidado personal'], 'sparkles', _magenta),
  _Rule(['medic', 'doctor', 'clinica', 'hospital', 'consulta', 'laboratorio'], 'stethoscope', _rose),
  _Rule(['salud', 'bienestar'], 'heart', _rose),
  // Familia y educación.
  _Rule(['bebe', 'panal', 'guarderia', 'infantil', 'hijo'], 'baby', _rose),
  _Rule(['mascota', 'perro', 'gato\$', 'veterinari'], 'paw-print', _brown),
  _Rule(['libro', 'lectura', 'papeleria', 'utiles'], 'book-open', _steel),
  _Rule(['educacion', 'escuela', 'colegio', 'universidad', 'matricula', 'curso', 'clase', 'academia', 'estudio'], 'graduation-cap', _steel),
  _Rule(['familia', 'padres', 'mama\$', 'papa\$', 'amigos'], 'users', _indigo),
  // Ocio.
  _Rule(['cine', 'pelicula', 'teatro'], 'film', _violet),
  _Rule(['videojuego', 'juego', 'gaming', 'steam', 'playstation', 'xbox'], 'gamepad-2', _violet),
  _Rule(['musica', 'concierto', 'spotify'], 'music', _violet),
  _Rule(['streaming', 'netflix', 'youtube', 'disney', 'hbo', 'suscripcion', 'television', 'tv\$', 'cable\$'], 'tv', _violet),
  _Rule(['fiesta', 'celebra', 'cumple', 'entretenimiento', 'ocio', 'diversion', 'recreacion'], 'party-popper', _violet),
  _Rule(['regalo', 'obsequio', 'detalle\$'], 'gift', _magenta),
  _Rule(['hotel', 'hospedaje', 'hostal', 'alojamiento'], 'hotel', _teal),
  _Rule(['vacacion', 'viaje', 'paseo', 'turismo', 'playa', 'excursion'], 'tree-palm', _teal),
  _Rule(['foto', 'camara'], 'camera', _violet),
  _Rule(['evento', 'boleto', 'ticket', 'entrada'], 'ticket', _violet),
  // Compras.
  _Rule(['ropa', 'vestimenta', 'calzado', 'zapato', 'vestido'], 'shirt', _indigo),
  _Rule(['electron', 'tecnolog', 'computador', 'laptop', 'tablet'], 'laptop', _indigo),
  _Rule(['joya', 'accesorio', 'reloj'], 'gem', _indigo),
  _Rule(['ia\$', 'inteligencia artificial', 'chatgpt', 'openai', 'claude\$'], 'bot', _indigo),
  _Rule(['envio', 'paquete', 'paqueteria', 'courier', 'encomienda'], 'package', _ochre),
  _Rule(['compra', 'tienda', 'centro comercial', 'shopping', 'mall\$'], 'shopping-cart', _indigo),
  // Dinero.
  _Rule(['impuesto', 'tribut', 'isr\$', 'isv\$'], 'percent', _slate),
  _Rule(['seguro', 'poliza'], 'shield-check', _slate),
  _Rule(['donacion', 'caridad', 'diezmo', 'ofrenda'], 'hand-heart', _teal),
  _Rule(['iglesia'], 'church', _teal),
  _Rule(['ahorro', 'alcancia'], 'piggy-bank', _green),
  _Rule(['inversion', 'invers'], 'trending-up', _green),
  _Rule(['efectivo', 'cajero'], 'banknote', _green),
  _Rule(['tarjeta'], 'credit-card', _slate),
  _Rule(['banco', 'comision', 'prestamo', 'deuda', 'credito', 'cargo bancario'], 'landmark', _slate),
  _Rule(['factura', 'recibo', 'servicios'], 'receipt', _slate),
  _Rule(['oficina', 'negocio', 'empresa'], 'building-2', _steel),
  _Rule(['otro', 'varios', 'diverso', 'miscelane', 'sin categoria'], 'ellipsis', _grey),
];

/// Icono y color sugeridos para el nombre de una categoría de [kind], o nulo
/// si ninguna regla lo reconoce (entonces es el usuario quien decide).
CategorySuggestion? suggestCategory(String name, {required String kind}) {
  final normalized = normalizeText(name.trim());
  if (normalized.isEmpty) return null;
  for (final rule in _rules) {
    if (rule.kind != null && rule.kind != kind) continue;
    if (rule.matches(normalized)) return CategorySuggestion(rule.icon, rule.color);
  }
  return null;
}

/// Una categoría que sigue con el icono genérico, o sin icono ni color propios.
bool needsPresentation(Category category) =>
    category.icon == null ||
    category.icon == genericCategoryIcon ||
    !categoryIconIndex.containsKey(category.icon);
