<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import { dailyLinks, inboxLink, manageLinks, settingsLink } from '../../layouts/navigation'
import { useInboxStore } from '../../stores/inbox'
import NavGlyph from './NavGlyph.vue'

// La barra de la app: una isla que flota sobre el contenido y lo deja intuir por detrás. Siempre las
// mismas opciones, con su nombre, y registrar en el centro exacto.
defineProps<{ canWrite: boolean }>()
defineEmits<{ newMovement: []; more: [] }>()
const [home, movements, statistics] = dailyLinks
const route = useRoute()
const inbox = useInboxStore()
/** Lo que vive dentro de «Más» también dice dónde estás. */
const inMore = computed(() =>
  [inboxLink, ...manageLinks, settingsLink].some((link) => route.path.startsWith(link.to)),
)

// Al bajar por una lista la isla se encoge para dejar leer; al subir vuelve a su tamaño.
const compact = ref(false)
let last = 0
function onScroll() {
  const now = window.scrollY
  if (Math.abs(now - last) < 8) return
  compact.value = now > last && now > 80
  last = now
}
onMounted(() => window.addEventListener('scroll', onScroll, { passive: true }))
onUnmounted(() => window.removeEventListener('scroll', onScroll))
</script>

<template>
  <nav class="bottom-bar" aria-label="Menú principal">
    <div class="bottom-island" :class="{ 'is-compact': compact }">
      <RouterLink
        v-for="link in [home!, movements!]"
        :key="link.to"
        :to="link.to"
        class="bottom-item"
        :exact-active-class="link.exact ? 'is-active' : undefined"
        :active-class="link.exact ? undefined : 'is-active'"
      >
        <NavGlyph :name="link.glyph!" />
        <span>{{ link.label }}</span>
      </RouterLink>
      <button
        v-if="canWrite"
        type="button"
        class="bottom-item bottom-add"
        aria-haspopup="dialog"
        @click="$emit('newMovement')"
      >
        <svg viewBox="0 0 24 24" width="26" height="26" aria-hidden="true">
          <circle cx="12" cy="12" r="12" />
          <path d="M12 7v10M7 12h10" />
        </svg>
        <span>Registrar</span>
      </button>
      <RouterLink :to="statistics!.to" class="bottom-item" active-class="is-active">
        <NavGlyph :name="statistics!.glyph!" />
        <span>{{ statistics!.label }}</span>
      </RouterLink>
      <button
        type="button"
        class="bottom-item"
        :class="{ 'is-active': inMore }"
        aria-haspopup="dialog"
        @click="$emit('more')"
      >
        <NavGlyph name="more" />
        <span
          >Más<span v-if="inbox.count" class="visually-hidden"
            >, hay avisos por confirmar</span
          ></span
        >
        <Transition name="nav-count">
          <span v-if="inbox.count" class="nav-count is-dot" />
        </Transition>
      </button>
    </div>
  </nav>
</template>
