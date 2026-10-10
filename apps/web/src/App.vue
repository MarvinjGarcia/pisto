<template>
  <div class="app-shell">
    <header class="app-header">
      <RouterLink class="brand" to="/" aria-label="Pisto, inicio"><PistoLogo /></RouterLink>
      <nav aria-label="Navegación principal">
        <ThemeControl />
        <RouterLink to="/">Inicio</RouterLink>
        <template v-if="auth.signedIn">
          <RouterLink to="/dashboard">Mi espacio</RouterLink>
          <button type="button" :disabled="signingOut" class="secondary-button" @click="logout">
            Cerrar sesión
          </button>
        </template>
        <RouterLink v-else to="/login">Ingresar</RouterLink>
      </nav>
    </header>

    <main>
      <p v-if="logoutError" role="alert">{{ logoutError }}</p>
      <RouterView />
    </main>
  </div>
</template>
<script setup lang="ts">
import { ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from './stores/auth'
import ThemeControl from './components/ThemeControl.vue'
import PistoLogo from './components/PistoLogo.vue'

const auth = useAuthStore()
const router = useRouter()
const logoutError = ref('')
const signingOut = ref(false)

watch(
  () => auth.signedIn,
  (signedIn) => {
    if (!signedIn && router.currentRoute.value.meta.requiresAuth) void router.replace('/login')
  },
)

async function logout() {
  signingOut.value = true
  logoutError.value = ''
  try {
    await auth.signOut()
    await router.replace('/login')
  } catch {
    logoutError.value = 'No pudimos cerrar sesión. Intenta nuevamente.'
  } finally {
    signingOut.value = false
  }
}
</script>
