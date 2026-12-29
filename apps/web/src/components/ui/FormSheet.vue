<script setup lang="ts">
import { onBeforeRouteLeave } from 'vue-router'
import { useConfirm } from '../../stores/confirm'
import SideSheet from './SideSheet.vue'

// Un formulario corto en su hoja: el error y los botones van al pie, y no se cierra sin preguntar si hay
// algo escrito. Quien la usa guarda y la cierra.
const props = defineProps<{
  open: boolean
  title: string
  description: string
  /** Lo que dice el botón: «Guardar». */
  action: string
  busy: boolean
  dirty: boolean
  /** Se pidió guardar y no se sabe si llegó a hacerse. */
  unsure?: boolean
  error?: string
  /** Qué se pierde al salir. */
  discard: string
  /** El campo en el que se empieza a escribir. */
  first?: string
}>()
const emit = defineEmits<{ 'update:open': [value: boolean]; save: [] }>()
const confirm = useConfirm()

const leave = async () =>
  !props.busy &&
  (!props.dirty ||
    (await confirm({
      title: props.unsure ? '¿Salir sin confirmar?' : '¿Salir sin guardar?',
      message: props.discard,
      confirmLabel: props.unsure ? 'Salir' : 'Descartar',
      cancelLabel: 'Seguir aquí',
      tone: 'danger',
    })))
async function close() {
  if (await leave()) emit('update:open', false)
}
onBeforeRouteLeave(() => !props.open || leave())

function onAutoFocus(event: Event) {
  if (!props.first) return
  event.preventDefault()
  document.getElementById(props.first)?.focus()
}
</script>

<template>
  <SideSheet
    :open="open"
    :title="title"
    :description="description"
    @update:open="(value) => !value && close()"
    @auto-focus="onAutoFocus"
  >
    <form class="movement-form" novalidate @submit.prevent="busy || emit('save')">
      <slot />
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="sheet-actions">
        <button type="submit" class="btn btn-primary" :disabled="busy" :aria-busy="busy">
          <span v-if="busy" class="spinner" aria-hidden="true" />
          {{ busy ? 'Guardando…' : unsure ? 'Reintentar' : action }}
        </button>
        <button type="button" class="btn btn-ghost" :disabled="busy" @click="close">
          Cancelar
        </button>
      </div>
    </form>
  </SideSheet>
</template>
