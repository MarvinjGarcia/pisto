<script setup lang="ts">
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import PasswordInput from '../components/PasswordInput.vue'

const router = useRouter()
const auth = useAuthStore()
const register = ref(false)
const email = ref('')
const password = ref('')
const confirmPassword = ref('')
const busy = ref(false)
const error = ref('')
const message = ref('')

function toggleMode() {
  register.value = !register.value
  error.value = ''
  message.value = ''
  password.value = ''
  confirmPassword.value = ''
}

async function submit() {
  if (busy.value) return
  if (register.value && password.value !== confirmPassword.value) {
    error.value = 'Las contraseñas no coinciden.'
    message.value = ''
    return
  }
  busy.value = true
  error.value = ''
  message.value = ''
  try {
    if (register.value) {
      const signedIn = await auth.signUp(email.value.trim(), password.value)
      password.value = ''
      confirmPassword.value = ''
      if (!signedIn) {
        message.value = 'Revisa tu correo y confirma tu cuenta antes de iniciar sesión.'
        return
      }
    } else {
      await auth.signIn(email.value.trim(), password.value)
      password.value = ''
    }
    await router.replace('/dashboard')
  } catch {
    error.value = register.value
      ? 'No pudimos crear la cuenta. Revisa los datos o inténtalo más tarde.'
      : 'No pudimos iniciar sesión. Revisa tus credenciales y la confirmación de tu correo.'
  } finally {
    busy.value = false
  }
}
import PistoLogo from '../components/PistoLogo.vue'
</script>

<template>
  <section class="panel compact-panel">
    <div class="login-brand">
      <PistoLogo />
      <p>Mi dinero, Gestionado y Organizado</p>
    </div>
    <h1>{{ register ? 'Crear cuenta' : 'Iniciar sesión' }}</h1>
    <p>
      {{
        register
          ? 'Crea tu espacio personal para organizar tus finanzas.'
          : 'Accede a tu espacio financiero.'
      }}
    </p>
    <form class="auth-form" @submit.prevent="submit">
      <label for="email">Correo electrónico</label>
      <input
        id="email"
        v-model="email"
        type="email"
        autocomplete="email"
        required
        :disabled="busy"
      />
      <PasswordInput
        :key="register ? 'register-password' : 'login-password'"
        id="password"
        v-model="password"
        label="Contraseña"
        :autocomplete="register ? 'new-password' : 'current-password'"
        :minlength="register ? 8 : undefined"
        required
        :disabled="busy"
      />
      <small v-if="register">Usa al menos 8 caracteres.</small>
      <PasswordInput
        v-if="register"
        id="confirm-password"
        v-model="confirmPassword"
        label="Confirmar contraseña"
        autocomplete="new-password"
        :minlength="8"
        :disabled="busy"
      />
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <p v-if="message" role="status">{{ message }}</p>
      <button :disabled="busy" type="submit">
        {{ busy ? 'Procesando…' : register ? 'Crear cuenta' : 'Ingresar' }}
      </button>
      <button class="secondary-button" :disabled="busy" type="button" @click="toggleMode">
        {{ register ? 'Ya tengo cuenta' : 'Crear una cuenta' }}
      </button>
    </form>
  </section>
</template>
