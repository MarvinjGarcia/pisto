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
import { Plus, Shapes } from '@lucide/vue'
import AccountDetail from '../../../components/accounts/AccountDetail.vue'
import AccountRow from '../../../components/accounts/AccountRow.vue'
import type { AccountDraft } from '../../../components/AccountSheet.vue'
import BalanceFigure from '../../../components/ui/BalanceFigure.vue'
import EmptyState from '../../../components/ui/EmptyState.vue'
import FoldList from '../../../components/ui/FoldList.vue'
import HideBalancesButton from '../../../components/ui/HideBalancesButton.vue'
import HintBanner from '../../../components/ui/HintBanner.vue'
import SplitPage from '../../../components/ui/SplitPage.vue'
import { useHideBalances } from '../../../composables/useHideBalances'
import { accountTotals, moneyTotal } from '../../../lib/accountRules'
import type { Account } from '../../../lib/accounts'
import { listCategories, type Category } from '../../../lib/categories'
import { formatAmount } from '../../../lib/money'
import { useToastStore } from '../../../stores/toasts'
import { useWorkspace } from '../workspace'
import { useAccounts } from './useAccounts'

// Tus cuentas y cuánto suman, y la que se abre (ver `SplitPage`).
const AccountSheet = defineAsyncComponent(() => import('../../../components/AccountSheet.vue'))
const AccountClassifier = defineAsyncComponent(
  () => import('../../../components/accounts/AccountClassifier.vue'),
)

const workspace = useWorkspace()
const route = useRoute()
const router = useRouter()
const toasts = useToastStore()
const { hidden } = useHideBalances()
const abort = new AbortController()
const store = useAccounts(workspace)
const { accounts, loaded, error, busy, unclassified, sheetOpen, editing, saveError, unsure } = store

const canWrite = computed(() => ['owner', 'admin', 'member'].includes(workspace.value?.role ?? ''))
const open = computed(() => accounts.value.filter((a) => !a.archived_at))
const archived = computed(() => accounts.value.filter((a) => !!a.archived_at))
const groups = computed(() =>
  [
    { title: 'Suman a tu total', items: open.value.filter((a) => a.include_in_total) },
    { title: 'Aparte de tu total', items: open.value.filter((a) => !a.include_in_total) },
  ].filter((group) => group.items.length),
)

const total = computed(() => moneyTotal(accounts.value, workspace.value?.base_currency ?? ''))
/** Ocultos, tampoco se dice que hay una deuda ni otras monedas. */
const debtLine = computed(() => {
  const sum = total.value
  if (!sum || hidden.value || !sum.owe) return ''
  const { have, owe, currency } = sum
  return `Tienes ${formatAmount(have, currency)} · Debes ${formatAmount(owe, currency)}`
})
const otherLine = computed(() => {
  if (!total.value?.others.length || hidden.value) return ''
  return `Además, ${total.value.others.map((o) => formatAmount(o.total, o.currency)).join(' y ')}`
})

/** Las archivadas en una línea que las abre; dice cuánto suman todavía, para que el total cuadre. */
const archivedLine = computed(() => {
  const count = archived.value.length
  const name = count === 1 ? '1 archivada' : `${count} archivadas`
  const sums = [...accountTotals(archived.value)]
    .filter(([, sum]) => sum !== 0n)
    .map(([currency, sum]) => (hidden.value ? '••••' : formatAmount(sum, currency)))
  return sums.length ? `${name}, aún ${count === 1 ? 'suma' : 'suman'} ${sums.join(' y ')}` : name
})
/** Hasta que la persona la abra o la cierre: solo abierta si no queda ninguna otra. */
const archivedOpen = ref<boolean | null>(null)
const showArchived = computed({
  get: () => archivedOpen.value ?? !open.value.length,
  set: (value) => (archivedOpen.value = value),
})

const split = useTemplateRef<{ select: (account: Account) => void }>('split')
const first = computed(() => groups.value[0]?.items[0] ?? archived.value[0])
const categories = ref(new Map<string, Category>())
async function loadCategories() {
  if (!workspace.value) return
  try {
    const list = await listCategories(workspace.value.id, abort.signal, 'all')
    categories.value = new Map(list.map((category) => [category.id, category]))
  } catch {
    /* Sin ellas los movimientos salen con su color de siempre. */
  }
}

async function onSave(draft: AccountDraft, kindChosen: boolean) {
  const creating = !editing.value
  const saved = await store.save(draft, kindChosen)
  if (saved && creating) split.value?.select(saved)
}

// ------------------------------------------------------------------ clasificar
const classifying = ref(false)
function onClassified(applied: number, left: string[]) {
  classifying.value = false
  store.settle(left)
  if (applied)
    toasts.info(applied === 1 ? '1 cuenta clasificada.' : `${applied} cuentas clasificadas.`)
}

// Las hojas se cargan la primera vez que hacen falta, y se quedan para poder cerrarse con su movimiento.
const sheetUsed = ref(false)
const classifierUsed = ref(false)
watch(sheetOpen, () => (sheetUsed.value = true))
watch(classifying, () => (classifierUsed.value = true))

onMounted(async () => {
  void loadCategories()
  await store.load()
  // «Nueva cuenta» desde la billetera llega con la hoja ya pedida; se quita de la dirección para que
  // volver atrás no la abra otra vez.
  if (route.query.create && loaded.value) {
    if (canWrite.value) store.openSheet(null)
    void router.replace({ path: route.path })
  }
})
onUnmounted(() => abort.abort())
</script>

<template>
  <SplitPage
    ref="split"
    base="/dashboard/accounts"
    :items="accounts"
    :first="loaded ? first : undefined"
    :ready="loaded"
  >
    <template #list="{ current, select }">
      <header class="page-head">
        <div>
          <h1>Cuentas</h1>
          <p v-if="workspace" class="muted">
            {{ workspace.name }}{{ canWrite ? '' : ' · Solo lectura' }}
          </p>
        </div>
        <button
          v-if="canWrite && accounts.length"
          type="button"
          class="btn btn-primary"
          :disabled="busy"
          @click="store.openSheet(null)"
        >
          <Plus :size="18" aria-hidden="true" /> Nueva cuenta
        </button>
      </header>

      <div v-if="error" class="notice-error" role="alert">
        <p>{{ error }}</p>
        <button type="button" class="btn btn-outline btn-small" @click="store.load()">
          Reintentar
        </button>
      </div>

      <template v-if="!loaded && !error">
        <div class="total-block" aria-hidden="true">
          <span class="skeleton" style="width: 60px; height: 12px" />
          <span class="skeleton" style="width: 230px; height: 44px" />
        </div>
        <div class="skeleton-list" role="status" aria-label="Cargando cuentas">
          <div v-for="n in 5" :key="n" class="skeleton-row" aria-hidden="true">
            <span class="skeleton" style="width: 46px; height: 31px; border-radius: 8px" />
            <span class="skeleton-lines">
              <span class="skeleton" :style="{ width: `${100 + n * 14}px`, height: '14px' }" />
            </span>
            <span class="skeleton" style="width: 84px; height: 14px" />
          </div>
        </div>
      </template>

      <EmptyState
        v-else-if="loaded && !accounts.length"
        title="Crea tu primera cuenta"
        message="Una cuenta es donde está tu dinero: efectivo, una cuenta de banco o una tarjeta."
      >
        <button
          v-if="canWrite"
          type="button"
          class="btn btn-primary"
          @click="store.openSheet(null)"
        >
          Crear mi primera cuenta
        </button>
      </EmptyState>

      <template v-else-if="loaded">
        <section v-if="total" class="total-block" aria-label="Tu total">
          <div class="total-head">
            <span class="muted">Tu total</span>
            <HideBalancesButton small />
          </div>
          <BalanceFigure
            :minor="total.total"
            :currency="total.currency"
            :hidden="hidden"
            label="Tu total"
          />
          <p v-if="debtLine" class="muted tabular">{{ debtLine }}</p>
          <p v-if="otherLine" class="muted tabular">{{ otherLine }}</p>
        </section>

        <HintBanner
          v-if="canWrite && unclassified.length"
          :icon="Shapes"
          :title="
            unclassified.length === 1
              ? '1 cuenta sin tipo'
              : `${unclassified.length} cuentas sin tipo`
          "
          message="Di si es efectivo, banco, cooperativa o tarjeta."
          @open="classifying = true"
        />

        <p v-if="!open.length">Todas tus cuentas están archivadas.</p>
        <section v-for="group in groups" :key="group.title" class="list-group">
          <h2>{{ group.title }}</h2>
          <TransitionGroup name="row" tag="ul" class="account-list">
            <li v-for="account in group.items" :key="account.id">
              <AccountRow
                :data-item="account.id"
                :account="account"
                :hidden="hidden"
                :current="current === account.id"
                @open="select(account)"
              />
            </li>
          </TransitionGroup>
        </section>

        <FoldList v-if="archived.length" v-model:open="showArchived" :label="archivedLine"
          ><li v-for="account in archived" :key="account.id">
            <AccountRow
              :data-item="account.id"
              :account="account"
              :hidden="hidden"
              :current="current === account.id"
              @open="select(account)"
            /></li
        ></FoldList>
      </template>
    </template>
    <template #detail="{ item, alone }">
      <AccountDetail
        v-if="workspace"
        :alone="alone"
        :workspace-id="workspace.id"
        :account="item"
        :accounts="accounts"
        :categories="categories"
        :can-write="canWrite"
        :hidden="hidden"
        :busy="busy"
        @edit="store.openSheet(item)"
        @archive="store.archive(item)"
        @restore="store.restore(item)"
      />
    </template>
    <AccountSheet
      v-if="workspace && sheetUsed"
      :open="sheetOpen"
      :account="editing"
      :busy="busy"
      :unsure="unsure"
      :default-currency="workspace.base_currency"
      :error="saveError"
      :hide-balance="hidden"
      @update:open="(value: boolean) => (sheetOpen = value)"
      @save="onSave"
    />
    <AccountClassifier
      v-if="workspace && classifierUsed"
      :open="classifying"
      :workspace-id="workspace.id"
      :accounts="unclassified"
      :hidden="hidden"
      @update:open="(value: boolean) => (classifying = value)"
      @saved="store.put"
      @done="onClassified"
    />
  </SplitPage>
</template>
