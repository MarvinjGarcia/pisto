/**
 * Icons a category may use, as plain identifiers (lucide names, so the web can
 * draw the same ones). This is the only allow-list: the database just checks the
 * identifier format and clients fall back to `tag` for names they do not know.
 *
 * The mobile app keeps its own Spanish labels and icon glyphs; a test there
 * compares its identifiers with this file, so the two cannot drift apart.
 */
export const categoryIcons = [
  // General
  'tag',
  'star',
  'ellipsis',
  // Comida y bebida
  'utensils',
  'coffee',
  'hamburger',
  'pizza',
  'drumstick',
  'sandwich',
  'beer',
  'apple',
  'cake',
  'donut',
  'ice-cream-cone',
  // Compras
  'shopping-cart',
  'shopping-bag',
  'shirt',
  'smartphone',
  'laptop',
  'tv',
  'bot',
  'gem',
  'package',
  // Transporte
  'car',
  'fuel',
  'bus',
  'train-front',
  'plane',
  'bike',
  'car-taxi-front',
  'square-parking',
  // Hogar y servicios
  'house',
  'sofa',
  'bed',
  'lightbulb',
  'droplets',
  'zap',
  'wifi',
  'wrench',
  'hammer',
  'spray-can',
  'flame',
  // Salud y bienestar
  'heart',
  'pill',
  'stethoscope',
  'toothbrush',
  'dumbbell',
  'sparkles',
  'scissors',
  // Familia y educación
  'baby',
  'paw-print',
  'graduation-cap',
  'book-open',
  'users',
  // Ocio
  'gamepad-2',
  'film',
  'music',
  'party-popper',
  'gift',
  'tree-palm',
  'camera',
  'ticket',
  'hotel',
  // Trabajo y dinero
  'briefcase-business',
  'banknote',
  'wallet',
  'credit-card',
  'piggy-bank',
  'landmark',
  'receipt',
  'trending-up',
  'hand-heart',
  'percent',
  'shield-check',
  'building-2',
  'handshake',
  'church',
] as const;

export type CategoryIcon = (typeof categoryIcons)[number];
