<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import { Archive, ArchiveRestore, Pencil, Plus } from '@lucide/vue'
import {
  createCategory,
  listCategories,
  setCategoryArchived,
  updateCategory,
  type Category,
  type CategoryKind,
} from '../../../lib/categories'
import { useConfirm } from '../../../stores/confirm'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import CategoryDot from '../../../components/CategoryDot.vue'
import CategorySheet, { type CategoryDraft } from '../../../components/CategorySheet.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import RowMenu from '../../../components/ui/RowMenu.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const ui = useUiStore()
const toasts = useToastStore()
const confirm = useConfirm()
const abort = new AbortController()

const categories = ref<Category[]>([])
const loading = ref(true)
const loaded = ref(false)
const error = ref('')
const kind = ref<CategoryKind>('expense')
const showArchived = ref(false)
const sheetOpen = ref(false)
const editing = ref<Category | null>(null)
const saving = ref(false)
const saveError = ref('')
/** Identifica el intento de crear: si la respuesta es dudosa, reintentar no duplica la categoría. */
let operationId = crypto.randomUUID()

const kinds = [
  { value: 'expense', label: 'Gastos' },
  { value: 'income', label: 'Ingresos' },
] as const
const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const ofKind = computed(() => categories.value.filter((c) => c.kind === kind.value))
const archivedCount = computed(() => ofKind.value.filter((c) => c.archived_at).length)
const shown = computed(() =>
  ofKind.value
    .filter((c) => (showArchived.value ? !!c.archived_at : !c.archived_at))
    .sort((a, b) => a.name.localeCompare(b.name, 'es')),
)
const menuItems = (category: Category) => [
  ...(category.archived_at ? [] : [{ id: 'edit', label: 'Editar', icon: Pencil }]),
  category.archived_at
    ? { id: 'restore', label: 'Restaurar', icon: ArchiveRestore }
    : { id: 'archive', label: 'Archivar', icon: Archive },
]

/** `silent`: actualización en segundo plano; si falla se conserva lo que ya se ve. */
async function load(silent = false) {
  if (!workspace.value) return
  if (!silent) {
    loading.value = true
    error.value = ''
  }
  try {
    categories.value = await listCategories(workspace.value.id, abort.signal, 'all')
    loaded.value = true
    error.value = ''
  } catch (cause) {
    if (!abort.signal.aborted && !(silent && loaded.value))
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las categorías.'
  } finally {
    loading.value = false
  }
}

function openSheet(category: Category | null) {
  if (!canWrite.value || saving.value || category?.archived_at) return
  editing.value = category
  operationId = crypto.randomUUID()
  saveError.value = ''
  sheetOpen.value = true
}

async function save(data: CategoryDraft) {
  if (saving.value || !workspace.value) return
  saving.value = true
  saveError.value = ''
  try {
    const wasEditing = editing.value
    const saved = wasEditing
      ? await updateCategory(
          workspace.value.id,
          wasEditing.id,
          { name: data.name, color: data.color, icon: data.icon },
          abort.signal,
        )
      : await createCategory(workspace.value.id, { ...data, operationId }, abort.signal)
    categories.value = categories.value.some((c) => c.id === saved.id)
      ? categories.value.map((c) => (c.id === saved.id ? saved : c))
      : [...categories.value, saved]
    kind.value = saved.kind
    showArchived.value = false
    sheetOpen.value = false
    toasts.info(wasEditing ? 'Categoría actualizada.' : 'Categoría creada.')
    ui.notifyChanged()
  } catch (cause) {
    if (!abort.signal.aborted)
      saveError.value =
        cause instanceof Error ? cause.message : 'No pudimos guardar la categoría. Reintenta.'
  } finally {
    saving.value = false
  }
}

async function setArchived(category: Category, archive: boolean) {
  if (saving.value || !workspace.value || !canWrite.value) return
  saving.value = true
  try {
    const saved = await setCategoryArchived(workspace.value.id, category.id, archive, abort.signal)
    categories.value = categories.value.map((c) => (c.id === saved.id ? saved : c))
    if (archive)
      toasts.info('Categoría archivada.', {
        actionLabel: 'Deshacer',
        onAction: () => void setArchived(saved, false),
      })
    else toasts.info('Categoría restaurada.')
    ui.notifyChanged()
  } catch (cause) {
    toasts.error(
      cause instanceof Error ? cause.message : 'No pudimos cambiar el estado de la categoría.',
    )
  } finally {
    saving.value = false
  }
}

async function onMenu(category: Category, id: string) {
  if (id === 'edit') return openSheet(category)
  if (id === 'restore') return void setArchived(category, false)
  const ok = await confirm({
    title: `¿Archivar «${category.name}»?`,
    message:
      'El historial se conserva, pero dejará de ofrecerse en los movimientos nuevos. Puedes restaurarla cuando quieras.',
    confirmLabel: 'Archivar',
    tone: 'danger',
  })
  if (ok) await setArchived(category, true)
}

onMounted(() => void load())
onUnmounted(() => abort.abort())
watch(
  () => ui.dataVersion,
  () => void load(true),
)
</script>

<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Categorías</h1>
        <p v-if="workspace" class="muted">{{ workspace.name }}</p>
      </div>
      <button
        v-if="canWrite && loaded"
        type="button"
        class="btn btn-primary"
        :disabled="saving"
        @click="openSheet(null)"
      >
        <Plus :size="18" aria-hidden="true" /> Nueva categoría
      </button>
    </header>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button type="button" class="btn btn-outline btn-small" @click="load()">Reintentar</button>
    </div>

    <div
      v-if="loading && !loaded"
      class="skeleton-list"
      role="status"
      aria-label="Cargando categorías"
    >
      <div v-for="n in 4" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton" :style="{ width: `${100 + n * 24}px`, height: '14px' }" />
      </div>
    </div>

    <template v-else-if="loaded">
      <div v-if="categories.length" class="chip-row filter-row">
        <SegmentedControl
          v-model="kind"
          :options="kinds"
          label="Tipo de categoría"
          name="category-filter"
        />
        <button
          v-if="archivedCount || showArchived"
          type="button"
          class="chip"
          :class="{ 'is-selected': showArchived }"
          :aria-pressed="showArchived"
          @click="showArchived = !showArchived"
        >
          Archivadas · {{ archivedCount }}
        </button>
      </div>

      <EmptyState
        v-if="!categories.length"
        title="Crea tu primera categoría"
        message="Las categorías dicen en qué gastas y de dónde viene tu dinero: alimentación, transporte, salario…"
      >
        <button v-if="canWrite" type="button" class="btn btn-primary" @click="openSheet(null)">
          Crear mi primera categoría
        </button>
      </EmptyState>
      <EmptyState
        v-else-if="!shown.length"
        compact
        :title="
          showArchived
            ? 'No hay categorías archivadas de este tipo'
            : `Aún no tienes categorías de ${kind === 'expense' ? 'gasto' : 'ingreso'}`
        "
        message="Archivar conserva el historial; la categoría deja de ofrecerse en los movimientos nuevos."
      />

      <ul v-else class="category-grid">
        <li v-for="category in shown" :key="category.id" class="category-tile">
          <component
            :is="canWrite && !category.archived_at ? 'button' : 'div'"
            class="tile-main"
            :class="{ 'is-archived': category.archived_at }"
            v-bind="canWrite && !category.archived_at ? { type: 'button' } : {}"
            @click="canWrite && !category.archived_at && openSheet(category)"
          >
            <CategoryDot :icon="category.icon" :color="category.color" />
            <span class="movement-text">
              <span class="movement-title">{{ category.name }}</span>
              <span v-if="category.archived_at" class="movement-sub">Archivada</span>
            </span>
          </component>
          <RowMenu
            v-if="canWrite"
            :label="`Acciones de ${category.name}`"
            :items="menuItems(category)"
            :disabled="saving"
            @select="(id) => onMenu(category, id)"
          />
        </li>
      </ul>
      <p v-if="!canWrite" class="muted small">Tienes acceso de lectura a estas categorías.</p>
    </template>

    <CategorySheet
      v-model:open="sheetOpen"
      :category="editing"
      :initial-kind="kind"
      :busy="saving"
      :error="saveError"
      @save="save"
    />
  </section>
</template>
