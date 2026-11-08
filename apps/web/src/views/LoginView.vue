<script setup lang="ts">
import { computed, nextTick, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import AuthCard from '../components/auth/AuthCard.vue'
import PasswordInput from '../components/PasswordInput.vue'

type Mode = 'login' | 'register' | 'reset'

const router = useRouter()
const route = useRoute()
const auth = useAuthStore()

// La landing enlaza a `/login?modo=registro`; el resto de enlaces entra a «Iniciar sesión».
const modes: Record<string, Mode> = { registro: 'register', recuperar: 'reset' }
const mode = ref<Mode>(modes[String(route.query.modo ?? '')] ?? 'login')
const email = ref('')
const password = ref('')
const confirmPassword = ref('')
const busy = ref(false)
const error = ref('')
const message = ref('')
const errors = reactive<{ email?: string; password?: string; confirm?: string }>({})

const copy = computed(
  () =>
    ({
      login: {
        title: 'Inicia sesión',
        lead: 'Entra con tu correo y tu contraseña.',
        submit: 'Ingresar',
        busy: 'Ingresando…',
      },
      register: {
        title: 'Crea tu cuenta',
        lead: 'Un espacio personal para tu dinero. Solo necesitas un correo y una contraseña.',
        submit: 'Crear cuenta',
        busy: 'Creando cuenta…',
      },
      reset: {
        title: 'Recupera tu contraseña',
        lead: 'Escribe tu correo y te enviamos un enlace para crear una nueva.',
        submit: 'Enviar enlace',
        busy: 'Enviando…',
      },
    })[mode.value],
)

function setMode(next: Mode, keepMessage = false) {
  mode.value = next
  error.value = ''
  if (!keepMessage) message.value = ''
  password.value = ''
  confirmPassword.value = ''
  for (const key of Object.keys(errors)) delete errors[key as keyof typeof errors]
  void router.replace({
    query: {
      ...(next === 'login' ? {} : { modo: next === 'register' ? 'registro' : 'recuperar' }),
      ...(typeof route.query.redirect === 'string' ? { redirect: route.query.redirect } : {}),
    },
  })
}

watch(email, () => delete errors.email)
watch(password, () => delete errors.password)
watch(confirmPassword, () => delete errors.confirm)

/** Mismas reglas que la app móvil. Devuelve el id del primer campo con error. */
function validate(): string | null {
  for (const key of Object.keys(errors)) delete errors[key as keyof typeof errors]
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.value.trim()))
    errors.email = 'Escribe un correo válido.'
  if (mode.value !== 'reset') {
    if (!password.value) errors.password = 'Escribe tu contraseña.'
    else if (mode.value === 'register' && password.value.length < 8)
      errors.password = 'Usa al menos 8 caracteres.'
  }
  if (mode.value === 'register') {
    if (!confirmPassword.value) errors.confirm = 'Confirma tu contraseña.'
    else if (confirmPassword.value !== password.value)
      errors.confirm = 'Las contraseñas no coinciden.'
  }
  if (errors.email) return 'email'
  if (errors.password) return 'password'
  if (errors.confirm) return 'confirm-password'
  return null
}

async function submit() {
  if (busy.value) return
  message.value = ''
  error.value = ''
  const invalid = validate()
  if (invalid) {
    await nextTick()
    document.getElementById(invalid)?.focus()
    return
  }
  busy.value = true
  const current = mode.value
  try {
    if (current === 'reset') {
      await auth.sendPasswordReset(email.value.trim())
      // La misma respuesta exista o no el correo: no revela quién tiene cuenta.
      message.value =
        'Si ese correo tiene una cuenta, te enviamos un enlace para crear una contraseña nueva. Revisa también la carpeta de spam.'
      return
    }
    if (current === 'register') {
      const signedIn = await auth.signUp(email.value.trim(), password.value)
      if (!signedIn) {
        setMode('login', true)
        message.value = 'Revisa tu correo y confirma tu cuenta antes de iniciar sesión.'
        return
      }
    } else {
      await auth.signIn(email.value.trim(), password.value)
    }
    password.value = ''
    confirmPassword.value = ''
    const redirect = route.query.redirect
    await router.replace(
      typeof redirect === 'string' && /^\/oauth\/consent\?authorization_id=[^&]+$/.test(redirect)
        ? redirect
        : '/dashboard',
    )
  } catch {
    error.value =
      current === 'reset'
        ? 'No pudimos enviar el enlace. Revisa tu conexión e inténtalo de nuevo en unos minutos.'
        : current === 'register'
          ? 'No pudimos crear la cuenta. Revisa los datos o inténtalo más tarde. Si ya tienes cuenta, inicia sesión.'
          : 'No pudimos iniciar sesión. Revisa tus credenciales y la confirmación de tu correo.'
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <AuthCard :title="copy.title" :lead="copy.lead">
    <Transition name="swap" mode="out-in">
      <form :key="mode" class="auth-form" novalidate @submit.prevent="submit">
        <div class="field">
          <label for="email"><span>Correo electrónico</span></label>
          <input
            id="email"
            v-model="email"
            type="email"
            inputmode="email"
            autocomplete="email"
            autocapitalize="off"
            spellcheck="false"
            required
            :disabled="busy"
            :aria-invalid="errors.email ? 'true' : undefined"
            :aria-describedby="errors.email ? 'email-error' : undefined"
          />
          <small v-if="errors.email" id="email-error" class="field-error">{{ errors.email }}</small>
        </div>

        <PasswordInput
          v-if="mode !== 'reset'"
          id="password"
          v-model="password"
          :label="mode === 'register' ? 'Contraseña nueva' : 'Contraseña'"
          :autocomplete="mode === 'register' ? 'new-password' : 'current-password'"
          :minlength="mode === 'register' ? 8 : undefined"
          :hint="mode === 'register' ? 'Usa al menos 8 caracteres.' : undefined"
          :error="errors.password"
          :disabled="busy"
        />
        <PasswordInput
          v-if="mode === 'register'"
          id="confirm-password"
          v-model="confirmPassword"
          label="Confirmar contraseña"
          autocomplete="new-password"
          :minlength="8"
          :error="errors.confirm"
          :disabled="busy"
        />

        <button
          v-if="mode === 'login'"
          type="button"
          class="link-button align-end"
          :disabled="busy"
          @click="setMode('reset')"
        >
          ¿Olvidaste tu contraseña?
        </button>

        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <p v-if="message" class="form-note" role="status">{{ message }}</p>

        <button class="btn btn-primary btn-block" :disabled="busy" :aria-busy="busy" type="submit">
          <span v-if="busy" class="spinner" aria-hidden="true" />
          {{ busy ? copy.busy : copy.submit }}
        </button>
      </form>
    </Transition>

    <p class="auth-switch">
      <template v-if="mode === 'login'">
        ¿No tienes cuenta?
        <button type="button" class="link-button" :disabled="busy" @click="setMode('register')">
          Crear una cuenta
        </button>
      </template>
      <template v-else-if="mode === 'register'">
        ¿Ya tienes cuenta?
        <button type="button" class="link-button" :disabled="busy" @click="setMode('login')">
          Iniciar sesión
        </button>
      </template>
      <button v-else type="button" class="link-button" :disabled="busy" @click="setMode('login')">
        Volver a iniciar sesión
      </button>
    </p>
  </AuthCard>
</template>
