<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { ArrowLeftRight, Flag, X } from '@lucide/vue'
import {
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'
import { formatDateTime } from '../lib/format'
import { formatAmount } from '../lib/money'
import { movementAmount, movementTitle } from '../lib/movementView'
import {
  getMovementRevisions,
  movementKinds,
  type Movement,
  type MovementRevision,
} from '../lib/transactions'
import type { Category } from '../lib/categories'
import CategoryDot from './CategoryDot.vue'

const props = defineProps<{
  movement: Movement | null
  category?: Category
  canWrite: boolean
  workspaceId: string
  busy?: boolean
}>()
const emit = defineEmits<{ close: []; correct: []; cancel: []; restore: [] }>()

const revisions = ref<MovementRevision[] | null>(null)
const revisionError = ref('')
const loadingRevisions = ref(false)
watch(
  () => props.movement?.id,
  () => {
    revisions.value = null
    revisionError.value = ''
  },
)

const editable = computed(
  () => props.canWrite && !!props.movement && props.movement.kind !== 'opening_balance',
)
const cancelled = computed(() => !!props.movement?.deleted_at)
const plain = computed(
  () => props.movement?.kind === 'transfer' || props.movement?.kind === 'opening_balance',
)

function account(negative: boolean) {
  const entries = props.movement?.entries ?? []
  return (entries.find((e) => BigInt(e.amount_minor) < 0n === negative) ?? entries[0])?.account_name
}

async function showRevisions() {
  if (!props.movement || loadingRevisions.value) return
  if (revisions.value) {
    revisions.value = null
    return
  }
  loadingRevisions.value = true
  revisionError.value = ''
  try {
    revisions.value = await getMovementRevisions(props.workspaceId, props.movement.id)
  } catch (cause) {
    revisionError.value =
      cause instanceof Error ? cause.message : 'No pudimos cargar el historial de cambios.'
  } finally {
    loadingRevisions.value = false
  }
}
const revisionLabel = (action: MovementRevision['action']) =>
  ({ cancel: 'Anulación', restore: 'Restauración', edit: 'Corrección' })[action]
const revisionAmounts = (revision: MovementRevision) =>
  revision.snapshot.entries.map((e) => formatAmount(e.amount_minor, e.currency)).join(' · ')
</script>

<template>
  <DialogRoot :open="!!movement" @update:open="(open) => !open && emit('close')">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent v-if="movement" class="sheet sheet-side">
        <div class="sheet-head">
          <DialogTitle class="sheet-title">Movimiento</DialogTitle>
          <DialogClose class="icon-button" aria-label="Cerrar">
            <X :size="20" aria-hidden="true" />
          </DialogClose>
        </div>
        <DialogDescription class="visually-hidden">
          Datos del movimiento y acciones para corregirlo, anularlo o restaurarlo.
        </DialogDescription>

        <div class="detail-hero">
          <span
            v-if="plain"
            class="category-dot plain-dot"
            aria-hidden="true"
            style="width: 52px; height: 52px"
          >
            <component :is="movement.kind === 'transfer' ? ArrowLeftRight : Flag" :size="26" />
          </span>
          <CategoryDot v-else :icon="category?.icon" :color="category?.color" :size="52" />
          <div>
            <p class="detail-amount tabular" :class="{ 'is-cancelled': cancelled }">
              {{ movementAmount(movement) }}
            </p>
            <p class="muted">{{ movementTitle(movement) }}</p>
          </div>
        </div>

        <dl class="detail-list">
          <div>
            <dt>Tipo</dt>
            <dd>{{ movementKinds[movement.kind] }}</dd>
          </div>
          <div v-if="movement.category_name">
            <dt>Categoría</dt>
            <dd>{{ movement.category_name }}</dd>
          </div>
          <template v-if="movement.kind === 'transfer'">
            <div>
              <dt>Origen</dt>
              <dd>{{ account(true) }}</dd>
            </div>
            <div>
              <dt>Destino</dt>
              <dd>{{ account(false) }}</dd>
            </div>
          </template>
          <div v-else-if="movement.entries.length">
            <dt>Cuenta</dt>
            <dd>{{ account(true) }}</dd>
          </div>
          <div>
            <dt>Fecha</dt>
            <dd>{{ formatDateTime(new Date(movement.occurred_at)) }}</dd>
          </div>
          <div v-if="movement.note.trim()">
            <dt>Nota</dt>
            <dd>{{ movement.note }}</dd>
          </div>
          <div v-if="cancelled">
            <dt>Estado</dt>
            <dd>Anulado</dd>
          </div>
        </dl>

        <div class="detail-actions">
          <button
            v-if="editable && !cancelled"
            type="button"
            class="btn btn-primary"
            :disabled="busy"
            @click="emit('correct')"
          >
            Corregir
          </button>
          <button
            v-if="editable && !cancelled"
            type="button"
            class="btn btn-danger"
            :disabled="busy"
            @click="emit('cancel')"
          >
            Anular
          </button>
          <button
            v-if="editable && cancelled"
            type="button"
            class="btn btn-primary"
            :disabled="busy"
            @click="emit('restore')"
          >
            Restaurar
          </button>
          <button type="button" class="btn btn-ghost" @click="showRevisions">
            {{ revisions ? 'Ocultar cambios' : 'Cambios' }}
          </button>
        </div>

        <p v-if="loadingRevisions" class="muted" role="status">Cargando cambios…</p>
        <p v-if="revisionError" class="form-error" role="alert">{{ revisionError }}</p>
        <section v-if="revisions" class="revisions" aria-label="Historial de cambios">
          <p v-if="!revisions.length" class="muted">Sin correcciones ni anulaciones.</p>
          <ul v-else>
            <li v-for="revision in revisions" :key="revision.id">
              <strong>{{ revisionLabel(revision.action) }}</strong>
              <span class="muted">{{ formatDateTime(new Date(revision.created_at)) }}</span>
              <span class="muted">
                Antes: {{ formatDateTime(new Date(revision.snapshot.occurred_at)) }} ·
                {{ revisionAmounts(revision) }}
              </span>
              <span v-if="revision.snapshot.note" class="muted">{{ revision.snapshot.note }}</span>
            </li>
          </ul>
        </section>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
