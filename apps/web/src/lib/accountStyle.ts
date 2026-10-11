// Cómo se ve cada tipo de cuenta: nombre, icono y color. Los mismos colores que la app móvil
// (`account_style.dart`); el tipo desconocido se muestra como «Otra».
import type { Component } from 'vue'
import { Banknote, CreditCard, Landmark, Wallet } from '@lucide/vue'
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
  credit: { label: 'Tarjeta de crédito', short: 'Tarjeta', icon: CreditCard, color: '#8a5a9b' },
  other: { label: 'Otra', short: 'Otra', icon: Wallet, color: '#6b6b6b' },
}

export const accountKindStyle = (kind: string | null | undefined): AccountKindStyle =>
  accountKindStyles[kind as AccountKind] ?? accountKindStyles.other
