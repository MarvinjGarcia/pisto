import { onBeforeUnmount, onMounted, ref, type Ref } from 'vue'

/** Si ya se vio: pasa a cierto la primera vez que asoma al menos una parte (`threshold`) y ahí se queda. */
export function useSeen(target: Ref<HTMLElement | null>, threshold = 0.3) {
  const seen = ref(false)
  let watcher: IntersectionObserver | undefined
  onMounted(() => {
    if (typeof IntersectionObserver === 'undefined') {
      seen.value = true
      return
    }
    watcher = new IntersectionObserver(
      (entries) => {
        if (!entries.some((entry) => entry.isIntersecting)) return
        seen.value = true
        watcher?.disconnect()
      },
      { threshold },
    )
    watcher.observe(target.value!)
  })
  onBeforeUnmount(() => watcher?.disconnect())
  return seen
}
