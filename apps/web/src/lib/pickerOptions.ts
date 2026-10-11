// Listas para los selectores con búsqueda de Configuración: zonas horarias y monedas. Se arman con
// `Intl` (sin descargar listas) y solo cuando se abre el selector por primera vez.
import { foldText } from './search'

export interface PickerOption {
  value: string
  /** Lo que se ve en la lista. */
  label: string
  /** Segunda línea (región y hora, nombre de la moneda). */
  detail: string
  /** Lo que se muestra en el campo cuando está elegida. */
  display: string
  /** Texto, sin tildes ni mayúsculas, sobre el que se busca. */
  search: string
}

const regions: Record<string, string> = {
  America: 'América',
  Europe: 'Europa',
  Asia: 'Asia',
  Africa: 'África',
  Pacific: 'Pacífico',
  Atlantic: 'Atlántico',
  Indian: 'Índico',
  Australia: 'Australia',
  Antarctica: 'Antártida',
  Arctic: 'Ártico',
  Etc: 'UTC',
}

/** `Intl.supportedValuesOf` (no todos los navegadores lo tienen): la lista o `null`. */
function supported(key: 'timeZone' | 'currency'): string[] | null {
  const intl = Intl as unknown as { supportedValuesOf?: (key: string) => string[] }
  try {
    return intl.supportedValuesOf?.(key) ?? null
  } catch {
    return null
  }
}

const fallbackZones = [
  'America/Tegucigalpa',
  'America/Guatemala',
  'America/El_Salvador',
  'America/Managua',
  'America/Costa_Rica',
  'America/Panama',
  'America/Mexico_City',
  'America/Bogota',
  'America/New_York',
  'America/Chicago',
  'America/Los_Angeles',
  'Europe/Madrid',
  'UTC',
]

/** «UTC−06:00» para una zona, o vacío si el navegador no sabe decirlo. */
function offsetOf(zone: string, at: Date): string {
  try {
    const part = new Intl.DateTimeFormat('en', { timeZone: zone, timeZoneName: 'longOffset' })
      .formatToParts(at)
      .find((p) => p.type === 'timeZoneName')?.value
    if (!part) return ''
    return part === 'GMT' ? 'UTC' : part.replace('GMT', 'UTC').replace('-', '−')
  } catch {
    return ''
  }
}

function longName(zone: string, at: Date): string {
  try {
    return (
      new Intl.DateTimeFormat('es', { timeZone: zone, timeZoneName: 'long' })
        .formatToParts(at)
        .find((p) => p.type === 'timeZoneName')?.value ?? ''
    )
  } catch {
    return ''
  }
}

let zones: PickerOption[] | undefined
/** Todas las zonas IANA que conoce el navegador; la que ya tiene la persona se añade si falta. */
export function timezoneOptions(current = '', at = new Date()): PickerOption[] {
  if (!zones) {
    const ids = new Set<string>(supported('timeZone') ?? fallbackZones)
    ids.add('UTC')
    zones = [...ids].map((id) => {
      const [region = '', ...rest] = id.split('/')
      const city = (rest.pop() ?? region).replace(/_/g, ' ')
      const offset = offsetOf(id, at)
      const place = id.includes('/') ? (regions[region] ?? region) : ''
      const detail = [place, offset].filter(Boolean).join(' · ')
      return {
        value: id,
        label: city,
        detail,
        display: offset ? `${city} (${offset})` : city,
        search: foldText(`${id} ${city} ${place} ${longName(id, at)}`),
      }
    })
    zones.sort((a, b) => a.label.localeCompare(b.label, 'es'))
  }
  if (current && !zones.some((z) => z.value === current))
    return [
      { value: current, label: current, detail: '', display: current, search: foldText(current) },
      ...zones,
    ]
  return zones
}

const commonCurrencies = ['HNL', 'USD', 'EUR']
const fallbackCurrencies = [...commonCurrencies, 'GTQ', 'NIO', 'CRC', 'PAB', 'MXN', 'COP', 'CAD']

let currencies: PickerOption[] | undefined
/** Monedas ISO 4217 con su nombre en español; lempira, dólar y euro van primero. */
export function currencyOptions(current = ''): PickerOption[] {
  if (!currencies) {
    const codes = supported('currency') ?? fallbackCurrencies
    const names = (() => {
      try {
        return new Intl.DisplayNames(['es'], { type: 'currency' })
      } catch {
        return null
      }
    })()
    const rank = (code: string) => {
      const index = commonCurrencies.indexOf(code)
      return index < 0 ? commonCurrencies.length : index
    }
    currencies = [...new Set([...commonCurrencies, ...codes])]
      .sort((a, b) => rank(a) - rank(b) || a.localeCompare(b))
      .map((code) => {
        const name = names?.of(code) ?? ''
        const capital = name ? name.charAt(0).toUpperCase() + name.slice(1) : ''
        return {
          value: code,
          label: code,
          detail: capital,
          display: capital ? `${code} · ${capital}` : code,
          search: foldText(`${code} ${name}`),
        }
      })
  }
  if (current && !currencies.some((c) => c.value === current))
    return [
      { value: current, label: current, detail: '', display: current, search: foldText(current) },
      ...currencies,
    ]
  return currencies
}

/** Opciones que coinciden con lo escrito (todas las palabras, sin tildes ni mayúsculas). */
export function filterOptions(options: PickerOption[], query: string): PickerOption[] {
  const words = foldText(query).split(/\s+/).filter(Boolean)
  if (!words.length) return options
  return options.filter((option) => words.every((word) => option.search.includes(word)))
}
