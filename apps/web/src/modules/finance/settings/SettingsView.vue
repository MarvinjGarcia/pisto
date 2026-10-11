<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import { apiRequest, getIdentity } from '../../../lib/api'
import { currencyOptions, timezoneOptions } from '../../../lib/pickerOptions'
import { useToastStore } from '../../../stores/toasts'
import { useUiStore } from '../../../stores/ui'
import SearchSelect from '../../../components/ui/SearchSelect.vue'
import { useWorkspace } from '../workspace'

const workspace = useWorkspace()
const toasts = useToastStore()
const ui = useUiStore()
const displayName = ref('')
const timezone = ref('America/Tegucigalpa')
const name = ref(workspace.value?.name ?? '')
const baseCurrency = ref(workspace.value?.base_currency ?? 'HNL')
const ready = ref(false)
const busy = ref<'' | 'profile' | 'workspace'>('')
const error = ref('')
const abort = new AbortController()
const canManage = computed(() => ['owner', 'admin'].includes(workspace.value?.role ?? ''))
// Las listas se arman una vez; la zona o la moneda que ya tiene la persona se añade si falta.
const zones = computed(() => (ready.value ? timezoneOptions(timezone.value) : []))
const currencies = computed(() => currencyOptions(baseCurrency.value))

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
  busy.value = target
  error.value = ''
  try {
    if (target === 'profile') {
      await apiRequest('/me/settings', {
        method: 'PATCH',
        body: JSON.stringify({ displayName: displayName.value, timezone: timezone.value }),
        signal: abort.signal,
      })
      ui.notifyProfileChanged()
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
    toasts.info('Cambios guardados.')
    // La zona horaria y la moneda base cambian cómo se agrupan y se muestran los datos.
    ui.notifyChanged()
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos guardar los cambios.'
  } finally {
    busy.value = ''
  }
}
onMounted(load)
onUnmounted(() => abort.abort())
</script>

<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Configuración</h1>
        <p class="muted">Tu perfil y este espacio. El tema se cambia desde el menú de tu cuenta.</p>
      </div>
    </header>

    <div v-if="error" class="notice-error" role="alert">
      <p>{{ error }}</p>
      <button v-if="!ready" type="button" class="btn btn-outline btn-small" @click="load">
        Reintentar
      </button>
    </div>
    <p v-if="!ready && !error" class="muted" role="status">Cargando tu perfil…</p>

    <form v-if="ready" class="settings-card" @submit.prevent="save('profile')">
      <h2>Mi perfil</h2>
      <label class="field">
        <span>Nombre visible</span>
        <input
          v-model="displayName"
          required
          maxlength="100"
          autocomplete="name"
          :disabled="!!busy"
        />
      </label>
      <SearchSelect
        v-model="timezone"
        label="Zona horaria"
        placeholder="Busca una ciudad o una zona"
        hint="Las estadísticas agrupan las fechas según esta zona; los movimientos conservan su instante original."
        :options="zones"
        :disabled="!!busy"
      />
      <div class="form-actions">
        <button
          type="submit"
          class="btn btn-primary"
          :disabled="!!busy"
          :aria-busy="busy === 'profile'"
        >
          {{ busy === 'profile' ? 'Guardando…' : 'Guardar perfil' }}
        </button>
      </div>
    </form>

    <form class="settings-card" @submit.prevent="save('workspace')">
      <h2>Este espacio</h2>
      <p v-if="!canManage" class="muted">
        Solo el propietario y los administradores pueden modificar este espacio.
      </p>
      <label class="field">
        <span>Nombre</span>
        <input v-model="name" required maxlength="100" :disabled="!!busy || !canManage" />
      </label>
      <SearchSelect
        v-model="baseCurrency"
        label="Moneda base"
        placeholder="Busca por código o nombre"
        hint="Cambiarla no convierte saldos ni modifica la moneda de las cuentas y los movimientos que ya existen."
        :options="currencies"
        :disabled="!!busy || !canManage"
      />
      <div v-if="canManage" class="form-actions">
        <button
          type="submit"
          class="btn btn-primary"
          :disabled="!!busy"
          :aria-busy="busy === 'workspace'"
        >
          {{ busy === 'workspace' ? 'Guardando…' : 'Guardar espacio' }}
        </button>
      </div>
    </form>
    <footer class="settings-credit muted" aria-label="Acerca de Pisto">
      Hecho por Marvin García
    </footer>
  </section>
</template>

<style scoped>
.settings-credit {
  margin-top: 24px;
  padding-block: 8px;
  text-align: center;
  font-size: 0.75rem;
  font-weight: 400;
  line-height: 1.5;
}
</style>
