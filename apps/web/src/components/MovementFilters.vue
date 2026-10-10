<script setup lang="ts">
import { reactive, watch } from 'vue'
import { X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import type { Account } from '../lib/accounts'
import type { Category } from '../lib/categories'

export interface FilterValues {
  accountId: string
  categoryId: string
  from: string
  to: string
  includeCancelled: boolean
}

const props = defineProps<{
  open: boolean
  accounts: Account[]
  categories: Category[]
  values: FilterValues
}>()
const emit = defineEmits<{ 'update:open': [value: boolean]; apply: [values: FilterValues] }>()

const draft = reactive<FilterValues>({ ...props.values })
watch(
  () => props.open,
  (open) => {
    if (open) Object.assign(draft, props.values)
  },
)
const empty: FilterValues = {
  accountId: '',
  categoryId: '',
  from: '',
  to: '',
  includeCancelled: false,
}
function apply(values: FilterValues) {
  emit('apply', { ...values })
  emit('update:open', false)
}
</script>

<template>
  <DialogRoot :open="open" @update:open="(value) => emit('update:open', value)">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent class="sheet sheet-side">
        <div class="sheet-head">
          <DialogTitle class="sheet-title">Filtros</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </div>
        <DialogDescription class="visually-hidden">
          Filtra los movimientos por cuenta, categoría, fechas y anulados.
        </DialogDescription>
        <form class="movement-form" @submit.prevent="apply(draft)">
          <label class="field">
            <span>Cuenta</span>
            <select v-model="draft.accountId">
              <option value="">Todas</option>
              <option v-for="account in accounts" :key="account.id" :value="account.id">
                {{ account.name }}{{ account.archived_at ? ' (archivada)' : '' }}
              </option>
            </select>
          </label>
          <label class="field">
            <span>Categoría</span>
            <select v-model="draft.categoryId">
              <option value="">Todas</option>
              <option v-for="category in categories" :key="category.id" :value="category.id">
                {{ category.name }}{{ category.archived_at ? ' (archivada)' : '' }}
              </option>
            </select>
          </label>
          <div class="field-grid">
            <label class="field"
              ><span>Desde</span><input v-model="draft.from" type="date"
            /></label>
            <label class="field"><span>Hasta</span><input v-model="draft.to" type="date" /></label>
          </div>
          <label class="check-field">
            <input v-model="draft.includeCancelled" type="checkbox" />
            Mostrar anulados
          </label>
          <div class="sheet-actions">
            <button type="submit" class="btn btn-primary">Aplicar</button>
            <button type="button" class="btn btn-ghost" @click="apply(empty)">
              Limpiar filtros
            </button>
          </div>
        </form>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
