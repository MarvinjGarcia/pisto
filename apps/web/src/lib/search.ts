/** Texto sin mayúsculas ni tildes, para comparar al buscar (la API usa la misma regla). */
export const foldText = (text: string) => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '')
