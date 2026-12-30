// De qué parece una categoría (o la nota de un movimiento) por sus palabras: su icono y su color. Las
// mismas reglas que la app móvil (`category_suggestions.dart`); una prueba compara las dos listas.
import { foldText } from './search'

export interface CategorySuggestion {
  icon: string
  color: string
}

/**
 * Palabras, icono, color y tipo (sin él, vale para gastos e ingresos). Una palabra con `$` al final
 * debe coincidir completa («gas$» no casa con «gasolina»); sin él basta con que alguna palabra empiece
 * así. El orden importa: gana la primera que coincide, y las más específicas van antes.
 */
export const suggestionRules: [words: string, icon: string, color: string, kind?: string][] = [
  [
    'salario|sueldo|nomina|quincena|pago mensual|paga$|trabajo|planilla|prestaciones',
    'briefcase-business',
    '#1d7a50',
    'income',
  ],
  [
    'freelance|honorario|consultor|proyecto|comision|servicios prestados',
    'handshake',
    '#2b7c86',
    'income',
  ],
  ['interes|rendimiento|dividendo|ganancia|invers', 'trending-up', '#1d7a50', 'income'],
  ['venta|vendi', 'shopping-bag', '#6366f1', 'income'],
  ['reembolso|devolucion|reintegro', 'receipt', '#5b6e86', 'income'],
  ['bono|premio|incentivo|aguinaldo|decimo|catorceavo|bonificacion', 'star', '#8a6a1f', 'income'],
  ['alquiler|renta$|arrend', 'house', '#8a6a1f', 'income'],
  ['prestamo', 'landmark', '#5b6e86', 'income'],
  ['otro|varios|diverso|extra', 'banknote', '#1d7a50', 'income'],
  ['pizza|little caesars|domino', 'pizza', '#d9622b'],
  ['pollo frito|kfc$|popeyes|campero', 'drumstick', '#d9622b'],
  ['sandwich|subway', 'sandwich', '#d9622b'],
  [
    'hamburgues|comida rapida|fast food|delivery|burger|mcdonald|wendy|taco bell',
    'hamburger',
    '#d9622b',
  ],
  ['cafe|cafeteria|espresso americano|starbucks|dunkin', 'coffee', '#8a5a32'],
  ['cerveza|licor|trago|bar$|bares|discoteca|bebida|antro', 'beer', '#8a5a32'],
  ['postre|pastel|panaderia|reposteria|dulce', 'cake', '#a9507f'],
  ['helado', 'ice-cream-cone', '#a9507f'],
  ['donas$|donut', 'donut', '#a9507f'],
  [
    'super|mercado|pulperia|despensa|abarrote|verdura|fruta|carniceria|walmart|pricesmart',
    'apple',
    '#6c8e23',
  ],
  ['restaurante|comida|almuerzo|cena$|desayuno|aliment|comer', 'utensils', '#d9622b'],
  ['gasolina|combustible|diesel|gasolinera|texaco', 'fuel', '#2f6fb3'],
  ['taxi|uber|indriver', 'car-taxi-front', '#2f6fb3'],
  ['bus$|buses|autobus|pasaje|colectivo', 'bus', '#2f6fb3'],
  ['tren$|metro$', 'train-front', '#2f6fb3'],
  ['avion|vuelo|aerolinea', 'plane', '#2f6fb3'],
  ['bicicleta|moto$|motocicleta', 'bike', '#2f6fb3'],
  ['parqueo|estacionamiento|peaje', 'square-parking', '#2f6fb3'],
  ['mecanic|taller|repuesto|llanta|mantenimiento del vehiculo', 'wrench', '#8a6a1f'],
  ['transporte|movilidad|carro|auto$|vehiculo|coche', 'car', '#2f6fb3'],
  ['mueble|decoracion', 'sofa', '#8a6a1f'],
  ['agua$|acueducto|aguas', 'droplets', '#2b7c86'],
  ['luz$|electric|energia|enee$', 'zap', '#8a6a1f'],
  ['internet|wifi|telecom', 'wifi', '#6366f1'],
  ['telefono|celular|movil|recarga|plan de datos|tigo$|claro$', 'smartphone', '#6366f1'],
  ['dental|dentista|odontolog|ortodon|brackets', 'toothbrush', '#c2456b'],
  ['limpieza|aseo|lavander|detergente', 'spray-can', '#2b7c86'],
  ['gas$|cocina|propano', 'flame', '#d9622b'],
  ['repara|manteni|plomer|electricista', 'wrench', '#8a6a1f'],
  ['construc|ferreter|herramient|obra$|remodel', 'hammer', '#8a6a1f'],
  ['alquiler|renta$|arrend|hipoteca|casa$|hogar|vivienda|domestic', 'house', '#8a6a1f'],
  ['farmacia|medicina|medicament|kielsa', 'pill', '#c2456b'],
  ['gimnasio|gym$|ejercicio|deporte|fitness', 'dumbbell', '#1d7a50'],
  ['peluquer|barber|corte de pelo', 'scissors', '#a9507f'],
  ['belleza|cosmetic|spa$|maquillaje|estetica|cuidado personal', 'sparkles', '#a9507f'],
  ['medic|doctor|clinica|hospital|consulta|laboratorio', 'stethoscope', '#c2456b'],
  ['salud|bienestar', 'heart', '#c2456b'],
  ['bebe|panal|guarderia|infantil|hijo', 'baby', '#c2456b'],
  ['mascota|perro|gato$|veterinari', 'paw-print', '#8a5a32'],
  ['libro|lectura|papeleria|utiles', 'book-open', '#4b6b8a'],
  [
    'educacion|escuela|colegio|universidad|matricula|curso|clase|academia|estudio',
    'graduation-cap',
    '#4b6b8a',
  ],
  ['familia|padres|mama$|papa$|amigos', 'users', '#6366f1'],
  ['cine|pelicula|teatro', 'film', '#8a5a9b'],
  ['videojuego|juego|gaming|steam|playstation|xbox', 'gamepad-2', '#8a5a9b'],
  ['musica|concierto|spotify', 'music', '#8a5a9b'],
  ['streaming|netflix|youtube|disney|hbo|suscripcion|television|tv$|cable$', 'tv', '#8a5a9b'],
  ['fiesta|celebra|cumple|entretenimiento|ocio|diversion|recreacion', 'party-popper', '#8a5a9b'],
  ['regalo|obsequio|detalle$', 'gift', '#a9507f'],
  ['hotel|hospedaje|hostal|alojamiento', 'hotel', '#2b7c86'],
  ['vacacion|viaje|paseo|turismo|playa|excursion', 'tree-palm', '#2b7c86'],
  ['foto|camara', 'camera', '#8a5a9b'],
  ['evento|boleto|ticket|entrada', 'ticket', '#8a5a9b'],
  ['ropa|vestimenta|calzado|zapato|vestido', 'shirt', '#6366f1'],
  ['electron|tecnolog|computador|laptop|tablet', 'laptop', '#6366f1'],
  ['joya|accesorio|reloj', 'gem', '#6366f1'],
  ['ia$|inteligencia artificial|chatgpt|openai|claude$', 'bot', '#6366f1'],
  ['envio|paquete|paqueteria|courier|encomienda', 'package', '#8a6a1f'],
  ['compra|tienda|centro comercial|shopping|mall$', 'shopping-cart', '#6366f1'],
  ['impuesto|tribut|isr$|isv$', 'percent', '#5b6e86'],
  ['seguro|poliza', 'shield-check', '#5b6e86'],
  ['donacion|caridad|diezmo|ofrenda', 'hand-heart', '#2b7c86'],
  ['iglesia', 'church', '#2b7c86'],
  ['ahorro|alcancia', 'piggy-bank', '#1d7a50'],
  ['inversion|invers', 'trending-up', '#1d7a50'],
  ['efectivo|cajero', 'banknote', '#1d7a50'],
  ['tarjeta', 'credit-card', '#5b6e86'],
  ['banco|comision|prestamo|deuda|credito|cargo bancario', 'landmark', '#5b6e86'],
  ['factura|recibo|servicios', 'receipt', '#5b6e86'],
  ['oficina|negocio|empresa', 'building-2', '#4b6b8a'],
  ['otro|varios|diverso|miscelane|sin categoria', 'ellipsis', '#6b6b6b'],
]

const pattern = (word: string) => {
  const exact = word.endsWith('$')
  const body = exact ? word.slice(0, -1) : word
  return `(?:^|[^a-z0-9])${body}${exact ? '(?:$|[^a-z0-9])' : ''}`
}
let compiled: { match: RegExp; icon: string; color: string; kind?: string }[] | undefined

export function suggestCategory(name: string, kind: string): CategorySuggestion | null {
  const text = foldText(name.trim())
  if (!text) return null
  compiled ??= suggestionRules.map(([words, icon, color, only]) => ({
    match: new RegExp(words.split('|').map(pattern).join('|')),
    icon,
    color,
    kind: only,
  }))
  const rule = compiled.find((r) => (!r.kind || r.kind === kind) && r.match.test(text))
  return rule ? { icon: rule.icon, color: rule.color } : null
}
