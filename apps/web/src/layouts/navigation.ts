import type { Component } from 'vue'
import {
  Archive,
  ChartNoAxesColumn,
  CreditCard,
  Layers,
  MailCheck,
  ReceiptText,
  Settings,
  Tags,
  Wallet,
} from '@lucide/vue'
import type { GlyphName } from '../components/layout/NavGlyph.vue'

export interface NavLink {
  to: string
  label: string
  icon: Component
  /** Las secciones del día a día llevan el dibujo de la barra de la app, que se rellena al estar en ella. */
  glyph?: GlyphName
  /** Qué hay dentro, en pocas palabras (hoja «Más»). */
  hint?: string
  /** Solo coincide con la ruta exacta (Billetera no debe quedar activa en las demás). */
  exact?: boolean
  /** Palabras extra para la paleta de comandos. */
  keywords?: string
}

/** Lo que se usa a diario. Los mismos nombres y dibujos que la barra de la app. */
export const dailyLinks: NavLink[] = [
  {
    to: '/dashboard',
    label: 'Billetera',
    icon: Wallet,
    glyph: 'wallet',
    exact: true,
    keywords: 'inicio resumen saldo',
  },
  {
    to: '/dashboard/transactions',
    label: 'Movimientos',
    icon: ReceiptText,
    glyph: 'movements',
    keywords: 'gastos ingresos historial',
  },
  {
    to: '/dashboard/statistics',
    label: 'Estadísticas',
    icon: ChartNoAxesColumn,
    glyph: 'statistics',
    keywords: 'gráficas informe periodo',
  },
]

/** Los avisos del banco: solo para quien puede confirmarlos. En el menú lleva cuántos hay. */
export const inboxLink: NavLink = {
  to: '/dashboard/pending',
  label: 'Por confirmar',
  icon: MailCheck,
  hint: 'Avisos de tus bancos',
  keywords: 'avisos banco correo pendientes confirmar bac kash llave',
}

/** Lo que se configura de vez en cuando. */
export const manageLinks: NavLink[] = [
  {
    to: '/dashboard/accounts',
    label: 'Cuentas',
    icon: CreditCard,
    hint: 'Efectivo, bancos y tarjetas',
    keywords: 'saldos bancos efectivo',
  },
  {
    to: '/dashboard/categories',
    label: 'Categorías',
    icon: Tags,
    hint: 'Nombres, iconos y colores',
    keywords: 'iconos colores',
  },
  {
    to: '/dashboard/spaces',
    label: 'Espacios',
    icon: Layers,
    hint: 'Crear y cambiar',
    keywords: 'crear cambiar espacio activo',
  },
  {
    to: '/dashboard/backups',
    label: 'Respaldos',
    icon: Archive,
    hint: 'Guardar y traer',
    keywords: 'importar exportar copia excel csv archivo mmbackup pisto json',
  },
]

export const settingsLink: NavLink = {
  to: '/dashboard/settings',
  label: 'Configuración',
  icon: Settings,
  hint: 'Perfil, tema y seguridad',
  keywords:
    'perfil nombre zona horaria contraseña sesión ocultar apariencia temporada papel grafito bosque',
}

/** Todo lo que se puede abrir, en el orden del menú. */
export const linksFor = (canWrite: boolean): NavLink[] => [
  ...dailyLinks,
  ...(canWrite ? [inboxLink] : []),
  ...manageLinks,
  settingsLink,
]

export { foldText as fold } from '../lib/search'
