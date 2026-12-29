/** Texto sin mayúsculas ni tildes, para comparar al buscar (la API usa la misma regla). */
export const foldText = (text: string) => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')

/** Si alguna palabra del texto (ya sin tildes) empieza así. */
export const hasWord = (text: string, words: readonly string[]) =>
  words.some((word) => new RegExp(`(^|[^a-z0-9])${word}`).test(text))
