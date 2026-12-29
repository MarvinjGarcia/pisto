<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { Check, Pencil } from '@lucide/vue'
import { cardPalette } from '../../../lib/accountStyle'
import { apiRequest, maybeCreated, wasRejected } from '../../../lib/api'
import { categoryIcon } from '../../../lib/categoryIcons'
import { currencyCodes } from '../../../lib/money'
import { spaceColor, suggestSpaceIcon, useSpaceStyles } from '../../../lib/spaceStyle'
import SpaceMark from '../../../components/SpaceMark.vue'
import ColorSwatches from '../../../components/ui/ColorSwatches.vue'
import FormSheet from '../../../components/ui/FormSheet.vue'
import IconPicker from '../../../components/ui/IconPicker.vue'
import SegmentedControl from '../../../components/ui/SegmentedControl.vue'
import type { Workspace } from '../workspace'
import { canEditSpace, useWorkspaceManager } from './manager'

// Crear un espacio o editar uno: su nombre y su moneda, que los guarda el servidor, y su color y su icono,
// que son de este navegador.
const props = defineProps<{
  open: boolean
  /** El que se edita; sin él, uno nuevo. */
  space?: Workspace
}>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  /** `true`: es nuevo. */
  saved: [space: Workspace, created: boolean]
}>()
const manager = useWorkspaceManager()
const styles = useSpaceStyles()

const name = ref('')
const currency = ref('')
const icon = ref<string>()
const color = ref<string>()
const defaults = ref(true)
const picking = ref(false)
const missing = ref(false)
const error = ref('')
/** Se pidió crearlo y no llegó respuesta: solo se puede repetir lo mismo, que no lo duplica. */
const unsure = ref(false)
let operation = ''
const untouched = ref('')

const busy = manager.busy
const locked = computed(() => busy.value || unsure.value)
const shared = computed(() => !props.space || canEditSpace(props.space))
const state = computed(() =>
  JSON.stringify([name.value.trim(), currency.value, icon.value, color.value, defaults.value]),
)
const dirty = computed(() => unsure.value || state.value !== untouched.value)
const look = computed(() => ({
  icon: icon.value ?? suggestSpaceIcon(name.value),
  color:
    color.value ??
    spaceColor(
      props.space
        ? manager.spaces.value.findIndex((space) => space.id === props.space!.id)
        : manager.spaces.value.length,
    ),
}))

watch(
  () => props.open,
  (open) => {
    if (!open) return
    const style = styles.chosen(props.space?.id)
    const base = manager.spaces.value.find((space) => space.id === manager.active.value)
    name.value = props.space?.name ?? ''
    currency.value =
      props.space?.base_currency ??
      currencyCodes.find((code) => code === base?.base_currency) ??
      'HNL'
    icon.value = style.icon
    color.value = style.color
    defaults.value = true
    picking.value = missing.value = unsure.value = false
    error.value = ''
    operation = crypto.randomUUID()
    untouched.value = state.value
  },
  { immediate: true },
)

/** Solo las monedas en que se puede tener una cuenta. Si ya estaba en otra, se ve la suya. */
const currencies = computed(() =>
  [...new Set([props.space?.base_currency ?? 'HNL', ...currencyCodes])]
    .sort((a, b) => currencyCodes.indexOf(a as 'HNL') - currencyCodes.indexOf(b as 'HNL'))
    .map((value) => ({ value, label: value })),
)
const currencyNote = computed(() =>
  !(currencyCodes as readonly string[]).includes(currency.value)
    ? `Aún no se pueden crear cuentas en ${currency.value}. Mejor una de las otras.`
    : props.space && currency.value !== props.space.base_currency
      ? 'Tus saldos no se convierten. Cada cuenta sigue en su moneda.'
      : '',
)

function send(data: { name: string; baseCurrency: string }) {
  const { space } = props
  if (!space)
    return apiRequest<Workspace>('/workspaces', {
      method: 'POST',
      body: JSON.stringify({
        operationId: operation,
        ...data,
        defaultCategories: defaults.value,
      }),
    })
  if (!shared.value || (data.name === space.name && data.baseCurrency === space.base_currency))
    return space
  return apiRequest<Workspace>(`/workspaces/${encodeURIComponent(space.id)}/settings`, {
    method: 'PATCH',
    body: JSON.stringify(data),
  })
}
function close(value: boolean) {
  // Al salir de un intento dudoso, la lista dice si llegó a crearse.
  if (unsure.value) void manager.refresh().catch(() => {})
  emit('update:open', value)
}
async function save() {
  const data = { name: name.value.trim(), baseCurrency: currency.value }
  missing.value = !data.name
  if (missing.value) {
    picking.value = false
    return document.getElementById('space-name')?.focus()
  }
  const creating = !props.space
  busy.value = true
  error.value = ''
  try {
    const saved = { ...props.space, ...(await send(data)) } as Workspace
    unsure.value = false
    styles.save(saved.id, { icon: icon.value, color: color.value })
    emit('saved', saved, creating)
    emit('update:open', false)
  } catch (cause) {
    unsure.value = creating && maybeCreated(cause, unsure.value)
    error.value = wasRejected(cause)
      ? (cause as Error).message
      : creating
        ? 'No sabemos si llegó a crearse. Si reintentas con los mismos datos, no se duplica.'
        : 'No pudimos confirmar los cambios. Revisa tu conexión y guarda otra vez.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <FormSheet
    :open="open"
    :title="space ? 'Editar espacio' : 'Nuevo espacio'"
    description="Nombre, moneda, color e icono del espacio."
    :action="space ? 'Guardar' : 'Crear'"
    :first="shared ? 'space-name' : undefined"
    :discard="
      unsure
        ? `No sabemos si «${name.trim()}» llegó a crearse. Míralo en la lista antes de crearlo otra vez.`
        : space
          ? `Los cambios de «${space.name}» no se han guardado.`
          : 'El espacio aún no se ha creado.'
    "
    :dirty="dirty"
    :busy="busy"
    :unsure="unsure"
    :error="error"
    @update:open="close"
    @save="save"
  >
    <div class="space-title">
      <button
        type="button"
        class="space-tile"
        :aria-label="picking ? 'Listo con el icono' : 'Cambiar icono'"
        :aria-expanded="picking"
        :disabled="locked"
        @click="picking = !picking"
      >
        <SpaceMark :look="look" :size="56" />
        <span class="space-pencil"
          ><component :is="picking ? Check : Pencil" :size="13" aria-hidden="true"
        /></span>
      </button>
      <label v-if="shared" class="field">
        <span>Nombre</span>
        <input
          id="space-name"
          v-model="name"
          maxlength="100"
          autocomplete="off"
          placeholder="Negocio, casa, un viaje…"
          :disabled="locked"
          :aria-invalid="missing || undefined"
          :aria-describedby="missing ? 'space-name-error' : undefined"
          @input="missing = false"
        />
        <small v-if="missing" id="space-name-error" class="field-error">Escribe un nombre.</small>
      </label>
      <p v-else>
        <strong>{{ name }}</strong>
        <small class="muted">
          El nombre y la moneda los cambia quien lo administra. Lo demás es solo de este navegador.
        </small>
      </p>
    </div>

    <Transition name="entry-swap" mode="out-in">
      <div v-if="picking" key="icon" class="field">
        <span class="group-label">
          Icono · {{ look.icon ? categoryIcon(look.icon).label : 'Espacio' }}
        </span>
        <IconPicker
          :model-value="look.icon ?? ''"
          name="space-icon"
          label="Icono del espacio"
          :color="look.color"
          placeholder="Buscar: casa, viaje, negocio…"
          :disabled="locked"
          @pick="(id) => (icon = id)"
        />
      </div>
      <div v-else key="data" class="form-part">
        <ColorSwatches
          :model-value="look.color"
          :palette="cardPalette"
          name="space-color"
          :disabled="locked"
          @pick="(hex) => (color = hex)"
        />
        <div v-if="shared" class="field">
          <span class="group-label">Moneda</span>
          <SegmentedControl
            v-model="currency"
            :options="currencies"
            label="Moneda del espacio"
            name="space-currency"
            :disabled="locked"
          />
          <small class="field-hint" role="status">{{ currencyNote }}</small>
        </div>
        <label v-if="!space" class="switch-field">
          <span class="action-text">
            Categorías para empezar
            <small>Alimentación, transporte, salario…</small>
          </span>
          <input v-model="defaults" type="checkbox" role="switch" :disabled="locked" />
        </label>
      </div>
    </Transition>
  </FormSheet>
</template>

<style scoped>
.space-title {
  display: flex;
  align-items: flex-start;
  gap: 1rem;
}
.space-title > .field,
.space-title > p {
  flex: 1;
  min-width: 0;
}
.space-title > p > * {
  display: block;
  overflow-wrap: anywhere;
}
.space-tile {
  position: relative;
  flex: none;
  padding: 0;
  border: 0;
  border-radius: 18px;
  background: transparent;
}
.space-pencil {
  position: absolute;
  right: -5px;
  bottom: -5px;
  display: grid;
  place-items: center;
  width: 24px;
  height: 24px;
  border-radius: 50%;
  background: var(--color-surface);
  color: var(--color-text);
  box-shadow: 0 0 0 1px var(--color-border);
}
</style>
