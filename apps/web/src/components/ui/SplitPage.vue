<script setup lang="ts" generic="T extends { id: string }">
import { computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useMedia } from '../../composables/useMedia'

// Una lista y lo que se abre de ella (Cuentas, Categorías). Con ancho de sobra, lo elegido va al lado; en
// pantallas angostas ocupa su propia pantalla. Cuál está abierta va en la dirección («/…/accounts/<id>»).
// Las filas llevan `data-item` con su id: al volver, el foco regresa a la que se abrió.
const props = defineProps<{
  /** La dirección de la lista. */
  base: string
  items: T[]
  /** La que se abre al lado mientras no se elija otra. */
  first?: T
  ready: boolean
}>()
defineSlots<{
  list(props: { current: string | undefined; select: (item: T) => void }): unknown
  detail(props: { item: T; alone: boolean }): unknown
  /** Las hojas de la pantalla. */
  default(): unknown
}>()

const route = useRoute()
const router = useRouter()
const wide = useMedia('(min-width: 1080px)')
const chosen = computed(() => {
  const id = String(route.params.id ?? '')
  return id ? props.items.find((item) => item.id === id) : undefined
})
/** Con ancho siempre hay una abierta: la elegida o la primera. */
const beside = computed(() => (wide.value ? (chosen.value ?? props.first) : undefined))
const alone = computed(() => !wide.value && !!chosen.value)

let listScroll = 0
let lastOpened = ''
function select(item: T) {
  if (!wide.value) listScroll = window.scrollY
  lastOpened = item.id
  const to = { path: `${props.base}/${item.id}` }
  // Al lado de la lista, pasar de una a otra no llena el historial.
  void (wide.value && chosen.value ? router.replace(to) : router.push(to))
}
/** Al entrar en una se empieza arriba; al volver, donde se estaba y en la que se abrió. */
function onEnter(page: Element) {
  window.scrollTo(0, alone.value ? 0 : listScroll)
  page
    .querySelector<HTMLElement>(alone.value ? 'h1' : `[data-item="${lastOpened}"]`)
    ?.focus({ preventScroll: true })
}
watch([() => route.params.id, () => props.ready], () => {
  // Una que ya no existe (o de otro espacio) lleva a la lista.
  if (props.ready && route.params.id && !chosen.value) void router.replace(props.base)
})
defineExpose({ select })
</script>

<template>
  <section class="page split" :class="{ 'is-wide': beside }">
    <Transition :name="alone ? 'split-in' : 'split-out'" mode="out-in" @enter="onEnter">
      <div v-if="!alone" key="list" class="page split-list">
        <slot name="list" :current="beside?.id" :select="select" />
      </div>
      <div v-else-if="chosen" key="detail">
        <slot name="detail" :item="chosen" :alone="true" />
      </div>
    </Transition>
    <div v-if="beside" class="split-panel">
      <Transition name="split-panel" mode="out-in">
        <div :key="beside.id">
          <slot name="detail" :item="beside" :alone="false" />
        </div>
      </Transition>
    </div>
    <slot />
  </section>
</template>
