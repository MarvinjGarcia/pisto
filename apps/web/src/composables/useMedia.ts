import { onScopeDispose, ref } from 'vue'

/** Si la pantalla cumple una condición («(min-width: 1080px)»), al día mientras cambia. */
export function useMedia(query: string) {
  const media = typeof window === 'undefined' ? undefined : window.matchMedia?.(query)
  const matches = ref(!!media?.matches)
  const update = () => (matches.value = !!media?.matches)
  media?.addEventListener?.('change', update)
  onScopeDispose(() => media?.removeEventListener?.('change', update))
  return matches
}
