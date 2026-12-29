<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
import AuthCard from '../components/auth/AuthCard.vue'
import { requireSupabase } from '../lib/supabase'

const route = useRoute()
const busy = ref(true)
const error = ref('')
const clientName = ref('')
const redirectUri = ref('')
const scopes = ref('')
const authorizationId =
  typeof route.query.authorization_id === 'string' ? route.query.authorization_id : ''

onMounted(async () => {
  if (!authorizationId) {
    error.value = 'Falta la solicitud de autorización.'
    busy.value = false
    return
  }
  try {
    const { data, error: failure } =
      await requireSupabase().auth.oauth.getAuthorizationDetails(authorizationId)
    if (failure || !data) throw failure ?? new Error('Sin detalles')
    if ('redirect_url' in data) {
      window.location.assign(data.redirect_url)
      return
    }
    clientName.value = data.client.name || 'Aplicación externa'
    redirectUri.value = data.redirect_uri
    scopes.value = data.scope
  } catch {
    error.value = 'No pudimos cargar esta solicitud. Vuelve a iniciar la conexión desde ChatGPT.'
  } finally {
    busy.value = false
  }
})

async function decide(approve: boolean) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    const result = approve
      ? await requireSupabase().auth.oauth.approveAuthorization(authorizationId, {
          skipBrowserRedirect: true,
        })
      : await requireSupabase().auth.oauth.denyAuthorization(authorizationId, {
          skipBrowserRedirect: true,
        })
    if (result.error || !result.data?.redirect_url) throw result.error ?? new Error('Sin destino')
    window.location.assign(result.data.redirect_url)
  } catch {
    error.value = 'No pudimos procesar tu decisión. Inténtalo de nuevo.'
    busy.value = false
  }
}
</script>

<template>
  <AuthCard
    :title="clientName ? `¿Conectar con ${clientName}?` : 'Conectar Pisto'"
    :lead="
      clientName
        ? 'Podrá ver tus espacios, cuentas, saldos y movimientos. No puede cambiar ni borrar nada.'
        : undefined
    "
  >
    <p v-if="busy && !clientName" class="muted" role="status">Cargando la solicitud…</p>
    <template v-if="clientName">
      <dl class="consent-facts">
        <div>
          <dt>Al terminar vuelves a</dt>
          <dd>{{ redirectUri }}</dd>
        </div>
        <div>
          <dt>Permisos que pide</dt>
          <dd>{{ scopes || 'Acceso de usuario' }}</dd>
        </div>
      </dl>
    </template>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div v-if="clientName" class="consent-actions">
      <button class="btn btn-primary" type="button" :disabled="busy" @click="decide(true)">
        Autorizar
      </button>
      <button class="btn btn-ghost" type="button" :disabled="busy" @click="decide(false)">
        Rechazar
      </button>
    </div>
  </AuthCard>
</template>
