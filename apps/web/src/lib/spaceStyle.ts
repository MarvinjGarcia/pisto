// El color y el icono de cada espacio, para reconocerlo de un vistazo. Lo elegido se guarda en este
// navegador; lo demás sale del nombre y del orden, con las mismas reglas que la app (`space_style.dart`).
import { ref } from 'vue'
import { cardPalette } from './accountStyle'
import { foldText, hasWord } from './search'

/** Lo que eligió la persona; lo que falta se propone. */
export interface SpaceStyle {
  icon?: string
  color?: string
}

/** En qué orden se reparten los colores: los primeros, bien distintos entre sí. */
const order = [0, 2, 4, 1, 5, 6, 7, 3]
const words: Record<string, string[]> = {
  plane: ['viaj', 'vacacion', 'tour'],
  'briefcase-business': [
    'negocio',
    'trabajo',
    'empresa',
    'oficina',
    'emprend',
    'freelance',
    'tienda',
  ],
  house: ['casa', 'hogar', 'apart', 'alquiler'],
  users: ['familia', 'pareja', 'compartid', 'amig', 'nosotros'],
  'graduation-cap': ['estudi', 'universidad', 'colegio', 'escuela'],
  'party-popper': ['boda', 'fiesta', 'evento', 'cumple'],
  'piggy-bank': ['ahorro'],
  church: ['iglesia'],
  wallet: ['personal', 'mio', 'mis '],
}
/** El icono que sugiere el nombre; sin ninguno, el de «espacio». */
export function suggestSpaceIcon(name: string): string | undefined {
  const text = foldText(name.trim())
  return Object.keys(words).find((icon) => hasWord(text, words[icon]!))
}
/** El color que le toca por su lugar en la lista; al que se crea, el siguiente. */
export const spaceColor = (index: number) => cardPalette[order[index % order.length]!]!.hex

const key = 'pisto.spaceStyles'
function read(): Record<string, SpaceStyle> {
  try {
    return JSON.parse(localStorage.getItem(key) ?? '{}') ?? {}
  } catch {
    return {} // Sin almacenamiento, o con algo raro dentro: lo propuesto.
  }
}
const chosen = ref(read())

export function useSpaceStyles() {
  return {
    chosen: (id?: string): SpaceStyle => (id && chosen.value[id]) || {},
    look: (space: { id: string; name: string }, spaces: readonly { id: string }[]) => {
      const { icon, color } = chosen.value[space.id] ?? {}
      return {
        icon: icon ?? suggestSpaceIcon(space.name),
        color: color ?? spaceColor(spaces.findIndex((other) => other.id === space.id)),
      }
    },
    save(id: string, style: SpaceStyle) {
      chosen.value = { ...chosen.value, [id]: style }
      try {
        localStorage.setItem(key, JSON.stringify(chosen.value))
      } catch {
        /* Se conserva en memoria. */
      }
    },
  }
}
