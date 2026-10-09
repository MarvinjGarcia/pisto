<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { Plus, Pencil } from '@lucide/vue'
import {
  listCategories,
  createCategory,
  updateCategory,
  type Category,
  type CategoryChanges,
  type CategoryKind,
} from '../lib/categories'
import type { Identity } from '../lib/api'
import CategoryForm from './CategoryForm.vue'
import CategoryIcon from './CategoryIcon.vue'

const props = defineProps<{ workspace: Identity['workspaces'][number] }>()
const categories = ref<Category[]>([])
const loading = ref(true),
  loaded = ref(false),
  saving = ref(false),
  formOpen = ref(false)
const error = ref(''),
  message = ref(''),
  operationId = ref('')
const editing = ref<Category | null>(null)
const filter = ref<'all' | CategoryKind>('all')
const filters = { all: 'Todas', expense: 'Gastos', income: 'Ingresos' } as const
const abort = new AbortController()
const canWrite = computed(() => ['owner', 'admin', 'member'].includes(props.workspace.role))
const visible = computed(() =>
  categories.value
    .filter((category) => filter.value === 'all' || category.kind === filter.value)
    .sort((a, b) => a.name.localeCompare(b.name, 'es')),
)

async function load() {
  loading.value = true
  error.value = ''
  try {
    categories.value = await listCategories(props.workspace.id, abort.signal)
    loaded.value = true
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las categorías.'
  } finally {
    loading.value = false
  }
}
function open(category: Category | null) {
  editing.value = category
  operationId.value = crypto.randomUUID()
  error.value = ''
  message.value = ''
  formOpen.value = true
}
function cancel() {
  formOpen.value = false
  error.value = ''
}
async function save(data: CategoryChanges & { kind: CategoryKind }) {
  if (saving.value) return
  saving.value = true
  error.value = ''
  try {
    const changes = { name: data.name, color: data.color, icon: data.icon }
    const saved = editing.value
      ? await updateCategory(props.workspace.id, editing.value.id, changes, abort.signal)
      : await createCategory(
          props.workspace.id,
          { ...data, operationId: operationId.value },
          abort.signal,
        )
    const index = categories.value.findIndex((category) => category.id === saved.id)
    if (index < 0) categories.value.push(saved)
    else categories.value[index] = saved
    filter.value = 'all'
    message.value = editing.value ? 'Categoría actualizada.' : 'Categoría creada.'
    formOpen.value = false
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos guardar la categoría.'
  } finally {
    saving.value = false
  }
}
onMounted(load)
onUnmounted(() => abort.abort())
</script>
<template>
  <section class="accounts-section" :aria-label="`Categorías de ${workspace.name}`">
    <div class="section-heading">
      <h2>{{ workspace.name }} · Categorías</h2>
      <button v-if="canWrite && loaded && !formOpen" type="button" @click="open(null)">
        <Plus :size="18" aria-hidden="true" />Nueva categoría
      </button>
    </div>
    <p v-if="loading" role="status">Cargando categorías…</p>
    <div v-if="error" class="form-error" role="alert">
      <p>{{ error }}</p>
      <button v-if="!formOpen" type="button" :disabled="loading" @click="load">Reintentar</button>
    </div>
    <p v-if="message" role="status">{{ message }}</p>
    <CategoryForm
      v-if="formOpen"
      :key="editing?.id ?? operationId"
      :category="editing"
      :busy="saving"
      @save="save"
      @cancel="cancel"
    />
    <template v-if="loaded">
      <div class="category-filters" role="group" aria-label="Filtrar categorías por tipo">
        <button
          v-for="(label, value) in filters"
          :key="value"
          type="button"
          class="secondary-button"
          :aria-pressed="filter === value"
          @click="filter = value"
        >
          {{ label }}
        </button>
      </div>
      <p v-if="!categories.length">
        Aún no tienes categorías. Crea las que uses para tus gastos e ingresos.
      </p>
      <p v-else-if="!visible.length">No hay categorías de este tipo.</p>
      <ul v-else class="account-list">
        <li v-for="category in visible" :key="category.id" class="account-card category-card">
          <CategoryIcon :icon="category.icon" :color="category.color" />
          <div class="account-detail">
            <h3>{{ category.name }}</h3>
            <small>{{ category.kind === 'expense' ? 'Gasto' : 'Ingreso' }}</small>
          </div>
          <button
            v-if="canWrite"
            type="button"
            class="secondary-button"
            :disabled="formOpen || saving"
            :aria-label="`Editar categoría ${category.name}`"
            @click="open(category)"
          >
            <Pencil :size="18" aria-hidden="true" />Editar
          </button>
        </li>
      </ul>
    </template>
    <p v-if="!canWrite" class="form-hint">Tienes acceso de lectura a estas categorías.</p>
  </section>
</template>
