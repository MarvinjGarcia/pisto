// Lo que la persona ya revisó y dejó como estaba («Otra» a propósito, sin icono propio a propósito): no
// se le vuelve a preguntar. Se recuerda en este navegador, por espacio.
type Topic = 'otherAccounts' | 'plainCategories'
const key = (topic: Topic, workspace: string) => `pisto.${topic}.${workspace}`

export function reviewed(topic: Topic, workspace: string): Set<string> {
  try {
    const list: unknown = JSON.parse(localStorage.getItem(key(topic, workspace)) ?? '[]')
    return new Set(Array.isArray(list) ? list.filter((id) => typeof id === 'string') : [])
  } catch {
    return new Set() // Sin almacenamiento (navegación privada) o con algo que no se entiende.
  }
}
export function addReviewed(topic: Topic, workspace: string, ids: Iterable<string>) {
  const all = new Set([...reviewed(topic, workspace), ...ids])
  try {
    localStorage.setItem(key(topic, workspace), JSON.stringify([...all]))
  } catch {
    /* Es solo una comodidad. */
  }
  return all
}
