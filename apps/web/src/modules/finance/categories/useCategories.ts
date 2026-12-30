import { computed, onUnmounted, ref, shallowRef, watch, type ComputedRef } from 'vue'
import type { CategoryDraft } from '../../../components/CategorySheet.vue'
import { maybeCreated, wasRejected } from '../../../lib/api'
import {
  createCategory,
  listCategories,
  setCategoryArchived,
  updateCategory,
  type Category,
} from '../../../lib/categories'
import { categoryMonth, needsIcon, type CategoryMonth } from '../../../lib/categoryRules'
import { merchantOfCategory } from '../../../lib/merchants'
import { apiDate } from '../../../lib/format'
import { addReviewed, reviewed } from '../../../lib/reviewed'
import { getStatistics } from '../../../lib/statistics'
import { comparisonFor, currentPeriod, rangeOf, type StatsRange } from '../../../lib/statsPeriods'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import type { Workspace } from '../workspace'

/** Lo que se espera a las cifras del mes: enseñar la lista antes la cambiaría de orden al llegar. */
const patience = 3000

/** Las categorías del espacio, lo que lleva cada una este mes y lo que se puede hacer con ellas. */
export function useCategories(workspace: ComputedRef<Workspace | null>) {
  const ui = useUiStore()
  const toasts = useToastStore()
  const abort = new AbortController()

  const categories = shallowRef<Category[]>([])
  const listed = ref(false)
  const error = ref('')
  const busy = ref(false)

  // ---------------------------------------------------------------- el mes
  const month = shallowRef<CategoryMonth | null>(null)
  /** El mes pasado hasta el mismo día, para comparar. */
  const before = shallowRef<CategoryMonth | null>(null)
  const monthFailed = ref(false)
  const settled = ref(false)
  const range = ref<StatsRange>(rangeOf(currentPeriod('month')))
  const phrase = ref('')
  let monthRequest = 0

  async function read({ from, to }: StatsRange) {
    const { id, base_currency } = workspace.value!
    const report = await getStatistics(
      id,
      { from: apiDate(from), to: apiDate(to), granularity: 'month' },
      abort.signal,
    )
    return categoryMonth(report, base_currency)
  }
  async function loadMonth() {
    if (!workspace.value) return
    const request = ++monthRequest
    const period = currentPeriod('month')
    const comparison = comparisonFor(period)
    range.value = rangeOf(period)
    phrase.value = comparison.phrase
    const past = read(comparison.toDate).catch(() => null)
    try {
      const now = await read(range.value)
      if (request !== monthRequest) return
      month.value = now
      monthFailed.value = false
    } catch {
      if (abort.signal.aborted || request !== monthRequest) return
      monthFailed.value = true // La lista sirve igual; se dice que faltan las cifras.
    } finally {
      settled.value = true
    }
    const then = await past
    if (request === monthRequest && then) before.value = then
  }

  // ---------------------------------------------------------------- la lista
  /** Las que se dejaron sin icono a propósito: no se vuelve a proponer uno. */
  const plain = ref(reviewed('plainCategories', workspace.value?.id ?? ''))
  const pending = computed(() =>
    categories.value.filter(
      (c) => !c.archived_at && needsIcon(c) && !merchantOfCategory(c) && !plain.value.has(c.id),
    ),
  )
  function keepPlain(ids: string[]) {
    if (workspace.value) plain.value = addReviewed('plainCategories', workspace.value.id, ids)
  }
  let reads = 0
  function put(saved: Category) {
    reads++ // Una lista pedida antes traería la de antes.
    const known = categories.value.some((c) => c.id === saved.id)
    categories.value = known
      ? categories.value.map((c) => (c.id === saved.id ? saved : c))
      : [...categories.value, saved]
  }
  /** `silent`: en segundo plano; si falla se conserva lo que ya se ve. */
  async function loadList(silent: boolean) {
    if (!workspace.value) return
    if (!silent) error.value = ''
    const request = ++reads
    try {
      const list = await listCategories(workspace.value.id, abort.signal, 'all')
      if (request !== reads) return
      categories.value = list
      listed.value = true
      error.value = ''
    } catch (cause) {
      if (!abort.signal.aborted && !(silent && listed.value))
        error.value = cause instanceof Error ? cause.message : 'No pudimos cargar las categorías.'
    }
  }
  let timer: ReturnType<typeof setTimeout> | undefined
  function load(silent = false) {
    if (!silent && !settled.value) {
      clearTimeout(timer)
      timer = setTimeout(() => (settled.value = true), patience)
    }
    return Promise.all([loadList(silent), loadMonth()])
  }

  // ---------------------------------------------------------------- crear y editar
  const sheetOpen = ref(false)
  const editing = ref<Category | null>(null)
  const saveError = ref('')
  /** Se pidió crearla y no llegó respuesta: solo se puede repetir lo mismo, que no la duplica. */
  const unsure = ref(false)
  let operationId = ''

  function openSheet(category: Category | null) {
    if (busy.value || category?.archived_at) return
    editing.value = category
    operationId = crypto.randomUUID()
    unsure.value = false
    saveError.value = ''
    sheetOpen.value = true
  }
  async function save({ kind, ...changes }: CategoryDraft): Promise<Category | null> {
    if (busy.value || !workspace.value) return null
    const category = editing.value
    const ws = workspace.value.id
    busy.value = true
    saveError.value = ''
    try {
      const saved = category
        ? await updateCategory(ws, category.id, changes, abort.signal)
        : await createCategory(ws, { ...changes, kind, operationId }, abort.signal)
      put(saved)
      // Quien la deja sin icono lo ha visto: no se le vuelve a proponer.
      if (needsIcon(saved)) keepPlain([saved.id])
      sheetOpen.value = false
      toasts.info(category ? 'Categoría guardada.' : 'Categoría creada.')
      ui.notifyChanged()
      return saved
    } catch (cause) {
      if (abort.signal.aborted) return null
      const rejected = wasRejected(cause)
      unsure.value = !category && maybeCreated(cause, unsure.value)
      saveError.value = rejected
        ? (cause as Error).message
        : category
          ? 'No pudimos confirmarlo. Revisa tu conexión e inténtalo de nuevo.'
          : 'No sabemos si llegó a crearse. Si reintentas con los mismos datos, no se duplica.'
      return null
    } finally {
      busy.value = false
    }
  }

  // ---------------------------------------------------------------- archivar
  /** Sin preguntar: no se pierde nada y se deshace desde el aviso. */
  async function setArchived(category: Category, archived: boolean): Promise<Category | null> {
    if (busy.value || !workspace.value) return null
    busy.value = true
    try {
      const saved = await setCategoryArchived(
        workspace.value.id,
        category.id,
        archived,
        abort.signal,
      )
      put(saved)
      if (archived)
        toasts.info(`«${saved.name}» archivada.`, {
          actionLabel: 'Deshacer',
          onAction: () => void setArchived(saved, false),
        })
      else toasts.info(`«${saved.name}» restaurada.`)
      return saved
    } catch (cause) {
      if (!abort.signal.aborted)
        toasts.error(
          cause instanceof Error
            ? cause.message
            : `No pudimos ${archived ? 'archivarla' : 'restaurarla'}. Inténtalo de nuevo.`,
        )
      return null
    } finally {
      busy.value = false
      // Aunque fallara: el servidor pudo archivarla.
      ui.notifyChanged()
    }
  }

  watch(
    () => ui.dataVersion,
    () => void load(true),
  )
  onUnmounted(() => {
    abort.abort()
    clearTimeout(timer)
  })
  return {
    categories,
    loaded: computed(() => listed.value && settled.value),
    error,
    busy,
    month,
    before,
    monthFailed,
    range,
    phrase,
    pending,
    keepPlain,
    put,
    load,
    loadMonth,
    sheetOpen,
    editing,
    saveError,
    unsure,
    openSheet,
    save,
    setArchived,
  }
}
