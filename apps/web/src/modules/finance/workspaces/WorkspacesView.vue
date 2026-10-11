<script setup lang="ts">
import { ref, watch } from 'vue'
import { useRoute, onBeforeRouteLeave } from 'vue-router'
import { useConfirm } from '../../../stores/confirm'
import { apiRequest } from '../../../lib/api'
import type { Workspace } from '../workspace'
import { useWorkspaceManager } from './manager'
const manager = useWorkspaceManager()
const route = useRoute(),
  confirm = useConfirm()
const dirty = ref(false)
const roleLabel = (role: string) =>
  (
    ({
      owner: 'Propietario',
      admin: 'Administrador',
      member: 'Miembro',
      viewer: 'Solo lectura',
    }) as Record<string, string>
  )[role] ?? role
const name = ref(''),
  currency = ref('HNL'),
  defaults = ref(true),
  editing = ref<Workspace | null>(null)
const formOpen = ref(false),
  error = ref(''),
  operation = ref(''),
  attempted = ref(false)
async function open(space: Workspace | null = null) {
  if (
    formOpen.value &&
    dirty.value &&
    !(await confirm({
      title: '¿Descartar cambios?',
      message: 'Los datos sin guardar se perderán.',
      confirmLabel: 'Descartar',
    }))
  )
    return
  editing.value = space
  name.value = space?.name ?? ''
  currency.value = space?.base_currency ?? 'HNL'
  defaults.value = true
  operation.value = crypto.randomUUID()
  attempted.value = false
  error.value = ''
  formOpen.value = true
  dirty.value = false
}
watch(
  () => route.query.create,
  (value) => {
    if (value === '1' && !formOpen.value) void open()
  },
  { immediate: true },
)
onBeforeRouteLeave(async () => {
  if (manager.busy.value) return false
  return (
    !dirty.value ||
    (await confirm({
      title: '¿Descartar cambios?',
      message: 'Los datos sin guardar se perderán.',
      confirmLabel: 'Descartar',
    }))
  )
})
async function save() {
  if (manager.busy.value) return
  if (!name.value.trim() || name.value.trim().length > 100) {
    error.value = 'Escribe un nombre de 1 a 100 caracteres.'
    return
  }
  manager.busy.value = true
  error.value = ''
  attempted.value = true
  try {
    const space = editing.value
      ? await apiRequest<Workspace>(`/workspaces/${editing.value.id}/settings`, {
          method: 'PATCH',
          body: JSON.stringify({ name: name.value.trim(), baseCurrency: currency.value }),
        })
      : await apiRequest<Workspace>('/workspaces', {
          method: 'POST',
          body: JSON.stringify({
            operationId: operation.value,
            name: name.value.trim(),
            baseCurrency: currency.value,
            defaultCategories: defaults.value,
          }),
        })
    dirty.value = false
    await manager.refresh(editing.value ? undefined : space.id)
    formOpen.value = false
  } catch (cause) {
    error.value = cause instanceof Error ? cause.message : 'No pudimos guardar el espacio.'
  } finally {
    manager.busy.value = false
  }
}
</script>
<template>
  <section class="page">
    <header class="page-head">
      <div>
        <h1>Espacios</h1>
        <p class="muted">Cada espacio mantiene sus cuentas, categorías y movimientos separados.</p>
      </div>
      <button class="btn btn-primary" :disabled="manager.busy.value" @click="open()">
        Crear espacio
      </button>
    </header>
    <form v-if="formOpen" class="settings-card" @submit.prevent="save" @input="dirty = true">
      <h2>{{ editing ? 'Editar espacio' : 'Crear espacio' }}</h2>
      <label class="field"
        >Nombre<input
          v-model="name"
          required
          maxlength="100"
          :disabled="manager.busy.value || attempted"
      /></label>
      <label class="field"
        >Moneda base<select v-model="currency" :disabled="manager.busy.value || attempted">
          <option value="HNL">HNL · Lempira</option>
          <option value="USD">USD · Dólar</option>
          <option value="EUR">EUR · Euro</option>
          <option
            v-if="editing && !['HNL', 'USD', 'EUR'].includes(editing.base_currency)"
            :value="editing.base_currency"
          >
            {{ editing.base_currency }}
          </option>
        </select></label
      >
      <p class="muted small">
        La moneda base no convierte automáticamente los saldos de tus cuentas.
      </p>
      <label v-if="!editing"
        ><input v-model="defaults" type="checkbox" :disabled="manager.busy.value || attempted" />
        Incluir categorías predeterminadas</label
      >
      <p v-if="!editing" class="muted small">
        Serás propietario. No se crean cuentas ni movimientos de ejemplo.
      </p>
      <p v-if="error" role="alert" class="form-error">{{ error }}</p>
      <p v-if="error && attempted" class="muted small">
        Puedes reintentar con los mismos datos sin duplicar el espacio, o cancelar y revisar la
        lista antes de iniciar otro intento.
      </p>
      <div class="form-actions">
        <button
          type="button"
          class="btn btn-outline"
          :disabled="manager.busy.value"
          @click="
            async () => {
              if (
                !dirty ||
                (await confirm({
                  title: '¿Descartar cambios?',
                  message: 'Los datos sin guardar se perderán.',
                  confirmLabel: 'Descartar',
                }))
              ) {
                formOpen = false
                dirty = false
              }
            }
          "
        >
          Cancelar</button
        ><button
          class="btn btn-primary"
          :disabled="manager.busy.value"
          :aria-busy="manager.busy.value"
        >
          {{ manager.busy.value ? 'Guardando…' : error ? 'Reintentar' : 'Guardar espacio' }}
        </button>
      </div>
    </form>
    <ul class="spaces-list">
      <li v-for="space in manager.spaces.value" :key="space.id" class="settings-card">
        <div>
          <h2>
            {{ space.name }}
            <span v-if="space.id === manager.active.value" class="pill">Activo</span>
          </h2>
          <p class="muted">{{ space.base_currency }} · {{ roleLabel(space.role) }}</p>
        </div>
        <div class="form-actions">
          <button
            class="btn btn-outline"
            :disabled="manager.busy.value || space.id === manager.active.value"
            @click="manager.select(space.id)"
          >
            {{ space.id === manager.active.value ? 'Espacio activo' : 'Abrir espacio' }}</button
          ><button
            v-if="['owner', 'admin'].includes(space.role)"
            class="btn btn-outline"
            :disabled="manager.busy.value"
            @click="open(space)"
          >
            Editar
          </button>
        </div>
      </li>
    </ul>
  </section>
</template>
<style scoped>
.spaces-list {
  list-style: none;
  padding: 0;
  display: grid;
  gap: 1rem;
}
.settings-card {
  border: 1px solid var(--color-border);
  border-radius: var(--radius-lg);
  padding: 1.25rem;
  margin-bottom: 1rem;
  background: var(--color-surface);
}
.field {
  display: grid;
  gap: 0.5rem;
  margin: 1rem 0;
}
.field input,
.field select {
  max-width: 30rem;
  padding: 0.7rem;
  border: 1px solid var(--color-input-border);
  border-radius: var(--radius-sm);
  background: var(--color-surface);
  color: inherit;
}
</style>
