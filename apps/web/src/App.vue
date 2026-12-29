<template>
  <div class="app-shell">
    <header v-if="!inWorkspace" class="public-header">
      <RouterLink class="brand" to="/" aria-label="Pisto, inicio"
        ><PistoLogo seasonal
      /></RouterLink>
      <nav aria-label="Navegación principal" class="public-nav">
        <ThemeControl />
        <template v-if="auth.signedIn">
          <RouterLink class="btn btn-primary btn-small" to="/dashboard">Abrir Pisto</RouterLink>
        </template>
        <RouterLink
          v-else-if="route.name !== 'login'"
          class="btn btn-outline btn-small"
          to="/login"
        >
          Ingresar
        </RouterLink>
      </nav>
    </header>

    <RouterView v-if="inWorkspace" />
    <main v-else class="public-main">
      <RouterView />
    </main>

    <ToastRegion />
    <ConfirmDialog />
  </div>
</template>
<script setup lang="ts">
import { computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from './stores/auth'
import ThemeControl from './components/ThemeControl.vue'
import PistoLogo from './components/PistoLogo.vue'
import ToastRegion from './components/ui/ToastRegion.vue'
import ConfirmDialog from './components/ui/ConfirmDialog.vue'

const auth = useAuthStore()
const router = useRouter()
const route = useRoute()
// Dentro del espacio de trabajo la navegación es la del propio espacio; la cabecera
// pública (logo, tema, ingresar) solo se ve en la landing y en el acceso.
const inWorkspace = computed(() => route.matched.some((record) => record.meta.requiresAuth))

watch(
  () => auth.signedIn,
  (signedIn) => {
    if (!signedIn && router.currentRoute.value.meta.requiresAuth) void router.replace('/login')
  },
)
</script>
