<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { apiRequest, getIdentity } from '../../../lib/api'
import { useWorkspace } from '../workspace'
import ThemeControl from '../../../components/ThemeControl.vue'
const workspace = useWorkspace()
const displayName = ref('')
const timezone = ref('America/Tegucigalpa')
const name = ref(workspace.value?.name ?? '')
const baseCurrency = ref(workspace.value?.base_currency ?? 'HNL')
const ready = ref(false)
const busy = ref(false)
const error = ref('')
const message = ref('')
const abort = new AbortController()
const canManage = computed(() => ['owner', 'admin'].includes(workspace.value?.role ?? ''))
async function load() {
  error.value = ''
  try {
    const identity = await getIdentity(abort.signal)
    displayName.value = identity.profile?.display_name ?? ''
    timezone.value = identity.profile?.timezone ?? 'America/Tegucigalpa'
    ready.value = true
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar tu perfil.'
  }
}
async function save(target: 'profile' | 'workspace') {
  if (!workspace.value || busy.value) return
  busy.value = true
  error.value = ''
  message.value = ''
  try {
    if (target === 'profile') {
      await apiRequest('/me/settings', {
        method: 'PATCH',
        body: JSON.stringify({ displayName: displayName.value, timezone: timezone.value }),
        signal: abort.signal,
      })
    } else {
      const updated = await apiRequest<{ name: string; base_currency: string }>(
        `/workspaces/${workspace.value.id}/settings`,
        {
          method: 'PATCH',
          body: JSON.stringify({ name: name.value, baseCurrency: baseCurrency.value }),
          signal: abort.signal,
        },
      )
      Object.assign(workspace.value, updated)
    }
    message.value = 'Cambios guardados.'
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos guardar los cambios.'
  } finally {
    busy.value = false
  }
}
onMounted(load)
onUnmounted(() => abort.abort())
</script>
<template>
  <section class="panel module-panel">
    <p class="eyebrow">Preferencias</p>
    <h1>Configuración</h1>
    <p v-if="error" role="alert">{{ error }}</p>
    <p v-if="message" role="status">{{ message }}</p>
    <p v-if="!ready && !error" role="status">Cargando perfil…</p>
    <button v-if="!ready && error" @click="load">Reintentar</button>
    <form v-if="ready" class="settings-section" @submit.prevent="save('profile')">
      <h2>Mi perfil</h2>
      <label
        >Nombre visible<input v-model="displayName" required maxlength="100" :disabled="busy"
      /></label>
      <label
        >Zona horaria<input
          v-model="timezone"
          required
          maxlength="100"
          list="timezones"
          :disabled="busy"
      /></label>
      <datalist id="timezones">
        <option value="America/Tegucigalpa" />
        <option value="America/Mexico_City" />
        <option value="America/Bogota" />
        <option value="Europe/Madrid" />
        <option value="UTC" />
      </datalist>
      <p>
        Usa una zona IANA válida. Las estadísticas agrupan las fechas según esta zona; los
        movimientos conservan su instante original.
      </p>
      <button :disabled="busy">Guardar perfil</button>
    </form>
    <form class="settings-section" @submit.prevent="save('workspace')">
      <h2>Espacio financiero</h2>
      <p v-if="!canManage">
        Solo el propietario y los administradores pueden modificar este espacio.
      </p>
      <label
        >Nombre<input v-model="name" required maxlength="100" :disabled="busy || !canManage"
      /></label>
      <label
        >Moneda base<input
          v-model="baseCurrency"
          required
          pattern="[A-Z]{3}"
          maxlength="3"
          :disabled="busy || !canManage"
      /></label>
      <p>
        Código de tres letras, por ejemplo HNL, USD o EUR. Cambiarlo no convierte saldos ni modifica
        la moneda de cuentas o movimientos existentes.
      </p>
      <button v-if="canManage" :disabled="busy">Guardar espacio</button>
    </form>
    <section class="settings-section">
      <h2>Apariencia</h2>
      <ThemeControl />
      <p>
        La preferencia se guarda en este navegador. El estilo índigo se mantiene en ambos temas.
      </p>
    </section>
  </section>
</template>
