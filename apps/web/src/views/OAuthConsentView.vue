<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute } from 'vue-router'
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
  <section class="consent-card" aria-labelledby="consent-title">
    <h1 id="consent-title">Conectar Pisto</h1>
    <p v-if="busy && !clientName">Cargando solicitud…</p>
    <p v-if="error" role="alert">{{ error }}</p>
    <template v-if="clientName">
      <p>
        <strong>{{ clientName }}</strong> solicita acceso a tu cuenta de Pisto.
      </p>
      <p>
        Esta conexión permite consultar tus espacios, cuentas, saldos y movimientos financieros. El
        servidor MCP de Pisto solo ofrece consultas de lectura.
      </p>
      <p><strong>Destino:</strong> {{ redirectUri }}</p>
      <p><strong>Permisos OAuth solicitados:</strong> {{ scopes || 'Acceso de usuario' }}</p>
      <div class="consent-actions">
        <button class="btn btn-outline" type="button" :disabled="busy" @click="decide(false)">
          Rechazar
        </button>
        <button class="btn btn-primary" type="button" :disabled="busy" @click="decide(true)">
          Autorizar conexión
        </button>
      </div>
    </template>
  </section>
</template>

<style scoped>
.consent-card {
  width: min(36rem, calc(100% - 2rem));
  margin: 4rem auto;
  padding: 2rem;
  background: var(--color-surface, white);
  border-radius: 1.5rem;
  box-shadow: 0 1rem 3rem #0002;
}
.consent-actions {
  display: flex;
  justify-content: flex-end;
  gap: 0.75rem;
  margin-top: 2rem;
  flex-wrap: wrap;
}
</style>
