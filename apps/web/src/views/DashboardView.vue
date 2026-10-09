<script setup lang="ts">
import { onMounted, onUnmounted, ref } from 'vue'
import { getIdentity, type Identity } from '../lib/api'
import { useAuthStore } from '../stores/auth'
import AccountsPanel from '../components/AccountsPanel.vue'
import CategoriesPanel from '../components/CategoriesPanel.vue'

const auth = useAuthStore()
const identity = ref<Identity | null>(null)
const loading = ref(false)
const error = ref('')
const abort = new AbortController()

async function load() {
  loading.value = true
  error.value = ''
  try {
    identity.value = await getIdentity(abort.signal)
  } catch (cause) {
    if (!abort.signal.aborted)
      error.value = cause instanceof Error ? cause.message : 'No pudimos cargar tus datos.'
  } finally {
    loading.value = false
  }
}

onMounted(load)
onUnmounted(() => abort.abort())
</script>

<template>
  <section class="panel">
    <p class="eyebrow">Tu espacio</p>
    <h1>Bienvenido</h1>
    <p>{{ auth.session?.user.email }}</p>
    <p v-if="loading" role="status">Cargando tus espacios…</p>
    <div v-else-if="error" role="alert">
      <p>{{ error }}</p>
      <button type="button" @click="load">Reintentar</button>
    </div>
    <template v-else-if="identity">
      <ul class="foundation-list">
        <li v-for="workspace in identity.workspaces" :key="workspace.id">
          {{ workspace.name }} · {{ workspace.base_currency }}
          <span class="workspace-role">{{
            workspace.role === 'owner' ? 'Propietario' : 'Miembro'
          }}</span>
        </li>
      </ul>
      <p v-if="!identity.workspaces.length">Todavía no tienes un espacio financiero asignado.</p>
      <AccountsPanel
        v-for="workspace in identity.workspaces"
        :key="workspace.id"
        :workspace="workspace"
      />
      <CategoriesPanel
        v-for="workspace in identity.workspaces"
        :key="`categories-${workspace.id}`"
        :workspace="workspace"
      />
    </template>
  </section>
</template>
