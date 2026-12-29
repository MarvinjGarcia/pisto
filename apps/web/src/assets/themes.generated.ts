// GENERADO por tools/design-tokens/build.mjs desde design/tokens.json. No editar a mano.

export interface PreviewColors {
  bg: string
  surface: string
  line: string
  text: string
  textMuted: string
  income: string
  action: string
  onAction: string
}
export interface AccentColors {
  action: string
  onAction: string
}
export interface PistoTheme {
  id: string
  name: string
  description: string
  light: PreviewColors
  dark: PreviewColors
}
/** Una temporada con fechas fijas (mes y día; pueden cruzar el año) o que va con la Pascua. */
export type PistoSeason = {
  id: string
  name: string
  description: string
  light: AccentColors
  dark: AccentColors
} & (
  | { from: readonly [number, number]; to: readonly [number, number]; easter?: undefined }
  | { easter: { before: number; after: number } }
)

export const defaultTheme = 'papel'

export const themes: readonly PistoTheme[] = [
  {
    id: 'papel',
    name: 'Papel',
    description: 'Papel claro y tinta cálida, con caléndula solo para actuar.',
    light: { bg: '#F6F3EE', surface: '#FFFFFF', line: '#E7E1D6', text: '#2A2724', textMuted: '#6B655C', income: '#1F7A44', action: '#F2B33D', onAction: '#2A2724' },
    dark: { bg: '#16140F', surface: '#22201B', line: '#3A362F', text: '#F3EEE4', textMuted: '#ADA597', income: '#6FD39A', action: '#F5B94A', onAction: '#2A2724' },
  },
  {
    id: 'grafito',
    name: 'Grafito',
    description: 'Grises fríos y azul acero: sobrio, de oficina.',
    light: { bg: '#F2F3F5', surface: '#FFFFFF', line: '#D3D8DF', text: '#16191E', textMuted: '#4D5562', income: '#157347', action: '#4C8DFF', onAction: '#0E1116' },
    dark: { bg: '#0F1114', surface: '#171A1F', line: '#2E333A', text: '#EDEFF2', textMuted: '#A8AFBA', income: '#4FC38A', action: '#6EA3FF', onAction: '#0E1116' },
  },
  {
    id: 'bosque',
    name: 'Bosque',
    description: 'Verde profundo y salvia, con cobre para actuar.',
    light: { bg: '#EEF2EC', surface: '#FAFCF8', line: '#CCD7C7', text: '#13201A', textMuted: '#45574B', income: '#1B6E45', action: '#C9773B', onAction: '#13201A' },
    dark: { bg: '#0E1612', surface: '#16201B', line: '#2C3A33', text: '#E8EFE9', textMuted: '#A9B8AE', income: '#5CC793', action: '#E08A4C', onAction: '#13201A' },
  },
]

export const seasons: readonly PistoSeason[] = [
  {
    id: 'patrio',
    name: 'Septiembre patrio',
    description: 'Azul turquesa, como la bandera.',
    from: [9, 1],
    to: [9, 30],
    light: { action: '#22B8D6', onAction: '#0B1A1F' },
    dark: { action: '#3CC7E2', onAction: '#0B1A1F' },
  },
  {
    id: 'navidad',
    name: 'Navidad',
    description: 'Dorado para actuar y verde pino en los enlaces.',
    from: [12, 1],
    to: [1, 6],
    light: { action: '#E2B341', onAction: '#16120A' },
    dark: { action: '#EDC35A', onAction: '#16120A' },
  },
  {
    id: 'verano',
    name: 'Semana Santa y verano',
    description: 'Coral de atardecer y arena.',
    easter: { before: 14, after: 7 },
    light: { action: '#FF8A6B', onAction: '#1F120D' },
    dark: { action: '#FF9A7E', onAction: '#1F120D' },
  },
]
