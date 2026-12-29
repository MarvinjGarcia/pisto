<script setup lang="ts">
import { ref, shallowRef, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Check, Pencil, Plus } from '@lucide/vue'
import SpaceMark from '../../../components/SpaceMark.vue'
import { useSpaceStyles } from '../../../lib/spaceStyle'
import { useToastStore } from '../../../stores/toasts'
import type { Workspace } from '../workspace'
import { roleLabel, useWorkspaceManager } from './manager'
import SpaceSheet from './SpaceSheet.vue'

// Los espacios: tocar uno lo usa y su lápiz lo edita. En el teléfono son una lista; con sitio, fichas.
const manager = useWorkspaceManager()
const styles = useSpaceStyles()
const toasts = useToastStore()
const route = useRoute()
const router = useRouter()

const open = ref(false)
const edited = shallowRef<Workspace>()
function edit(space?: Workspace) {
  edited.value = space
  open.value = true
}
// «Crear espacio», en el selector de arriba, llega con `?create=1`.
watch(
  () => route.query.create,
  (create) => {
    if (create !== '1') return
    const query = { ...route.query }
    delete query.create
    void router.replace({ query })
    edit()
  },
  { immediate: true },
)

/** «Propietario» no dice nada: casi siempre lo eres. Lo demás, sí. */
const detail = (space: Workspace) =>
  [
    space.base_currency,
    space.role === 'owner' ? '' : roleLabel(space.role),
    space.id === manager.active.value ? 'En uso' : '',
  ]
    .filter(Boolean)
    .join(' · ')

async function onSaved(space: Workspace, created: boolean) {
  toasts.info(created ? `Ya estás en «${space.name}».` : 'Espacio guardado.')
  try {
    await manager.refresh(created ? space.id : undefined)
  } catch {
    toasts.error('Se guardó, pero no pudimos actualizar la lista. Recarga la página.')
  }
}
</script>

<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Espacios</h1>
        <p class="muted">Cada uno lleva sus propias cuentas, categorías y movimientos.</p>
      </div>
      <button class="btn btn-primary" :disabled="manager.busy.value" @click="edit()">
        <Plus :size="18" aria-hidden="true" /> Nuevo espacio
      </button>
    </header>

    <ul class="space-list">
      <li v-for="space in manager.spaces.value" :key="space.id">
        <button
          type="button"
          class="space-row"
          :aria-current="space.id === manager.active.value || undefined"
          :disabled="manager.busy.value"
          @click="manager.select(space.id)"
        >
          <SpaceMark :look="styles.look(space, manager.spaces.value)" :size="44" />
          <span class="action-text">
            <strong>{{ space.name }}</strong>
            <small>{{ detail(space) }}</small>
          </span>
          <Check v-if="space.id === manager.active.value" :size="20" aria-hidden="true" />
        </button>
        <button
          type="button"
          class="icon-button"
          :aria-label="`Editar ${space.name}`"
          :disabled="manager.busy.value"
          @click="edit(space)"
        >
          <Pencil :size="18" aria-hidden="true" />
        </button>
      </li>
    </ul>
    <p v-if="manager.spaces.value.length < 2" class="muted">
      Con otro espacio separas las cuentas de tu negocio, tu casa o un viaje.
    </p>

    <SpaceSheet v-model:open="open" :space="edited" @saved="onSaved" />
  </section>
</template>

<style scoped>
.space-list {
  margin: 0;
  padding: 0;
  overflow: clip;
  border-radius: var(--radius-lg);
  background: var(--color-surface);
  list-style: none;
}
.space-list > li {
  display: flex;
  align-items: center;
  padding-right: 0.5rem;
}
.space-list > li + li {
  border-top: 1px solid var(--color-border);
}
.space-row {
  display: flex;
  flex: 1;
  align-items: center;
  gap: 0.9rem;
  min-width: 0;
  min-height: 72px;
  padding: 0.75rem 0.5rem 0.75rem 1rem;
  border: 0;
  border-radius: var(--radius-lg);
  background: transparent;
  color: inherit;
  text-align: left;
}
.space-row:focus-visible {
  outline-offset: -3px;
}
.space-row[aria-current] strong {
  font-weight: 800;
}
.space-row strong {
  overflow-wrap: anywhere;
}
.space-row > svg {
  flex: none;
}
@media (min-width: 700px) {
  .space-list {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(290px, 1fr));
    gap: 0.75rem;
    overflow: visible;
    background: none;
  }
  .space-list > li {
    border: 0;
    border-radius: var(--radius-lg);
    background: var(--color-surface);
  }
  .space-list > li:has([aria-current]) {
    box-shadow: inset 0 0 0 2px var(--color-text);
  }
}
@media (hover: hover) {
  .space-list > li:has(.space-row:hover:not(:disabled)) {
    background: var(--color-surface-muted);
  }
}
</style>
