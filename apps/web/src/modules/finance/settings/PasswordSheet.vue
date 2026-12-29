<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import FormSheet from '../../../components/ui/FormSheet.vue'
import PasswordInput from '../../../components/PasswordInput.vue'
import { useAuthStore } from '../../../stores/auth'

// Cambiar la contraseña con la sesión abierta. Pide la actual y la comprueba antes de tocar nada: con la
// computadora desbloqueada en otras manos no basta con entrar aquí.
const props = defineProps<{ open: boolean }>()
const emit = defineEmits<{ 'update:open': [value: boolean]; changed: [] }>()
const auth = useAuthStore()

const fields = [
  { id: 'current-password', label: 'Contraseña actual', autocomplete: 'current-password' },
  { id: 'new-password', label: 'Contraseña nueva', autocomplete: 'new-password' },
  { id: 'repeat-password', label: 'Repite la contraseña nueva', autocomplete: 'new-password' },
] as const
const typed = ref(['', '', ''])
const problems = ref<string[]>([])
const busy = ref(false)
const error = ref('')
const dirty = computed(() => typed.value.some(Boolean))
watch(
  () => props.open,
  () => {
    // Al cerrar también: que no se queden escritas.
    typed.value = ['', '', '']
    problems.value = []
    error.value = ''
  },
)

const failures: Record<string, string> = {
  invalid_credentials: 'La contraseña actual no es esa.',
  same_password: 'Elige una distinta de la actual.',
  weak_password: 'Esa contraseña es fácil de adivinar. Usa una más larga o con números y símbolos.',
  over_request_rate_limit: 'Demasiados intentos seguidos. Espera unos minutos.',
}
async function save() {
  const [current = '', next = '', repeated] = typed.value
  problems.value = [
    current ? '' : 'Escribe la que usas ahora.',
    next.length < 8
      ? 'Usa al menos 8 caracteres.'
      : next === current
        ? 'Elige una distinta de la actual.'
        : '',
    repeated === next ? '' : 'Las contraseñas no coinciden.',
  ]
  const wrong = problems.value.findIndex(Boolean)
  if (wrong >= 0) {
    await nextTick()
    document.getElementById(fields[wrong]!.id)?.focus()
    return
  }
  busy.value = true
  error.value = ''
  try {
    await auth.changePassword(current, next)
    emit('changed')
    emit('update:open', false)
  } catch (cause) {
    error.value =
      failures[(cause as { code?: string } | null)?.code ?? ''] ??
      'No pudimos cambiar la contraseña. Revisa tu conexión e inténtalo de nuevo.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <FormSheet
    :open="open"
    title="Cambiar contraseña"
    description="Tu contraseña actual y la nueva."
    action="Cambiar"
    first="current-password"
    discard="Tu contraseña sigue siendo la de antes."
    :dirty="dirty"
    :busy="busy"
    :error="error"
    @update:open="(value) => emit('update:open', value)"
    @save="save"
  >
    <PasswordInput
      v-for="(field, index) in fields"
      :id="field.id"
      :key="field.id"
      v-model="typed[index]!"
      :label="field.label"
      :autocomplete="field.autocomplete"
      :error="problems[index]"
      :disabled="busy"
      @update:model-value="delete problems[index]"
    />
  </FormSheet>
</template>
