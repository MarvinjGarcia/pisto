<script setup lang="ts">
import { nextTick, reactive, ref, watch } from 'vue'
import { RouterLink, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import { useToastStore } from '../stores/toasts'
import AuthCard from '../components/auth/AuthCard.vue'
import PasswordInput from '../components/PasswordInput.vue'

// Destino del enlace del correo. Supabase deja una sesión temporal en la pestaña; sin ella el
// enlace caducó o ya se usó. La sesión de recuperación es una sesión normal: «Ahora no» entra
// al espacio, igual que en la app móvil.
const router = useRouter()
const auth = useAuthStore()
const toasts = useToastStore()
const password = ref('')
const confirmPassword = ref('')
const busy = ref(false)
const error = ref('')
const errors = reactive<{ password?: string; confirm?: string }>({})

watch(password, () => delete errors.password)
watch(confirmPassword, () => delete errors.confirm)

async function save() {
  if (busy.value) return
  error.value = ''
  delete errors.password
  delete errors.confirm
  if (password.value.length < 8) errors.password = 'Usa al menos 8 caracteres.'
  else if (confirmPassword.value !== password.value)
    errors.confirm = 'Las contraseñas no coinciden.'
  if (errors.password || errors.confirm) {
    await nextTick()
    document.getElementById(errors.password ? 'new-password' : 'confirm-password')?.focus()
    return
  }
  busy.value = true
  try {
    await auth.updatePassword(password.value)
    toasts.info('Contraseña actualizada.')
    await router.replace('/dashboard')
  } catch {
    error.value =
      'No pudimos guardar la contraseña. Revisa tu conexión, o pide un enlace nuevo si este ya caducó.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <AuthCard
    v-if="auth.signedIn"
    title="Crea una contraseña nueva"
    lead="Elige una contraseña de al menos 8 caracteres para tu cuenta."
  >
    <form class="auth-form" novalidate @submit.prevent="save">
      <PasswordInput
        id="new-password"
        v-model="password"
        label="Contraseña nueva"
        autocomplete="new-password"
        :minlength="8"
        :error="errors.password"
        :disabled="busy"
      />
      <PasswordInput
        id="confirm-password"
        v-model="confirmPassword"
        label="Confirmar contraseña"
        autocomplete="new-password"
        :minlength="8"
        :error="errors.confirm"
        :disabled="busy"
      />
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button class="btn btn-primary btn-block" :disabled="busy" :aria-busy="busy" type="submit">
        <span v-if="busy" class="spinner" aria-hidden="true" />
        {{ busy ? 'Guardando…' : 'Guardar contraseña' }}
      </button>
    </form>
    <p class="auth-switch">
      <RouterLink class="link-button" to="/dashboard">Ahora no</RouterLink>
    </p>
  </AuthCard>

  <AuthCard
    v-else
    title="Este enlace ya no sirve"
    lead="Caducó o ya se usó. Pide uno nuevo y te lo enviamos otra vez."
  >
    <RouterLink class="btn btn-primary btn-block" to="/login?modo=recuperar">
      Pedir un enlace nuevo
    </RouterLink>
    <p class="auth-switch">
      <RouterLink class="link-button" to="/login">Volver a iniciar sesión</RouterLink>
    </p>
  </AuthCard>
</template>
