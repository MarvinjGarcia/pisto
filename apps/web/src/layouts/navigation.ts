import type { Component } from 'vue'
import {
  ArrowLeftRight,
  ChartColumn,
  FileUp,
  House,
  Settings,
  Tags,
  Wallet,
  Layers,
} from '@lucide/vue'

export interface NavLink {
  to: string
  label: string
  icon: Component
  /** Solo coincide con la ruta exacta (Inicio no debe quedar activo en las demás). */
  exact?: boolean
  /** Palabras extra para la paleta de comandos. */
  keywords?: string
}

/** Lo que se usa a diario. */
export const dailyLinks: NavLink[] = [
  { to: '/dashboard', label: 'Inicio', icon: House, exact: true, keywords: 'resumen saldo' },
  {
    to: '/dashboard/transactions',
    label: 'Movimientos',
    icon: ArrowLeftRight,
    keywords: 'gastos ingresos historial',
  },
  {
    to: '/dashboard/statistics',
    label: 'Estadísticas',
    icon: ChartColumn,
    keywords: 'gráficas informe periodo',
  },
]

/** Lo que se configura de vez en cuando. */
export const manageLinks: NavLink[] = [
  {
    to: '/dashboard/spaces',
    label: 'Espacios',
    icon: Layers,
    keywords: 'crear cambiar espacio activo',
  },
  { to: '/dashboard/accounts', label: 'Cuentas', icon: Wallet, keywords: 'saldos bancos efectivo' },
  { to: '/dashboard/categories', label: 'Categorías', icon: Tags, keywords: 'iconos colores' },
  {
    to: '/dashboard/backups',
    label: 'Respaldos',
    icon: FileUp,
    keywords: 'importar exportar archivo mmbackup pisto json',
  },
]

export const settingsLink: NavLink = {
  to: '/dashboard/settings',
  label: 'Configuración',
  icon: Settings,
  keywords: 'perfil zona horaria moneda tema',
}

export const allLinks: NavLink[] = [...dailyLinks, ...manageLinks, settingsLink]

export { foldText as fold } from '../lib/search'
