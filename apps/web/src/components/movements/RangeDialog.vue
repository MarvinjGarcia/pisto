<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import {
  DialogContent,
  DialogDescription,
  DialogOverlay,
  DialogPortal,
  DialogRoot,
  DialogTitle,
} from 'reka-ui'

// «Otro rango…»: desde y hasta. Cualquiera de los dos puede quedar abierto, salvo con `closed`.
const props = withDefaults(
  defineProps<{ from: string; to: string; closed?: boolean; action?: string }>(),
  { action: 'Ver movimientos' },
)
const open = defineModel<boolean>('open', { required: true })
const emit = defineEmits<{ apply: [range: { from: string; to: string }] }>()

const start = ref('')
const end = ref('')
watch(
  open,
  (value) => {
    if (!value) return
    start.value = props.from
    end.value = props.to
  },
  { immediate: true },
)
const problem = computed(() =>
  start.value && end.value && start.value > end.value
    ? 'La fecha inicial no puede ser posterior a la final.'
    : '',
)
const ready = computed(
  () =>
    !problem.value && (props.closed ? !!start.value && !!end.value : !!start.value || !!end.value),
)
function apply() {
  if (!ready.value) return
  emit('apply', { from: start.value, to: end.value })
  open.value = false
}
</script>

<template>
  <DialogRoot v-model:open="open">
    <DialogPortal>
      <DialogOverlay class="overlay" />
      <DialogContent class="dialog">
        <DialogTitle class="dialog-title">Otro rango</DialogTitle>
        <DialogDescription class="muted small">
          {{
            closed
              ? 'Elige el primer y el último día.'
              : 'Deja vacía una de las dos para ver todo antes o después de la otra.'
          }}
        </DialogDescription>
        <form class="movement-form range-dialog" novalidate @submit.prevent="apply">
          <div class="field-grid">
            <label class="field">
              <span>Desde</span>
              <input v-model="start" type="date" :max="end || undefined" />
            </label>
            <label class="field">
              <span>Hasta</span>
              <input v-model="end" type="date" :min="start || undefined" />
            </label>
          </div>
          <p v-if="problem" class="form-error" role="alert">{{ problem }}</p>
          <div class="dialog-actions">
            <button type="button" class="btn btn-ghost" @click="open = false">Cancelar</button>
            <button type="submit" class="btn btn-primary" :disabled="!ready">
              {{ action }}
            </button>
          </div>
        </form>
      </DialogContent>
    </DialogPortal>
  </DialogRoot>
</template>
