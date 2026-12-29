<script setup lang="ts">
import { computed, onUnmounted, ref, shallowRef, watch } from 'vue'
import {
  Archive,
  ArchiveRestore,
  ArrowLeft,
  ArrowLeftRight,
  ChartNoAxesColumn,
  List,
  Pencil,
  Plus,
} from '@lucide/vue'
import { useRouter } from 'vue-router'
import { useHideBalances } from '../../composables/useHideBalances'
import { useMovementDetail } from '../../composables/useMovementDetail'
import type { Account } from '../../lib/accounts'
import { moneyShare } from '../../lib/accountRules'
import { accountKindStyle } from '../../lib/accountStyle'
import type { Category } from '../../lib/categories'
import { apiDate, formatDay } from '../../lib/format'
import { formatAmount } from '../../lib/money'
import { groupByDay } from '../../lib/movementView'
import { dateBoundary, listMovements, type Movement } from '../../lib/transactions'
import { flowIn, type MoneyFlow } from '../../lib/wallet'
import { useUiStore } from '../../stores/ui'
import MovementDetail from '../MovementDetail.vue'
import DayCard from '../movements/DayCard.vue'
import RowMenu from '../ui/RowMenu.vue'
import AccountCard from '../wallet/AccountCard.vue'

// Una cuenta por dentro: su tarjeta, lo que se puede hacer con ella, lo que entró y salió este mes y sus
// últimos movimientos. Al lado de la lista si hay ancho; si no, en su propia pantalla (`alone`).
const props = defineProps<{
  workspaceId: string
  account: Account
  accounts: Account[]
  categories: Map<string, Category>
  canWrite: boolean
  hidden: boolean
  busy: boolean
  alone?: boolean
}>()
const emit = defineEmits<{ edit: []; archive: []; restore: [] }>()
const ui = useUiStore()
const router = useRouter()
const limit = 20

const month = () => {
  const now = new Date()
  return new Date(now.getFullYear(), now.getMonth(), 1)
}
/** «dic»: el mes, corto. */
const shortMonth = computed(() => formatDay(month()).replace(/^\d+\s/, ''))

const items = shallowRef<Movement[] | null>(null)
const total = ref(0)
const flow = shallowRef<MoneyFlow | null>(null)
const failed = ref(false)
let abort = new AbortController()

async function load() {
  abort.abort()
  const { signal } = (abort = new AbortController())
  const { workspaceId, account } = props
  failed.value = false
  const [page, sums] = await Promise.allSettled([
    listMovements(workspaceId, { limit, accountId: account.id }, signal),
    listMovements(
      workspaceId,
      {
        limit: 1,
        accountId: account.id,
        from: dateBoundary(apiDate(month())),
        includeCancelled: false,
      },
      signal,
    ),
  ])
  if (signal.aborted) return
  if (page.status === 'fulfilled') {
    items.value = page.value.items
    total.value = page.value.total
  }
  if (sums.status === 'fulfilled') flow.value = flowIn(sums.value.summary, account.currency)
  // Si ya se veían, se quedan.
  failed.value = page.status === 'rejected' && !items.value
}
watch(() => [props.account.id, ui.dataVersion], load, { immediate: true })
onUnmounted(() => abort.abort())

const days = computed(() => groupByDay(items.value ?? []))
/** Al último día pueden faltarle movimientos: su neto sería otro. */
const complete = (index: number) =>
  index < days.value.length - 1 || (items.value?.length ?? 0) >= total.value
const accountById = computed(() => new Map(props.accounts.map((a) => [a.id, a])))

const note = computed(() => {
  const share = props.hidden ? null : moneyShare(props.account, props.accounts)
  return [
    props.account.kind === 'other' ? '' : accountKindStyle(props.account.kind).short,
    share === null ? '' : `${share} % de todo tu dinero`,
  ]
    .filter(Boolean)
    .join(' · ')
})
const active = computed(() => props.canWrite && !props.account.archived_at)
/** Se puede transferir si hay otra cuenta abierta en la misma moneda. */
const canTransfer = computed(() =>
  props.accounts.some(
    (a) => a.id !== props.account.id && !a.archived_at && a.currency === props.account.currency,
  ),
)
const movements = computed(() => ({
  path: '/dashboard/transactions',
  query: { accountId: props.account.id },
}))
const { amountsHidden } = useHideBalances()
const flowHidden = computed(() => props.hidden || amountsHidden.value)
const money = (value: bigint) =>
  flowHidden.value ? '••••' : formatAmount(value, props.account.currency, { signed: value > 0n })

const menu = computed(() => [
  { id: 'edit', label: 'Editar cuenta', icon: Pencil },
  { id: 'archive', label: 'Archivar cuenta', icon: Archive },
])
const onMenu = (id: string) => (id === 'edit' ? emit('edit') : emit('archive'))

const {
  detail,
  busy: movementBusy,
  correct,
  repeat,
  cancel,
  restore,
} = useMovementDetail(() => props.workspaceId)
</script>

<template>
  <section class="detail" :aria-label="account.name">
    <header class="detail-head">
      <RouterLink v-if="alone" to="/dashboard/accounts" class="icon-button" aria-label="Cuentas">
        <ArrowLeft :size="22" aria-hidden="true" />
      </RouterLink>
      <component :is="alone ? 'h1' : 'h2'" tabindex="-1">{{ account.name }}</component>
      <RowMenu
        v-if="active"
        :label="`Acciones de ${account.name}`"
        :items="menu"
        :disabled="busy"
        @select="onMenu"
      />
    </header>

    <div class="detail-card">
      <AccountCard :account="account" :hidden="hidden" :note="note" fixed />
    </div>

    <div v-if="account.archived_at" class="detail-archived">
      <span class="pill">Archivada</span>
      <button
        v-if="canWrite"
        type="button"
        class="btn btn-primary btn-small"
        :disabled="busy"
        @click="emit('restore')"
      >
        <ArchiveRestore :size="17" aria-hidden="true" /> Restaurar cuenta
      </button>
    </div>

    <div class="detail-actions">
      <button
        v-if="active"
        type="button"
        @click="ui.startMovement({ kind: 'expense', accountId: account.id })"
      >
        <span><Plus :size="22" aria-hidden="true" /></span> Registrar
      </button>
      <button
        v-if="active && canTransfer"
        type="button"
        @click="ui.startMovement({ kind: 'transfer', accountId: account.id })"
      >
        <span><ArrowLeftRight :size="22" aria-hidden="true" /></span> Transferir
      </button>
      <button v-if="active" type="button" :disabled="busy" @click="emit('edit')">
        <span><Pencil :size="21" aria-hidden="true" /></span> Editar
      </button>
      <RouterLink :to="{ path: '/dashboard/statistics', query: { accountId: account.id } }">
        <span><ChartNoAxesColumn :size="22" aria-hidden="true" /></span> Análisis
      </RouterLink>
      <RouterLink v-if="!active" :to="movements">
        <span><List :size="22" aria-hidden="true" /></span> Movimientos
      </RouterLink>
    </div>

    <dl v-if="flow" class="detail-flow">
      <div>
        <dt>Entró en {{ shortMonth }}.</dt>
        <dd class="tabular" :class="{ 'is-income': flow.income > 0n && !flowHidden }">
          {{ money(flow.income) }}
        </dd>
      </div>
      <div>
        <dt>Salió en {{ shortMonth }}.</dt>
        <dd class="tabular">{{ money(-flow.expense) }}</dd>
      </div>
    </dl>
    <div v-else-if="!items" class="detail-flow" aria-hidden="true">
      <span v-for="n in 2" :key="n" class="skeleton" style="height: 44px" />
    </div>

    <div class="card-line">
      <component :is="alone ? 'h2' : 'h3'" class="detail-title">Movimientos</component>
      <RouterLink v-if="items?.length" class="small" :to="movements">Ver todos</RouterLink>
    </div>
    <p v-if="failed" class="card-line muted" role="alert">
      No pudimos cargar los movimientos.
      <button type="button" class="link-button" @click="load">Reintentar</button>
    </p>
    <div v-else-if="!items" class="skeleton-list" role="status" aria-label="Cargando movimientos">
      <div v-for="n in 3" :key="n" class="skeleton-row" aria-hidden="true">
        <span class="skeleton" style="width: 40px; height: 40px" />
        <span class="skeleton-lines">
          <span class="skeleton" :style="{ width: `${90 + n * 20}px`, height: '14px' }" />
          <span class="skeleton" style="width: 70px; height: 10px" />
        </span>
        <span class="skeleton" style="width: 72px; height: 14px" />
      </div>
    </div>
    <p v-else-if="!items.length" class="muted">Esta cuenta aún no tiene movimientos.</p>
    <div v-else class="day-stack">
      <DayCard
        v-for="(group, index) in days"
        :key="group.day.getTime()"
        :group="group"
        :complete="complete(index)"
        :categories="categories"
        :accounts="accountById"
        without-account
        :hidden="hidden"
        @open="(movement) => (detail = movement)"
      />
    </div>

    <MovementDetail
      :movement="detail"
      :category="detail?.category_id ? categories.get(detail.category_id) : undefined"
      :accounts="accountById"
      :can-write="canWrite"
      :workspace-id="workspaceId"
      :busy="movementBusy"
      @close="detail = null"
      @correct="detail && correct(detail)"
      @repeat="detail && repeat(detail)"
      @cancel="detail && cancel(detail)"
      @restore="detail && restore(detail)"
      @filter="(query) => router.push({ path: '/dashboard/transactions', query })"
    />
  </section>
</template>
