<script setup lang="ts">
import { computed, onMounted, onUnmounted, provide, ref } from 'vue'
import {
  LayoutDashboard,
  Wallet,
  Tags,
  ArrowLeftRight,
  FileUp,
  ChartColumn,
  Settings,
} from '@lucide/vue'
import { useRoute } from 'vue-router'
import { getIdentity, type Identity } from '../lib/api'
import { workspaceKey } from '../modules/finance/workspace'
const identity = ref<Identity | null>(null)
const selected = ref('')
const route = useRoute()
const loading = ref(true)
const error = ref('')
const abort = new AbortController()
const workspace = computed(
  () => identity.value?.workspaces.find((w) => w.id === selected.value) ?? null,
)
provide(workspaceKey, workspace)
const links = [
  { to: '/dashboard', label: 'Resumen', icon: LayoutDashboard },
  { to: '/dashboard/accounts', label: 'Cuentas', icon: Wallet },
  { to: '/dashboard/categories', label: 'Categorías', icon: Tags },
  { to: '/dashboard/transactions', label: 'Movimientos', icon: ArrowLeftRight },
  { to: '/dashboard/imports', label: 'Importar respaldo', icon: FileUp },
  { to: '/dashboard/statistics', label: 'Estadísticas', icon: ChartColumn },
  { to: '/dashboard/settings', label: 'Configuración', icon: Settings },
]
async function load() {
  loading.value = true
  error.value = ''
  try {
    identity.value = await getIdentity(abort.signal)
    selected.value =
      identity.value.workspaces.find((w) => w.id === route.query.workspace)?.id ??
      identity.value.workspaces[0]?.id ??
      ''
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar tus espacios.'
  } finally {
    loading.value = false
  }
}
onMounted(load)
onUnmounted(() => abort.abort())
</script>
<template>
  <p v-if="loading" role="status">Cargando tus espacios…</p>
  <div v-else-if="error" class="panel" role="alert">
    <p>{{ error }}</p>
    <button @click="load">Reintentar</button>
  </div>
  <div v-else class="workspace-layout">
    <aside class="workspace-sidebar">
      <p class="eyebrow">Mi espacio</p>
      <label class="workspace-selector"
        >Espacio financiero
        <select v-model="selected" :disabled="!identity?.workspaces.length">
          <option v-for="item in identity?.workspaces" :key="item.id" :value="item.id">
            {{ item.name }} · {{ item.base_currency }}
          </option>
        </select>
      </label>
      <nav class="module-menu" aria-label="Módulos financieros">
        <RouterLink
          v-for="link in links"
          :key="link.to"
          :to="link.to"
          active-class=""
          exact-active-class="module-active"
        >
          <component :is="link.icon" :size="20" aria-hidden="true" />{{ link.label }}
        </RouterLink>
      </nav>
      <p v-if="workspace" class="workspace-caption">
        {{ workspace.role === 'viewer' ? 'Solo lectura' : 'Espacio personal de trabajo' }}
      </p>
    </aside>
    <div class="module-content">
      <RouterView v-if="workspace" :key="workspace.id" />
      <section v-else class="panel">
        <h1>Sin espacios</h1>
        <p>Todavía no tienes un espacio financiero asignado.</p>
      </section>
    </div>
  </div>
</template>
