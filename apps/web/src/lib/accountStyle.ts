// Cómo se ve cada tipo de cuenta: nombre, icono y color. Los mismos colores que la app móvil
// (`account_style.dart`); el tipo desconocido se muestra como «Otra».
import type { Component } from 'vue'
import { Banknote, CreditCard, Landmark, Users, Wallet } from '@lucide/vue'
import { categoryIcon } from './categoryIcons'
import type { AccountKind } from './accounts'

export interface AccountKindStyle {
  label: string
  /** Etiqueta corta para los controles segmentados. */
  short: string
  icon: Component
  color: string
}

export const accountKindStyles: Record<AccountKind, AccountKindStyle> = {
  cash: { label: 'Efectivo', short: 'Efectivo', icon: Banknote, color: '#1d7a50' },
  bank: { label: 'Cuenta bancaria', short: 'Banco', icon: Landmark, color: '#2f6fb3' },
  cooperative: { label: 'Cooperativa', short: 'Cooperativa', icon: Users, color: '#2b7c86' },
  credit: { label: 'Tarjeta de crédito', short: 'Tarjeta', icon: CreditCard, color: '#8a5a9b' },
  other: { label: 'Otra', short: 'Otra', icon: Wallet, color: '#6b6b6b' },
}

export const accountKindStyle = (kind: string | null | undefined): AccountKindStyle =>
  accountKindStyles[kind as AccountKind] ?? accountKindStyles.other

export const accountDisplayColor = (
  kind: string | null | undefined,
  color?: string | null,
): string => (/^#[0-9a-f]{6}$/i.test(color ?? '') ? color! : accountKindStyle(kind).color)

export const accountDisplayIcon = (kind: string | null | undefined, icon?: string | null) =>
  icon ? categoryIcon(icon).component : accountKindStyle(kind).icon
