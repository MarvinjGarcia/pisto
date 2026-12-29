<script setup lang="ts">
import {
  computed,
  defineAsyncComponent,
  onMounted,
  onUnmounted,
  ref,
  useTemplateRef,
  watch,
} from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Plus, Search, Shapes } from '@lucide/vue'
import type { CategoryDraft } from '../../../components/CategorySheet.vue'
import CategoryDetail from '../../../components/categories/CategoryDetail.vue'
import CategoryRow from '../../../components/categories/CategoryRow.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import FoldList from '../../../components/ui/FoldList.vue'
import HideBalancesButton from '../../../components/ui/HideBalancesButton.vue'
import HintBanner from '../../../components/ui/HintBanner.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import SplitPage from '../../../components/ui/SplitPage.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import { listAccounts, type Account } from '../../../lib/accounts'
import type { Category, CategoryKind } from '../../../lib/categories'
import { monthName } from '../../../lib/dateRanges'
import { formatAmount } from '../../../lib/money'
import { foldText } from '../../../lib/search'
import { useToastStore } from '../../../stores/toasts'
import { useWorkspace } from '../workspace'
import { useCategories } from './useCategories'

// En qué se va y de dónde viene: cada categoría con lo que lleva este mes, las que más primero, y la que
// se abre (ver `SplitPage`).
const CategorySheet = defineAsyncComponent(() => import('../../../components/CategorySheet.vue'))
const CategoryOrganizer = defineAsyncComponent(
  () => import('../../../components/categories/CategoryOrganizer.vue'),
)

const workspace = useWorkspace()
const route = useRoute()
const router = useRouter()
const toasts = useToastStore()
const { hidden } = useHideBalances()
const abort = new AbortController()
const store = useCategories(workspace)
const { categories, loaded, error, busy, month, monthFailed, pending } = store
const { sheetOpen, editing, saveError, unsure } = store

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const kind = ref<CategoryKind>('expense')
const kinds = computed(() => {
  const total = (of: CategoryKind) =>
    !month.value
      ? undefined
      : hidden.value
        ? '••••'
        : formatAmount(month.value.total(of), month.value.currency)
  return [
    { value: 'expense', label: 'Gastos', detail: total('expense') },
    { value: 'income', label: 'Ingresos', detail: total('income') },
  ] as const
})
const name = computed(() => monthName(store.range.value.from))
const totalsOf = (category: Category) => month.value?.of(category.id, category.kind) ?? []

// ------------------------------------------------------------------ la lista
const byName = (a: Category, b: Category) => a.name.localeCompare(b.name, 'es')
const mine = computed(() => categories.value.filter((c) => c.kind === kind.value).sort(byName))
const open = computed(() => mine.value.filter((c) => !c.archived_at))
const archived = computed(() => mine.value.filter((c) => c.archived_at))
const used = computed(() =>
  open.value
    .filter((c) => totalsOf(c).length)
    .sort((a, b) => {
      const [first, second] = [a, b].map((c) => month.value!.amount(c.id, c.kind)) as [
        bigint,
        bigint,
      ]
      return first === second ? byName(a, b) : first < second ? 1 : -1
    }),
)
/** Lo que se anotó sin categoría: cuenta en el mes, pero no hay nada que abrir. */
const loose = computed(() => month.value?.of(null, kind.value) ?? [])
const idle = computed(() => open.value.filter((c) => !totalsOf(c).length))
const groups = computed(() =>
  [
    { id: 'used', title: `En ${name.value}`, items: used.value, loose: loose.value },
    {
      id: 'idle',
      title: !month.value
        ? ''
        : used.value.length || loose.value.length
          ? `Sin usar en ${name.value}`
          : `Sin movimientos en ${name.value}`,
      items: idle.value,
      loose: [],
    },
  ].filter((group) => group.items.length || group.loose.length),
)
/** Hasta que la persona las abra o las cierre: solo abiertas si no queda ninguna otra. */
const archivedOpen = ref<boolean | null>(null)
const showArchived = computed({
  get: () => archivedOpen.value ?? !open.value.length,
  set: (value) => (archivedOpen.value = value),
})
watch(kind, () => (archivedOpen.value = null))

// ------------------------------------------------------------------ buscar
const search = ref('')
const query = computed(() => search.value.trim())
/** En todas a la vez: las de los dos tipos y las archivadas. */
const results = computed(() => {
  const words = foldText(query.value).split(/\s+/)
  const found = categories.value
    .filter((c) => words.every((word) => foldText(c.name).includes(word)))
    .sort(byName)
  return [
    { title: 'Gastos', items: found.filter((c) => !c.archived_at && c.kind === 'expense') },
    { title: 'Ingresos', items: found.filter((c) => !c.archived_at && c.kind === 'income') },
    { title: 'Archivadas', items: found.filter((c) => c.archived_at) },
  ].filter((group) => group.items.length)
})
const wanted = computed(() => query.value.charAt(0).toUpperCase() + query.value.slice(1))

// ------------------------------------------------------------------ la que está abierta
const split = useTemplateRef<{ select: (category: Category) => void }>('split')
const first = computed(() => used.value[0] ?? idle.value[0] ?? archived.value[0])
/** Cambiar de tipo suelta la elegida: al lado queda la primera de las que se ven. */
function setKind(value: CategoryKind) {
  kind.value = value
  if (route.params.id) void router.replace('/dashboard/categories')
}
watch(
  [() => route.params.id, loaded],
  () => {
    const chosen = categories.value.find((c) => c.id === route.params.id)
    if (chosen) kind.value = chosen.kind
  },
  { immediate: true },
)

const accounts = ref(new Map<string, Account>())
async function loadAccounts() {
  if (!workspace.value) return
  try {
    const list = await listAccounts(workspace.value.id, abort.signal, 'all')
    accounts.value = new Map(list.map((account) => [account.id, account]))
  } catch {
    /* Sin ellas los movimientos salen sin el nombre de su cuenta. */
  }
}
const byId = computed(() => new Map(categories.value.map((category) => [category.id, category])))
const detailProps = computed(() => ({
  workspaceId: workspace.value?.id ?? '',
  categories: byId.value,
  accounts: accounts.value,
  month: month.value,
  before: store.before.value,
  monthFailed: monthFailed.value,
  range: store.range.value,
  phrase: store.phrase.value,
  canWrite: canWrite.value,
  hidden: hidden.value,
  busy: busy.value,
}))

// ------------------------------------------------------------------ crear, recuperar y organizar
const newName = ref('')
function create(named = '') {
  newName.value = named
  store.openSheet(null)
}
async function onSave(draft: CategoryDraft) {
  const creating = !editing.value
  const saved = await store.save(draft)
  if (!saved || !creating) return
  search.value = ''
  kind.value = saved.kind
  split.value?.select(saved)
}
/** La archivada que ya se llamaba así, en vez de crear otra igual. */
async function onTwin(category: Category) {
  const saved = await store.setArchived(category, false)
  if (!saved) return
  sheetOpen.value = false
  search.value = ''
  split.value?.select(saved)
}
const organizing = ref(false)
function onOrganized(applied: number) {
  organizing.value = false
  if (applied)
    toasts.info(
      applied === 1 ? 'Se actualizó 1 categoría.' : `Se actualizaron ${applied} categorías.`,
    )
}

// Las hojas se cargan la primera vez que hacen falta, y se quedan para poder cerrarse con su movimiento.
const sheetUsed = ref(false)
const organizerUsed = ref(false)
watch(sheetOpen, () => (sheetUsed.value = true))
watch(organizing, () => (organizerUsed.value = true))

onMounted(() => {
  void loadAccounts()
  void store.load()
})
onUnmounted(() => abort.abort())
</script>

<template>
  <SplitPage
    ref="split"
    base="/dashboard/categories"
    :items="categories"
    :first="loaded ? first : undefined"
    :ready="loaded"
  >
    <template #list="{ current, select }">
      <header class="page-head">
        <div>
          <h1>Categorías</h1>
          <p v-if="workspace" class="muted">
            {{ workspace.name }}{{ canWrite ? '' : ' · Solo lectura' }}
          </p>
        </div>
        <div class="head-actions">
          <HideBalancesButton v-if="loaded && categories.length" />
          <button
            v-if="canWrite && loaded && categories.length"
            type="button"
            class="btn btn-primary"
            :disabled="busy"
            @click="create()"
          >
            <Plus :size="18" aria-hidden="true" /> Nueva categoría
          </button>
        </div>
      </header>

      <div v-if="error" class="notice-error" role="alert">
        <p>{{ error }}</p>
        <button type="button" class="btn btn-outline btn-small" @click="store.load()">
          Reintentar
        </button>
      </div>

      <div
        v-if="!loaded && !error"
        class="skeleton-list"
        role="status"
        aria-label="Cargando categorías"
      >
        <div v-for="n in 6" :key="n" class="skeleton-row" aria-hidden="true">
          <span class="skeleton" style="width: 40px; height: 40px" />
          <span class="skeleton-lines">
            <span class="skeleton" :style="{ width: `${90 + n * 14}px`, height: '14px' }" />
          </span>
          <span class="skeleton" style="width: 76px; height: 14px" />
        </div>
      </div>

      <EmptyState
        v-else-if="loaded && !categories.length"
        title="Aún no tienes categorías"
        message="Las categorías te dicen en qué gastas y de dónde viene tu dinero: comida, transporte, salario…"
      >
        <button v-if="canWrite" type="button" class="btn btn-primary" @click="create()">
          Crear mi primera categoría
        </button>
      </EmptyState>

      <template v-else-if="loaded">
        <div v-if="categories.length > 8" class="search-field">
          <Search :size="18" aria-hidden="true" />
          <label class="visually-hidden" for="category-search">Buscar categoría</label>
          <input
            id="category-search"
            v-model="search"
            type="search"
            placeholder="Buscar categoría"
            autocomplete="off"
          />
        </div>

        <template v-if="query">
          <EmptyState
            v-if="!results.length"
            compact
            :title="`No hay ninguna con «${query}»`"
            message="Tampoco entre las archivadas."
          >
            <button v-if="canWrite" type="button" class="btn btn-primary" @click="create(wanted)">
              Crear «{{ wanted }}»
            </button>
          </EmptyState>
          <section v-for="group in results" :key="group.title" class="list-group">
            <h2>{{ group.title }}</h2>
            <ul class="account-list">
              <li v-for="category in group.items" :key="category.id">
                <CategoryRow
                  :data-item="category.id"
                  :category="category"
                  :totals="totalsOf(category)"
                  :hidden="hidden"
                  :current="current === category.id"
                  @open="select(category)"
                />
              </li>
            </ul>
          </section>
        </template>

        <template v-else>
          <SegmentedControl
            class="has-details"
            :model-value="kind"
            :options="kinds"
            label="Tipo de categoría"
            name="category-filter"
            @update:model-value="setKind"
          />
          <p v-if="monthFailed && !month" class="muted" role="alert">
            No pudimos cargar lo de este mes.
            <button type="button" class="link-button" @click="store.loadMonth()">Reintentar</button>
          </p>
          <HintBanner
            v-if="canWrite && pending.length"
            :icon="Shapes"
            :title="
              pending.length === 1
                ? '1 categoría sin icono propio'
                : `${pending.length} categorías sin icono propio`
            "
            message="Te proponemos uno según su nombre."
            @open="organizing = true"
          >
            <button
              type="button"
              class="link-button"
              @click="store.keepPlain(pending.map((c) => c.id))"
            >
              {{ pending.length === 1 ? 'Dejarla así' : 'Dejarlas así' }}
            </button>
          </HintBanner>

          <p v-if="!open.length">
            {{
              archived.length
                ? 'Las que tienes están archivadas.'
                : `No tienes categorías de ${kind === 'income' ? 'ingresos' : 'gastos'}.`
            }}
          </p>
          <section v-for="group in groups" :key="`${kind}-${group.id}`" class="list-group">
            <h2 v-if="group.title">{{ group.title }}</h2>
            <TransitionGroup name="row" tag="ul" class="account-list">
              <li v-for="category in group.items" :key="category.id">
                <CategoryRow
                  :data-item="category.id"
                  :category="category"
                  :totals="totalsOf(category)"
                  :hidden="hidden"
                  :current="current === category.id"
                  @open="select(category)"
                />
              </li>
              <li v-if="group.loose.length" key="loose">
                <CategoryRow :totals="group.loose" :hidden="hidden" />
              </li>
            </TransitionGroup>
          </section>

          <FoldList
            v-if="archived.length"
            v-model:open="showArchived"
            :label="archived.length === 1 ? '1 archivada' : `${archived.length} archivadas`"
            ><li v-for="category in archived" :key="category.id">
              <CategoryRow
                :data-item="category.id"
                :category="category"
                :totals="totalsOf(category)"
                :hidden="hidden"
                :current="current === category.id"
                @open="select(category)"
              /></li
          ></FoldList>
        </template>
      </template>
    </template>
    <template #detail="{ item, alone }">
      <CategoryDetail
        v-if="workspace"
        :alone="alone"
        v-bind="detailProps"
        :category="item"
        @edit="store.openSheet(item)"
        @archive="store.setArchived(item, true)"
        @restore="store.setArchived(item, false)"
        @retry="store.loadMonth()"
      />
    </template>
    <CategorySheet
      v-if="workspace && sheetUsed"
      :open="sheetOpen"
      :category="editing"
      :initial-kind="kind"
      :initial-name="newName"
      :existing="categories"
      :busy="busy"
      :unsure="unsure"
      :error="saveError"
      @update:open="(value: boolean) => (sheetOpen = value)"
      @save="onSave"
      @restore="onTwin"
    />
    <CategoryOrganizer
      v-if="workspace && organizerUsed"
      :open="organizing"
      :workspace-id="workspace.id"
      :categories="pending"
      @update:open="(value: boolean) => (organizing = value)"
      @saved="store.put"
      @done="onOrganized"
    />
  </SplitPage>
</template>
