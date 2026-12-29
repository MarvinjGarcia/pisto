<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { apiRequest } from '../../../lib/api'
import { timezoneOptions } from '../../../lib/pickerOptions'
import FormSheet from '../../../components/ui/FormSheet.vue'
import SearchSelect from '../../../components/ui/SearchSelect.vue'
import type { Profile } from '../workspace'

// El nombre con el que saluda Pisto y la zona horaria con la que se cuentan los días.
const props = defineProps<{ open: boolean; profile: Profile }>()
const emit = defineEmits<{
  'update:open': [value: boolean]
  saved: [data: Pick<Profile, 'name' | 'timezone'>]
}>()

const name = ref('')
const timezone = ref('')
const busy = ref(false)
const error = ref('')
const missing = ref(false)
watch(
  () => props.open,
  (open) => {
    if (!open) return
    name.value = props.profile.name
    timezone.value = props.profile.timezone
    error.value = ''
    missing.value = false
  },
  { immediate: true },
)
const zones = computed(() => (props.open ? timezoneOptions(props.profile.timezone) : []))
const dirty = computed(
  () => name.value.trim() !== props.profile.name || timezone.value !== props.profile.timezone,
)

async function save() {
  const data = { name: name.value.trim(), timezone: timezone.value }
  missing.value = !data.name
  if (missing.value) return document.getElementById('profile-name')?.focus()
  if (!dirty.value) return emit('update:open', false)
  busy.value = true
  error.value = ''
  try {
    await apiRequest('/me/settings', {
      method: 'PATCH',
      body: JSON.stringify({ displayName: data.name, timezone: data.timezone }),
    })
    emit('saved', data)
    emit('update:open', false)
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'No pudimos guardar tu perfil.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <FormSheet
    :open="open"
    title="Tu perfil"
    description="Tu nombre y tu zona horaria."
    action="Guardar"
    first="profile-name"
    discard="Los cambios de tu perfil no se han guardado."
    :dirty="dirty"
    :busy="busy"
    :error="error"
    @update:open="(value) => emit('update:open', value)"
    @save="save"
  >
    <label class="field">
      <span>Nombre</span>
      <input
        id="profile-name"
        v-model="name"
        maxlength="100"
        autocomplete="name"
        :disabled="busy"
        :aria-invalid="missing || undefined"
        aria-describedby="profile-name-note"
        @input="missing = false"
      />
      <small id="profile-name-note" :class="missing ? 'field-error' : 'field-hint'">{{
        missing ? 'Escribe tu nombre.' : 'Así te saluda Pisto.'
      }}</small>
    </label>
    <SearchSelect
      v-model="timezone"
      label="Zona horaria"
      placeholder="Busca una ciudad o un país"
      hint="Las estadísticas cuentan los días con ella."
      :options="zones"
      :disabled="busy"
    />
  </FormSheet>
</template>
