// Cómo se ve cada tipo de cuenta: nombre, icono y color. Los mismos colores que la app móvil
// (`account_style.dart`); el tipo desconocido se muestra como «Otra».
import type { Component } from 'vue'
import { Banknote, CreditCard, Landmark, Users, Wallet } from '@lucide/vue'
import { categoryIcon } from './categoryIcons'
import type { PaletteColor } from './categoryPalette'
import type { Account, AccountKind } from './accounts'

export interface AccountKindStyle {
  label: string
  /** Etiqueta corta para los controles segmentados. */
  short: string
  icon: Component
  /** El mismo icono, por su nombre en el catálogo: con el que nace una cuenta de este tipo. */
  iconId: string
  color: string
}

export const accountKindStyles: Record<AccountKind, AccountKindStyle> = {
  cash: {
    label: 'Efectivo',
    short: 'Efectivo',
    icon: Banknote,
    iconId: 'banknote',
    color: '#2e7d4f',
  },
  bank: {
    label: 'Cuenta bancaria',
    short: 'Banco',
    icon: Landmark,
    iconId: 'landmark',
    color: '#1f3fa0',
  },
  cooperative: {
    label: 'Cooperativa',
    short: 'Cooperativa',
    icon: Users,
    iconId: 'users',
    color: '#0f6e73',
  },
  credit: {
    label: 'Tarjeta de crédito',
    short: 'Tarjeta',
    icon: CreditCard,
    iconId: 'credit-card',
    color: '#2e3038',
  },
  other: { label: 'Otra', short: 'Otra', icon: Wallet, iconId: 'wallet', color: '#6a3fc4' },
}

export const accountKindStyle = (kind: string | null | undefined): AccountKindStyle =>
  accountKindStyles[kind as AccountKind] ?? accountKindStyles.other

export const accountDisplayColor = (
  kind: string | null | undefined,
  color?: string | null,
): string => (/^#[0-9a-f]{6}$/i.test(color ?? '') ? color! : accountKindStyle(kind).color)

export const accountDisplayIcon = (kind: string | null | undefined, icon?: string | null) =>
  icon ? categoryIcon(icon).component : accountKindStyle(kind).icon

/** Los colores de tarjeta del diseño: todos llevan el texto blanco con buen contraste. */
export const cardPalette: readonly PaletteColor[] = [
  { hex: '#1f3fa0', name: 'Atlántico' },
  { hex: '#6a3fc4', name: 'Violeta' },
  { hex: '#2e7d4f', name: 'Bosque' },
  { hex: '#2e3038', name: 'Grafito' },
  { hex: '#b5532e', name: 'Terracota' },
  { hex: '#0f6e73', name: 'Petróleo' },
  { hex: '#8e2f5a', name: 'Ciruela' },
  { hex: '#8a6a12', name: 'Bronce' },
]

/** Los fondos de una tarjeta, con el nombre que se enseña. */
export const cardDesigns = {
  plain: 'Liso',
  gradient: 'Degradado',
  rings: 'Anillos',
  waves: 'Ondas',
  diagonal: 'Diagonal',
  dots: 'Puntos',
  grid: 'Cuadrícula',
  topo: 'Topográfico',
  stripes: 'Rayas',
  mesh: 'Malla',
  monogram: 'Monograma',
} as const
export type CardDesign = keyof typeof cardDesigns

const luminance = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map((at) => {
    const value = parseInt(hex.slice(at, at + 2), 16) / 255
    return value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
  }) as [number, number, number]
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}
const darker = (hex: string) =>
  `#${[1, 3, 5]
    .map((at) =>
      Math.round(parseInt(hex.slice(at, at + 2), 16) * 0.74)
        .toString(16)
        .padStart(2, '0'),
    )
    .join('')}`

export interface CardPaint {
  base: string
  end: string
  /** Blanco o negro: el que más se lee sobre los dos colores. */
  ink: string
}

/** Con qué se pinta la tarjeta de una cuenta: su color y, si lleva degradado, hasta dónde llega. */
export function accountCardPaint(account: Pick<Account, 'kind' | 'color' | 'card_design'>) {
  const base = accountDisplayColor(account.kind, account.color)
  const end = account.card_design === 'gradient' ? darker(base) : base
  const ink = 1.05 / (luminance(base) + 0.05) >= (luminance(end) + 0.05) / 0.05 ? '#fff' : '#000'
  return { base, end, ink } satisfies CardPaint
}

/**
 * Cómo se llama el saldo de una cuenta en su tarjeta, y la cifra que va debajo. Una tarjeta de
 * crédito en negativo es dinero que debes; una cuenta que no suma lo dice ahí mismo, para que el total
 * cuadre. Con los saldos ocultos tampoco se dice que hay una deuda.
 */
export function accountBalance(account: Account, hidden = false) {
  const balance = BigInt(account.balance_minor)
  const debt = account.kind === 'credit' && balance < 0n && !hidden
  const label = debt
    ? account.include_in_total
      ? 'Debes'
      : 'Debes, aparte de tu total'
    : account.include_in_total
      ? 'Saldo disponible'
      : 'Saldo, aparte de tu total'
  return { label, amount: debt ? -balance : balance }
}
